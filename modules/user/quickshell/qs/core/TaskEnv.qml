pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The task grid. A workspace id encodes both axes at once — id = env * stride +
// slot — so which task a window belongs to and which role it fills are both
// readable straight off the compositor. That is the whole point: no layout has
// to be stored for it to survive a shell reload, and a workspace created from
// outside the shell still lands somewhere meaningful.
Singleton {
    id: root

    readonly property int slotCount: Style.workspaceCount
    readonly property int envCount: Style.envCount

    // One more than the number of slots, because slot 0 does not exist: it would
    // collide with the environment's own multiple (workspace 20 is not a slot of
    // environment 2). So environment 2 owns 21..29, and workspace 10, 20, 30 …
    // are outside the grid entirely.
    readonly property int stride: 10

    // Environment 0 is the decade holding workspaces 1..9 — where the session
    // starts, and the home for anything that belongs to no task. It always
    // exists, carries no directory, and is never handed out as a task.
    readonly property int firstTaskEnv: 1

    function envOf(id) {
        return Math.floor(id / root.stride);
    }

    function slotOf(id) {
        return id % root.stride;
    }

    function workspaceId(env, slot) {
        return env * root.stride + slot;
    }

    // Special workspaces (the web and chat overlays) carry negative ids, and the
    // stride multiples are the gap described above. Neither is a position in the
    // grid.
    function isGridWorkspace(id) {
        return id > 0 && root.slotOf(id) !== 0;
    }

    readonly property HyprlandMonitor monitor: Hyprland.focusedMonitor
    readonly property int activeId: root.monitor?.activeWorkspace?.id ?? -1

    // Held rather than derived from activeId so that a workspace outside the
    // grid leaves the grid position alone instead of dragging it to nonsense:
    // raising an overlay should not read as having left the task.
    property int currentEnv: 0
    property int currentSlot: 1

    onActiveIdChanged: {
        if (!root.isGridWorkspace(root.activeId))
            return;

        root.currentEnv = root.envOf(root.activeId);
        root.currentSlot = root.slotOf(root.activeId);
    }

    // --- occupancy, read from Hyprland and never stored ------------------
    // Deriving this on every read is what keeps the registry from disagreeing
    // with reality about which windows exist.

    function workspaceFor(id) {
        return Hyprland.workspaces.values.find(w => w.id === id) ?? null;
    }

    function slotOccupied(env, slot) {
        const ws = root.workspaceFor(root.workspaceId(env, slot));

        return (ws?.toplevels?.values?.length ?? 0) > 0;
    }

    function envOccupied(env) {
        for (let slot = 1; slot <= root.slotCount; slot++) {
            if (root.slotOccupied(env, slot))
                return true;
        }

        return false;
    }

    // Occupied counts as existing even with no registry entry, so a workspace
    // created from outside the shell shows up rather than vanishing.
    function envExists(env) {
        return env === 0 || root.registry[env] !== undefined || root.envOccupied(env);
    }

    readonly property var envs: {
        const out = [];

        for (let env = 0; env < root.envCount; env++) {
            if (root.envExists(env))
                out.push(env);
        }

        return out;
    }

    // --- directory registry, the one thing that has to be stored ---------

    // env -> { cwd }. The label is derived rather than stored alongside it:
    // keeping both would let the two drift apart.
    //
    // Read straight off the file rather than mirrored into a property by a
    // load signal. Combined with blockLoading below, the first read blocks
    // until the file is there, so there is no window in which the registry
    // looks empty — which would let freeEnv() hand out an environment that is
    // already in use.
    readonly property var stored: {
        try {
            const parsed = JSON.parse(store.text());

            return parsed && typeof parsed === "object" ? parsed : ({});
        } catch (e) {
            return ({});
        }
    }

    // A write reaches the file asynchronously, so the entry create() has just
    // bound is not in `stored` yet when it goes on to launch the agent — which
    // would start it in $HOME instead of the worktree. Holding the write here
    // until it lands closes that window; `saved` clears it so a later hand-edit
    // of the file is not masked by a stale overlay.
    property var pending: ({})

    readonly property var registry: Object.assign({}, root.stored, root.pending)

    function cwdOf(env) {
        return root.registry[env]?.cwd ?? "";
    }

    function labelOf(env) {
        const cwd = root.cwdOf(env);

        return cwd === "" ? "" : cwd.replace(/\/+$/, "").split("/").pop();
    }

    // Compared rather than used as a key, so a trailing slash on either side
    // cannot make the same directory look like two.
    function normalizeDir(cwd) {
        return String(cwd ?? "").replace(/\/+$/, "");
    }

    // The environment already bound to a directory, or -1. What stops the picker
    // handing out a second environment for a worktree that is already open:
    // two environments on one directory share a worktree while looking like
    // separate tasks.
    function envForDir(cwd) {
        const target = root.normalizeDir(cwd);

        if (target === "")
            return -1;

        for (const key in root.registry) {
            if (root.normalizeDir(root.registry[key]?.cwd) === target)
                return Number(key);
        }

        return -1;
    }

    function bind(env, cwd) {
        const next = Object.assign({}, root.registry);

        next[env] = {
            cwd
        };
        root.persist(next);
    }

    function unbind(env) {
        const next = Object.assign({}, root.registry);

        delete next[env];
        root.persist(next);

        // Or the number, handed out again later, would start out already marked
        // and be reaped before its agent could map a window.
        delete root.everOccupied[env];
    }

    function persist(next) {
        root.pending = next;
        store.setText(JSON.stringify(next, null, 2) + "\n");
    }

    // --- navigation ------------------------------------------------------
    // Dispatched rather than going through the workspace object, because a
    // workspace Hyprland has not created yet has no object to act on. The Lua
    // form is required by Hyprland's new parser, which evaluates the payload as
    // Lua rather than as a legacy dispatcher name.

    function focusWorkspace(id) {
        Hyprland.dispatch(Hyprland.usingLua ? "hl.dsp.focus({ workspace = " + id + " })" : "workspace " + id);
    }

    function moveWindowToWorkspace(id) {
        Hyprland.dispatch(Hyprland.usingLua ? "hl.dsp.window.move({ workspace = " + id + " })" : "movetoworkspace " + id);
    }

    // --- role launch -----------------------------------------------------

    readonly property string home: Quickshell.env("HOME") ?? "/"

    function roleOf(slot) {
        return Style.slotRoles[slot] ?? null;
    }

    function launchDir(env) {
        const cwd = root.cwdOf(env);

        return cwd === "" ? root.home : cwd;
    }

    // A directory reaches the launched process through two layers of quoting:
    // Hyprland hands the command to a shell, and that whole command is itself a
    // Lua string in the dispatch payload. Getting either wrong turns a path with
    // a space into two arguments.
    function shellQuote(value) {
        return "'" + String(value).replace(/'/g, "'\\''") + "'";
    }

    function luaQuote(value) {
        return '"' + String(value).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
    }

    // The directory is validated by the shell that runs the command rather than
    // from QML, which has no synchronous way to stat a path — and the registry
    // can outlive its worktree, so a deleted directory has to degrade to $HOME
    // instead of failing the launch outright.
    function launchCommand(env, slot) {
        const role = root.roleOf(slot);
        const fallback = root.shellQuote(root.home);

        return "d=" + root.shellQuote(root.launchDir(env)) + "; [ -d \"$d\" ] || d=" + fallback + "; " + role.command.replace("{cwd}", '"$d"');
    }

    // Placed by a one-shot window rule bound to this process only, the mechanism
    // modules/user/hypr/autostart.nix documents: Hyprland matches the spawned
    // process via an env token its tree inherits, applies the rule to the first
    // window it maps, then drops it. So the slot is populated without the
    // application being pinned there for every future window.
    function launchRole(env, slot) {
        if (!root.roleOf(slot))
            return;

        const target = root.workspaceId(env, slot) + " silent";

        Hyprland.dispatch("hl.dsp.exec_cmd(" + root.luaQuote(root.launchCommand(env, slot)) + ", { workspace = " + root.luaQuote(target) + " })");
    }

    // Environment 0 gets no argument at all, so hypr-terminal falls back to
    // inheriting the focused terminal's directory exactly as it does today.
    function terminal() {
        const cwd = root.cwdOf(root.currentEnv);
        const cmd = cwd === "" ? "hypr-terminal" : "hypr-terminal " + root.shellQuote(cwd);

        Hyprland.dispatch("hl.dsp.exec_cmd(" + root.luaQuote(cmd) + ")");
    }

    function focusEnvSlot(env, slot) {
        if (!Number.isInteger(slot) || slot < 1 || slot > root.slotCount)
            return;

        if (!root.slotOccupied(env, slot))
            root.launchRole(env, slot);

        root.focusWorkspace(root.workspaceId(env, slot));
    }

    function focusSlot(slot) {
        root.focusEnvSlot(root.currentEnv, slot);
    }

    function moveToSlot(slot) {
        if (!Number.isInteger(slot) || slot < 1 || slot > root.slotCount)
            return;

        root.moveWindowToWorkspace(root.workspaceId(root.currentEnv, slot));
    }

    // Steps over the environments that exist rather than over 0..envCount, so
    // navigation never strands the user in an empty decade.
    function envStep(dir) {
        const list = root.envs;
        const at = list.indexOf(root.currentEnv);

        // Standing somewhere the list does not cover — a bare workspace reached
        // by hand — stepping would otherwise do nothing at all and leave no way
        // out but the slot keys, which never change environment.
        if (at === -1)
            return list[0];

        const next = dir === "prev" ? at - 1 : at + 1;

        return list[(next + list.length) % list.length];
    }

    // Where arriving in an environment should put you. The slot you were in
    // comes first so a round trip puts you back where you started; after that
    // anything occupied beats an empty workspace, because an environment with
    // windows should never be entered through a blank slot.
    //
    // Nothing open anywhere falls back to the terminal rather than the agent,
    // since landing launches whatever role the slot carries: merely stepping
    // through the environments should not start an agent in each empty one.
    function landingSlot(env) {
        if (root.slotOccupied(env, root.currentSlot))
            return root.currentSlot;

        if (root.slotOccupied(env, Style.agentSlot))
            return Style.agentSlot;

        for (let slot = 1; slot <= root.slotCount; slot++) {
            if (root.slotOccupied(env, slot))
                return slot;
        }

        return Style.terminalSlot;
    }

    function focusEnv(dir) {
        const target = root.envStep(dir);

        if (target !== root.currentEnv)
            root.focusEnvSlot(target, root.landingSlot(target));
    }

    // The corresponding slot, not the landing slot: a window moved to the next
    // environment should keep its role rather than being filed under whatever
    // happens to be occupied there.
    function moveToEnv(dir) {
        const target = root.envStep(dir);

        if (target !== root.currentEnv)
            root.moveWindowToWorkspace(root.workspaceId(target, root.currentSlot));
    }

    // --- lifecycle -------------------------------------------------------

    function freeEnv() {
        for (let env = root.firstTaskEnv; env < root.envCount; env++) {
            if (!root.envExists(env))
                return env;
        }

        return -1;
    }

    function create(cwd) {
        // Entering a worktree that already has an environment goes there instead
        // of allocating another. Arriving lands on the same slot that stepping
        // between environments would, rather than the agent slot, since the
        // environment is already running and its agent may not be where the work
        // is.
        const existing = root.envForDir(cwd);

        if (existing !== -1) {
            root.focusEnvSlot(existing, root.landingSlot(existing));

            return "";
        }

        const env = root.freeEnv();

        if (env === -1)
            return "no free environment";

        root.bind(env, cwd);

        // Explicitly the new environment's agent slot: currentEnv is still the
        // one being left, so focusSlot() here would land in the wrong decade.
        root.focusEnvSlot(env, Style.agentSlot);

        return "";
    }

    // Addressed rather than focused-then-closed: closing the active window would
    // mean walking the view through every slot of an environment that is being
    // taken away. Hyprland's selector wants the 0x prefix that the toplevel's
    // own address does not carry.
    function closeWindow(address) {
        const selector = "address:0x" + address;

        Hyprland.dispatch(Hyprland.usingLua ? 'hl.dsp.window.close({ window = "' + selector + '" })' : "closewindow " + selector);
    }

    // Copied before iterating: each close mutates the model being walked, so
    // iterating it live skips every other window.
    function closeEnv(env) {
        for (let slot = 1; slot <= root.slotCount; slot++) {
            const ws = root.workspaceFor(root.workspaceId(env, slot));

            for (const toplevel of (ws?.toplevels?.values ?? []).slice())
                root.closeWindow(toplevel.address);
        }
    }

    // Windows no longer block removal. What protects unfinished work is the
    // check on the worktree's uncommitted and unpushed state, which the caller
    // runs before getting here; a window open on a committed file is not
    // evidence of anything worth keeping.
    //
    // The binding is dropped unconditionally, even if a close failed. A binding
    // to a directory that is half-removed is worse than none: launchDir()
    // degrades a missing directory to $HOME, so a stale entry silently starts
    // the next agent in the wrong place.
    // Where to land after removing the environment you were standing in. The one
    // before it in `envs` order, which never needs a wrap: environment 0 always
    // exists and always sorts first, so anything removable has something before
    // it.
    function envBefore(env) {
        const list = root.envs;
        const at = list.indexOf(env);

        return at <= 0 ? 0 : list[at - 1];
    }

    function removeEnv(env) {
        if (env === 0)
            return "environment 0 cannot be removed";

        // Read before the environment is taken apart — afterwards it is gone
        // from `envs` and has no position to step back from. Removing an
        // environment other than the current one must not move the view at all.
        const landing = root.currentEnv === env ? root.envBefore(env) : -1;

        root.closeEnv(env);
        root.unbind(env);

        if (landing !== -1)
            root.focusEnvSlot(landing, root.landingSlot(landing));

        return "";
    }

    // --- reaping ---------------------------------------------------------
    // An environment is a task, and a task with nothing open in it is over.
    // Leaving the binding behind would keep a bead in the bar, count against
    // freeEnv() and send landingSlot() into the terminal slot of a task that no
    // longer exists. Only the binding goes: the worktree is removed from the
    // picker and nowhere else.

    // A signature rather than an object, so the change signal fires on an
    // actual transition instead of on every re-evaluation. envOccupied() reads
    // the Hyprland models, which is what makes this re-evaluate at all when a
    // window maps or closes.
    readonly property string occupancy: {
        const parts = [];

        for (const key in root.registry)
            parts.push(key + ":" + (root.envOccupied(Number(key)) ? 1 : 0));

        return parts.join(",");
    }

    // Environments that have held a window at least once. Nothing created could
    // survive without it: between bind() and the agent mapping its first
    // window, an environment is bound and empty, which on its own looks exactly
    // like a task that has just been finished.
    //
    // The consequence is that an environment left bound and empty when the
    // shell went down is never reaped, since this starts over on each start.
    // The keybind and the picker still remove it.
    property var everOccupied: ({})

    onOccupancyChanged: {
        for (const key in root.registry) {
            if (root.envOccupied(Number(key)))
                root.everOccupied[key] = true;
        }

        reaper.restart();
    }

    // Occupancy is read again rather than taken from the signature that
    // scheduled this: the delay is there for a client that closes its window
    // and immediately maps a replacement, which reads as an empty environment
    // in between.
    function reapEmpty() {
        // Over a copy of the keys, because each removeEnv() rewrites the
        // registry being walked.
        for (const key of Object.keys(root.registry)) {
            const env = Number(key);

            if (env < root.firstTaskEnv || !root.everOccupied[key])
                continue;

            if (!root.envOccupied(env))
                root.removeEnv(env);
        }
    }

    Timer {
        id: reaper

        interval: 750

        onTriggered: root.reapEmpty()
    }

    function state() {
        return {
            current: {
                env: root.currentEnv,
                slot: root.currentSlot,
                workspace: root.activeId
            },
            envs: root.envs.map(env => ({
                        env,
                        cwd: root.cwdOf(env),
                        label: root.labelOf(env),
                        occupied: root.envOccupied(env)
                    }))
        };
    }

    // The directory is created by modules/user/quickshell/default.nix, because
    // FileView will not create a parent directory and the first write would
    // otherwise fail silently on a fresh machine.
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hcabel-shell"

    FileView {
        id: store

        path: root.stateDir + "/envs.json"

        atomicWrites: true
        watchChanges: true

        // Absent until the first environment is created, and a missing file is
        // not an error worth logging on every start.
        printErrors: false

        // Read before anything can ask for a free environment: an async load
        // leaves a window in which the registry looks empty, and allocating in
        // it would hand out an environment that is already taken.
        blockLoading: true

        onFileChanged: store.reload()
        onSaved: root.pending = ({})
    }
}
