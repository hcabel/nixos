pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The task grid. A workspace id encodes both axes — id = env * stride + slot —
// so nothing about the layout has to be stored for it to survive a reload.
Singleton {
    id: root

    readonly property int slotCount: Style.workspaceCount
    readonly property int envCount: Style.envCount

    // Slot 0 does not exist — it would collide with the environment's own
    // multiple — so environment 2 owns 21..29 and 10, 20, 30 … fall outside.
    readonly property int stride: 10

    // Environment 0 holds workspaces 1..9: where the session starts and the
    // home for anything belonging to no task. Never handed out as a task.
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

    // Overlay workspaces carry negative ids, and the stride multiples are the
    // gap above; neither is a position in the grid.
    function isGridWorkspace(id) {
        return id > 0 && root.slotOf(id) !== 0;
    }

    readonly property HyprlandMonitor monitor: Hyprland.focusedMonitor
    readonly property int activeId: root.monitor?.activeWorkspace?.id ?? -1

    // Held rather than derived from activeId, so raising an overlay does not
    // read as having left the task.
    property int currentEnv: 0
    property int currentSlot: 1

    onActiveIdChanged: {
        if (!root.isGridWorkspace(root.activeId))
            return;

        root.currentEnv = root.envOf(root.activeId);
        root.currentSlot = root.slotOf(root.activeId);
    }

    // --- occupancy, read from Hyprland and never stored ------------------
    // Derived on every read, so the registry cannot disagree with reality.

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
    // created from outside the shell shows up.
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

    // env -> { cwd }; the label is derived so the two cannot drift. Read
    // straight off the file rather than mirrored on a load signal: with
    // blockLoading below the first read blocks, so the registry is never
    // briefly empty and freeEnv() cannot hand out an environment already in use.
    readonly property var stored: {
        try {
            const parsed = JSON.parse(store.text());

            return parsed && typeof parsed === "object" ? parsed : ({});
        } catch (e) {
            return ({});
        }
    }

    // A write lands asynchronously, so the entry create() has just bound is not
    // in `stored` yet when it launches the agent — which would start it in
    // $HOME. Overlaid here until it lands; `saved` clears it so a later
    // hand-edit of the file is not masked by a stale entry.
    property var pending: ({})

    readonly property var registry: Object.assign({}, root.stored, root.pending)

    function cwdOf(env) {
        return root.registry[env]?.cwd ?? "";
    }

    // Compared rather than used as a key, so a trailing slash on either side
    // cannot make the same directory look like two.
    function normalizeDir(cwd) {
        return String(cwd ?? "").replace(/\/+$/, "");
    }

    // The last path segment — what an environment and a picker row are both
    // named after. Here rather than in the picker so one place decides it.
    function leafOf(path) {
        return root.normalizeDir(path).split("/").pop();
    }

    function labelOf(env) {
        return root.leafOf(root.cwdOf(env));
    }

    // What a view calls an environment out loud: its directory's leaf, or the
    // number itself for one that has no directory — environment 0, and anything
    // reached by hand. Here rather than in each view so the bar and the panel
    // cannot end up calling the same environment two different things.
    function nameOf(env) {
        const label = root.labelOf(env);

        if (label !== "")
            return label
        if (env === 0)
            return "home"
        return "env " + env;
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

        // Or the number, handed out again, would start already marked and be
        // reaped before its agent could map a window.
        delete root.everOccupied[env];

        // Or the flag outlives the task it was about: AgentPanel lists every
        // flagged environment, and the number handed out next inherits it.
        AgentState.clearLevel(env);
    }

    function persist(next) {
        root.pending = next;
        store.setText(JSON.stringify(next, null, 2) + "\n");
    }

    // --- navigation ------------------------------------------------------
    // Dispatched rather than acting on the workspace object: one Hyprland has
    // not created yet has no object. The Lua form is what its new parser wants.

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

    // Two layers of quoting: Hyprland hands the command to a shell, and that
    // command is itself a Lua string in the payload. Either one wrong turns a
    // path with a space into two arguments.
    function shellQuote(value) {
        return "'" + String(value).replace(/'/g, "'\\''") + "'";
    }

    function luaQuote(value) {
        return '"' + String(value).replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
    }

    // The shell validates the directory, since QML cannot stat a path
    // synchronously and the registry can outlive its worktree: a deleted
    // directory degrades to $HOME rather than failing the launch.
    function launchCommand(env, slot) {
        const role = root.roleOf(slot);
        const fallback = root.shellQuote(root.home);

        return "d=" + root.shellQuote(root.launchDir(env)) + "; [ -d \"$d\" ] || d=" + fallback + "; " + role.command.replace("{cwd}", '"$d"');
    }

    // A one-shot window rule bound to this process only, so the slot is
    // populated without the application being pinned there for good. See
    // modules/user/hypr/autostart.nix for the mechanism.
    function launchRole(env, slot) {
        if (!root.roleOf(slot))
            return;

        const target = root.workspaceId(env, slot) + " silent";

        Hyprland.dispatch("hl.dsp.exec_cmd(" + root.luaQuote(root.launchCommand(env, slot)) + ", { workspace = " + root.luaQuote(target) + " })");
    }

    // Environment 0 gets no argument, so hypr-terminal keeps inheriting the
    // focused terminal's directory.
    function terminal() {
        const cwd = root.cwdOf(root.currentEnv);
        const cmd = cwd === "" ? "hypr-terminal" : "hypr-terminal " + root.shellQuote(cwd);

        Hyprland.dispatch("hl.dsp.exec_cmd(" + root.luaQuote(cmd) + ")");
    }

    function validSlot(slot) {
        return Number.isInteger(slot) && slot >= 1 && slot <= root.slotCount;
    }

    function focusEnvSlot(env, slot) {
        if (!root.validSlot(slot))
            return;

        if (!root.slotOccupied(env, slot))
            root.launchRole(env, slot);

        root.focusWorkspace(root.workspaceId(env, slot));
    }

    function focusSlot(slot) {
        root.focusEnvSlot(root.currentEnv, slot);
    }

    function moveToSlot(slot) {
        if (!root.validSlot(slot))
            return;

        root.moveWindowToWorkspace(root.workspaceId(root.currentEnv, slot));
    }

    // Steps over the environments that exist rather than over 0..envCount, so
    // navigation never strands the user in an empty decade.
    function envStep(dir) {
        const list = root.envs;
        const at = list.indexOf(root.currentEnv);

        // Standing somewhere the list does not cover — a bare workspace reached
        // by hand — stepping would otherwise do nothing and leave no way out.
        if (at === -1)
            return list[0];

        const next = dir === "prev" ? at - 1 : at + 1;

        return list[(next + list.length) % list.length];
    }

    // Where arriving in an environment puts you. The slot you were in first, so
    // a round trip returns you; then anything occupied, since an environment
    // with windows should not be entered through a blank slot. Nothing open
    // falls back to the terminal, because landing launches the slot's role and
    // stepping through environments should not start an agent in each one.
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
    // environment should keep its role.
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
        // A worktree that already has an environment goes there rather than
        // allocating a second one for the same tree. It lands on the stepping
        // slot, not the agent slot: the environment is already running.
        const existing = root.envForDir(cwd);

        if (existing !== -1) {
            root.focusEnvSlot(existing, root.landingSlot(existing));

            return "";
        }

        const env = root.freeEnv();

        if (env === -1)
            return "no free environment";

        root.bind(env, cwd);

        // The terminal and not the agent, because opening a task should not
        // start an agent the user did not ask for — its slot key does that.
        // Named explicitly rather than through focusSlot(), since currentEnv is
        // still the environment being left and that would land in the wrong
        // decade.
        root.focusEnvSlot(env, Style.terminalSlot);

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

    // Where to land after removing the environment you were standing in: the one
    // before it in `envs`, which never wraps, since environment 0 always exists
    // and always sorts first.
    function envBefore(env) {
        const list = root.envs;
        const at = list.indexOf(env);

        return at <= 0 ? 0 : list[at - 1];
    }

    // Open windows do not block this — what protects unfinished work is the
    // caller's check on the worktree's uncommitted and unpushed state. The
    // binding is dropped even if a close failed, because launchDir() degrades a
    // missing directory to $HOME and a stale entry would quietly start the next
    // agent in the wrong place.
    function removeEnv(env) {
        if (env === 0)
            return "environment 0 cannot be removed";

        // Read before the environment is taken apart, since afterwards it is
        // gone from `envs`. Removing any other must not move the view.
        const landing = root.currentEnv === env ? root.envBefore(env) : -1;

        root.closeEnv(env);
        root.unbind(env);

        if (landing !== -1)
            root.focusEnvSlot(landing, root.landingSlot(landing));

        return "";
    }

    // --- reaping ---------------------------------------------------------
    // A task with nothing open in it is over, so its binding goes: left behind
    // it would keep a bead in the bar and count against freeEnv(). Only the
    // binding — the worktree is removed from the picker and nowhere else.

    // A signature rather than an object, so the change signal fires on a real
    // transition. Reading the Hyprland models through envOccupied() is what
    // makes this re-evaluate when a window maps or closes.
    readonly property string occupancy: {
        const parts = [];

        for (const key in root.registry)
            parts.push(key + ":" + (root.envOccupied(Number(key)) ? 1 : 0));

        return parts.join(",");
    }

    // Environments that have held a window at least once. Without it nothing
    // created would survive: between bind() and the agent mapping its first
    // window, an environment looks exactly like one that has just finished. The
    // cost is that this starts over on each shell start, so an environment left
    // bound and empty is never reaped — the keybind and picker still remove it.
    property var everOccupied: ({})

    onOccupancyChanged: {
        for (const key in root.registry) {
            if (root.envOccupied(Number(key)))
                root.everOccupied[key] = true;
        }

        reaper.restart();
    }

    // Occupancy is read again rather than taken from the signature that
    // scheduled this: the delay exists for a client that closes a window and
    // immediately maps a replacement, which reads as empty in between.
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

    // Created by modules/user/quickshell/default.nix: FileView will not create
    // a parent, and the first write would otherwise fail silently.
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hcabel-shell"

    FileView {
        id: store

        path: root.stateDir + "/envs.json"

        atomicWrites: true
        watchChanges: true

        // Absent until the first environment is created, which is not worth
        // logging on every start.
        printErrors: false

        // Read before anything can ask for a free environment: an async load
        // leaves a window in which the registry looks empty.
        blockLoading: true

        onFileChanged: store.reload()
        onSaved: root.pending = ({})
    }
}
