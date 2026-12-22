pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// One attention level per task environment: whether the agent working in it is
// blocked on a decision, has merely finished, or is still working. Pushed in
// from outside over the `agent` IPC target by modules/user/ai/attention.nix,
// and only ever read by the bar and the panel.
//
// Separate from TaskEnv because the two have different owners: the grid is
// structural and derived from the compositor, this is transient and arrives
// from the agent. Persisted beside the registry because a lost flag means an
// agent waits unnoticed, where a lost grid is re-derived on the next read.
Singleton {
    id: root

    // Least to most urgent. Blocked is kept distinct from finished because the
    // first needs a decision and the second only an acknowledgement — collapse
    // the two and the whole thing is just a notification again.
    //
    // "none" is a level and not the absence of one, so that clearing an
    // environment is a value able to overlay a stored flag; see `pending`.
    readonly property var names: ["none", "working", "finished", "blocked"]

    // Created by modules/user/quickshell/default.nix: FileView will not create
    // a parent, and the first write would otherwise fail silently.
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hcabel-shell"

    // Read straight off the file rather than mirrored on a load signal, which
    // blockLoading below is what makes safe — the same arrangement as the
    // registry in TaskEnv, for the same reason.
    readonly property var stored: {
        try {
            const parsed = JSON.parse(store.text());

            return parsed && typeof parsed === "object" ? parsed : ({});
        } catch (e) {
            return ({});
        }
    }

    // A write lands asynchronously, so a flag just set is not in `stored` yet
    // when the bar redraws. Overlaid here until it lands; `saved` clears it so
    // a later hand-edit of the file is not masked by a stale entry.
    property var pending: ({})

    // Cleared environments are dropped rather than kept as "none", so the file
    // and anything reading it carry flags only.
    function without(map, level) {
        const out = {};

        for (const key in map) {
            if (map[key] !== level)
                out[key] = map[key];
        }

        return out;
    }

    readonly property var levels: root.without(Object.assign({}, root.stored, root.pending), "none")

    function levelOf(env) {
        return root.levels[env] ?? "none";
    }

    function persist(next) {
        root.pending = next;
        store.setText(JSON.stringify(root.without(next, "none"), null, 2) + "\n");
    }

    function setLevel(env, level) {
        if (root.names.indexOf(level) === -1) {
            console.warn("Unknown attention level:", level);
            return;
        }

        if (!Number.isInteger(env) || env < 0 || env >= Style.envCount) {
            console.warn("Attention for an environment outside the grid:", env);
            return;
        }

        // Looking at an environment is the acknowledgement, so the one in front
        // never accumulates attention: whatever the agent there just did, the
        // user is watching it happen.
        if (env === TaskEnv.currentEnv)
            return;

        // The same fact arriving again is not news. This is what makes an idle
        // reminder, or a third permission request, leave the environment in the
        // state it is already in instead of announcing it once more.
        if (root.levelOf(env) === level)
            return;

        const next = Object.assign({}, root.levels);

        next[env] = level;
        root.persist(next);
    }

    // Not setLevel(env, "none"): clearing is exactly the case that has to reach
    // the environment in front, which setLevel refuses.
    function clearLevel(env) {
        if (root.levelOf(env) === "none")
            return;

        const next = Object.assign({}, root.levels);

        next[env] = "none";
        root.persist(next);
    }

    // Watched here rather than cleared by whichever view was on screen, so that
    // focusing an environment acknowledges it whether the bar, the panel or
    // nothing at all is showing the flag.
    readonly property int current: TaskEnv.currentEnv

    onCurrentChanged: root.clearLevel(root.current)

    function state() {
        return {
            current: root.current,
            levels: root.levels
        };
    }

    FileView {
        id: store

        path: root.stateDir + "/agent.json"

        atomicWrites: true
        watchChanges: true

        // Absent until the first flag of a fresh machine, which is not worth
        // logging on every start.
        printErrors: false

        // Read before the first write is computed from it: an async load leaves
        // a window in which every environment looks unflagged, and a write in
        // that window would drop the flags the file holds.
        blockLoading: true

        onFileChanged: store.reload()
        onSaved: root.pending = ({})
    }
}
