pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// How much of the Claude subscription's two rate-limit windows has been spent.
// The numbers come from the agent itself: its status-line command is the only
// channel that carries them, and `claude-usage` (see modules/user/ai/usage.nix)
// folds every session's report into the file read here. The shell never asks
// anyone for them, which is why there is no Process in this file.
Singleton {
    id: root

    // The directory is created by modules/user/quickshell/default.nix, because
    // FileView will not create a parent directory.
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hcabel-shell"

    // Seconds, matching the file's `resets_at`. Held as a property rather than
    // read inline so that a window falling empty at the end of its window is a
    // binding change like any other.
    property int now: Math.floor(Date.now() / 1000)

    readonly property int interval: 60000

    // Set from the load signal rather than bound to store.text(), because that
    // is a method and not a property: a binding on it is evaluated once against
    // the empty file and never again when the real contents arrive. TaskEnv gets
    // away with binding to it only because it blocks on the first load.
    property var stored: ({})

    function read(text) {
        try {
            const parsed = JSON.parse(text);

            root.stored = parsed && typeof parsed === "object" ? parsed : ({});
        } catch (e) {
            root.stored = ({});
        }
    }

    // { value: 0..1, resetsAt, valid }. `valid` says the window has a reading at
    // all, which is not the same as having spent nothing: a window past its
    // reset reads empty but stays valid, because "this window is fresh" is a
    // fact, where a missing file is the absence of one.
    function windowOf(key) {
        const w = root.stored[key];
        const ok = w && typeof w.used_percentage === "number" && typeof w.resets_at === "number";

        if (!ok)
            return {
                value: 0,
                resetsAt: 0,
                valid: false
            };

        // Nothing writes to the file between sessions, so the end of a window is
        // something the shell has to notice on its own clock rather than wait to
        // be told about. This is the one moment the figure legitimately falls.
        const expired = w.resets_at <= root.now;

        return {
            value: expired ? 0 : Math.max(0, Math.min(1, w.used_percentage / 100)),
            resetsAt: w.resets_at,
            valid: true
        };
    }

    readonly property var fiveHour: root.windowOf("five_hour")
    readonly property var sevenDay: root.windowOf("seven_day")

    // Whether there is anything to report. An empty meter claims nothing has
    // been spent; before the first report of a boot, and on an API key where the
    // agent reports no limits at all, the true claim is about nothing.
    readonly property bool available: root.fiveHour.valid || root.sevenDay.valid

    FileView {
        id: store

        path: root.stateDir + "/claude-usage.json"

        watchChanges: true

        // Without this nothing ever starts the read: FileView only loads when
        // something calls text(), blocks on the first load, or is preloaded, and
        // reading in the load signal is none of those. The symptom is not an
        // error but silence — `loaded` never fires and the chip stays hidden.
        preload: true

        // Absent until an agent first reports, which on a fresh machine is not
        // an error worth logging on every start.
        printErrors: false

        onLoaded: root.read(store.text())
        onLoadFailed: root.stored = ({})
        onFileChanged: store.reload()
    }

    Timer {
        interval: root.interval
        running: true
        repeat: true
        triggeredOnStart: true

        onTriggered: root.now = Math.floor(Date.now() / 1000)
    }
}
