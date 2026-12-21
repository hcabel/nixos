import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.core
import qs.components

Tab {
    id: root

    name: "EnvPicker"
    wantsFocus: true

    readonly property int listWidth: 560
    readonly property int listRows: 7
    readonly property int rowHeight: 34

    property string query: ""
    property var projects: []
    property string notice: ""

    // The prompts are modes of this tab rather than tabs of their own: TabState
    // allows one open at a time, so a second tab would close the picker and take
    // the selected row with it.
    property string mode: "list"

    // Held across a prompt so returning to the list restores what the prompt was
    // about. The query is kept out of the field while a prompt owns it, or
    // typing a name would re-filter the list underneath.
    property var pending: null
    property int pendingIndex: 0

    // What the confirmation is about: null until inspect answers, so the prompt
    // asks nothing until it knows what is at stake.
    property var risk: null

    function enterPrompt(mode, row, index) {
        root.pending = row;
        root.pendingIndex = index;
        root.notice = "";
        root.mode = mode;
        search.text = "";
    }

    function leavePrompt() {
        root.mode = "list";
        root.pending = null;
        root.risk = null;
        root.notice = "";
        search.text = root.query;
        list.currentIndex = root.pendingIndex;
    }

    function labelOf(path) {
        return String(path ?? "").replace(/\/+$/, "").split("/").pop();
    }

    // One row per working tree, flattened out of the projects task-env reports.
    // The project is carried on every row because leaf names repeat — two
    // projects each with a `main` tree are indistinguishable by label alone.
    readonly property var rows: {
        const out = [];

        for (const project of root.projects) {
            for (const tree of (project.trees ?? [])) {
                out.push({
                    tree,
                    project: project.dir,
                    projectLabel: root.labelOf(project.dir),
                    label: root.labelOf(tree),
                    inLayout: project.inLayout === true
                });
            }
        }

        return out;
    }

    readonly property var results: {
        const needle = root.query.trim().toLowerCase();

        if (needle === "")
            return root.rows;

        return root.rows.filter(row => row.label.toLowerCase().indexOf(needle) !== -1 || row.projectLabel.toLowerCase().indexOf(needle) !== -1 || row.tree.toLowerCase().indexOf(needle) !== -1);
    }

    onResultsChanged: list.currentIndex = 0

    function branchFrom(row, index) {
        if (!row)
            return;

        // Refused here rather than after a name has been typed: the layout is a
        // property of the project, so nothing the user enters can make it work.
        if (!row.inLayout) {
            root.notice = row.projectLabel + " is not a worktree project — convert it before branching";
            return;
        }

        root.enterPrompt("name", row, index);
    }

    function submitName(text) {
        const name = String(text ?? "").trim();

        if (name === "" || !root.pending)
            return;

        root.notice = "";
        brancher.command = ["task-env", "branch", root.pending.tree, name];
        brancher.running = true;
    }

    // A refusal leaves the prompt standing with the reason under it, rather than
    // closing the picker: every one of them — a name already taken, a naming
    // command that failed — is answered by typing a different name.
    function branchResult(out) {
        let result = null;

        try {
            result = JSON.parse(out);
        } catch (e) {}

        if (!result || result.error) {
            root.notice = result?.error ?? "could not create the worktree";
            return;
        }

        const refusal = TaskEnv.create(result.tree);

        if (refusal !== "") {
            root.notice = refusal;
            return;
        }

        TabState.close(root.name);
    }

    // The order design.md fixes: inspect, confirm, close windows, then remove.
    // `task-env remove` cannot be the probe — it deletes a clean tree outright,
    // which would leave an editor open on a directory that has gone.
    function deleteRow(row, index) {
        if (!row)
            return;

        // Answered from the list rather than by asking, because it is a count
        // the picker already has. The helper refuses it too; this only decides
        // whether a confirmation is worth offering, and for this one it is not.
        const project = root.projects.find(p => p.dir === row.project);

        if ((project?.trees?.length ?? 0) <= 1) {
            root.notice = row.projectLabel + " must keep a working tree to branch from";
            return;
        }

        root.enterPrompt("confirm", row, index);
        root.risk = null;
        inspector.command = ["task-env", "inspect", row.tree];
        inspector.running = true;
    }

    function inspectResult(out) {
        let result = null;

        try {
            result = JSON.parse(out);
        } catch (e) {}

        if (!result || result.error) {
            root.notice = result?.error ?? "could not inspect the worktree";
            return;
        }

        // Nothing at stake, so nothing to confirm.
        if (!result.dirty && !result.unpushed) {
            root.commitDelete();
            return;
        }

        root.risk = result;
    }

    // Windows first, then the tree: TaskEnv drops the binding and lands the view
    // before the directory stops existing.
    function commitDelete() {
        const row = root.pending;

        if (!row)
            return;

        const env = TaskEnv.envForDir(row.tree);

        if (env > 0)
            TaskEnv.removeEnv(env);

        remover.command = ["task-env", "remove", row.tree, "--force"];
        remover.running = true;
    }

    function removeResult(out) {
        let result = null;

        try {
            result = JSON.parse(out);
        } catch (e) {}

        root.leavePrompt();

        if (!result || result.error)
            root.notice = result?.error ?? "could not remove the worktree";

        scan.running = true;
    }

    function pick(row) {
        if (!row)
            return;

        const refusal = TaskEnv.create(row.tree);

        if (refusal !== "") {
            root.notice = refusal;
            return;
        }

        TabState.close(root.name);
    }

    // Rescanned on every open rather than watched: a worktree added since the
    // last look should show up, and the scan is two globs.
    onOpenChanged: {
        if (!root.open)
            return;

        root.mode = "list";
        root.pending = null;
        root.notice = "";
        search.text = "";
        scan.running = true;
        search.focusInput();
    }

    // task-env owns which roots are walked and how a tree maps to a project, so
    // the picker asks rather than scanning: the placement of a new tree has to
    // agree with the grouping of existing ones, and that only holds while one
    // thing decides both.
    Process {
        id: brancher

        stdout: StdioCollector {
            onStreamFinished: root.branchResult(this.text)
        }
    }

    Process {
        id: inspector

        stdout: StdioCollector {
            onStreamFinished: root.inspectResult(this.text)
        }
    }

    Process {
        id: remover

        stdout: StdioCollector {
            onStreamFinished: root.removeResult(this.text)
        }
    }

    Process {
        id: scan

        command: ["task-env", "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.projects = JSON.parse(this.text)?.projects ?? [];
                } catch (e) {
                    root.projects = [];
                    root.notice = "could not read the worktree list";
                }
            }
        }
    }

    Item {
        anchors.fill: parent

        implicitWidth: root.listWidth
        implicitHeight: header.implicitHeight + Style.gap + root.listRows * root.rowHeight

        ColumnLayout {
            anchors.fill: parent

            spacing: Style.gap

            ColumnLayout {
                id: header

                Layout.fillWidth: true

                spacing: Style.gap

                TitleText {
                    Layout.fillWidth: true

                    text: {
                        if (root.mode === "name")
                            return "New worktree";

                        if (root.mode === "confirm")
                            return "Delete worktree";

                        return "New environment";
                    }
                }

                InputBar {
                    id: search

                    Layout.fillWidth: true

                    placeholder: root.mode === "name" ? "Name for the new worktree…" : "Search worktrees…"

                    // Only the list mode filters. While a prompt owns the field
                    // its text is a name, not a query.
                    onTextChanged: {
                        if (root.mode === "list")
                            root.query = text;
                    }

                    onAccepted: {
                        if (root.mode === "name")
                            root.submitName(text);
                        else if (root.mode === "confirm")
                            root.commitDelete();
                        else if (root.mode === "list")
                            root.pick(root.results[list.currentIndex]);
                    }

                    onKeyPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            if (root.mode === "list")
                                TabState.close(root.name);
                            else
                                root.leavePrompt();
                        } else if (root.mode !== "list") {
                            // A prompt owns every other key, so Up/Down do not
                            // move a selection that is not on screen.
                            return;
                        } else if (event.key === Qt.Key_Up) {
                            list.decrementCurrentIndex();
                        } else if (event.key === Qt.Key_Down) {
                            list.incrementCurrentIndex();
                        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ShiftModifier)) {
                            root.branchFrom(root.results[list.currentIndex], list.currentIndex);
                        } else if (event.key === Qt.Key_Delete) {
                            // Delete and not Backspace: Backspace is needed to
                            // edit the query, and in a fuzzy finder the cursor
                            // sits at the end, so Delete is otherwise unused.
                            root.deleteRow(root.results[list.currentIndex], list.currentIndex);
                        } else {
                            return;
                        }

                        event.accepted = true;
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // The project the tree will land in is known from the selected
                // row, so it is shown. The leaf is not: the naming command does
                // not run until submission, and a locally guessed name it then
                // overrides would be a path the user is not going to get.
                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top

                    spacing: Style.gap

                    visible: root.mode === "name"

                    DetailText {
                        Layout.fillWidth: true

                        text: "branching from " + (root.pending?.label ?? "")
                    }

                    TitleText {
                        Layout.fillWidth: true

                        text: (root.pending?.project ?? "") + "/…"

                        font.pixelSize: Style.fontSizeDetail
                        elide: Text.ElideLeft
                    }

                    DetailText {
                        Layout.fillWidth: true

                        text: "the name is resolved when you press enter"
                        wrapMode: Text.WordWrap
                    }
                }

                // Names which of the two applies rather than saying "unsaved
                // work": uncommitted changes are on disk and recoverable by
                // looking, whereas commits on no remote vanish with the branch.
                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top

                    spacing: Style.gap

                    visible: root.mode === "confirm"

                    DetailText {
                        Layout.fillWidth: true

                        text: "delete " + (root.pending?.label ?? "")
                    }

                    TitleText {
                        Layout.fillWidth: true

                        text: root.pending?.tree ?? ""

                        font.pixelSize: Style.fontSizeDetail
                        elide: Text.ElideLeft
                    }

                    DetailText {
                        Layout.fillWidth: true

                        wrapMode: Text.WordWrap
                        color: Style.danger
                        visible: root.risk !== null
                        text: {
                            if (!root.risk)
                                return "";

                            const parts = [];

                            if (root.risk.dirty)
                                parts.push("uncommitted changes");

                            if (root.risk.unpushed)
                                parts.push("commits that are on no remote");

                            return "this worktree holds " + parts.join(" and ");
                        }
                    }

                    DetailText {
                        Layout.fillWidth: true

                        wrapMode: Text.WordWrap
                        visible: root.risk !== null
                        text: "enter deletes it and its local branch, escape cancels"
                    }
                }

                ListView {
                    id: list

                    anchors.fill: parent

                    visible: root.mode === "list"

                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    model: root.results

                    delegate: Button {
                        id: row

                        required property var modelData
                        required property int index

                        width: list.width
                        height: root.rowHeight

                        border.width: list.currentIndex === row.index ? 1 : 0
                        border.color: Style.accent

                        readonly property int env: TaskEnv.envForDir(row.modelData.tree)

                        onClicked: root.pick(row.modelData)
                        onHoveredChanged: {
                            if (hovered)
                                list.currentIndex = row.index;
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Style.gap
                            anchors.rightMargin: Style.gap

                            spacing: Style.gap

                            DetailText {
                                text: row.modelData.projectLabel + " /"
                            }

                            TitleText {
                                text: row.modelData.label

                                font.pixelSize: Style.fontSizeDetail
                            }

                            // Only on a tree that already has one, so the list
                            // reads as "these are open" rather than numbering
                            // every row.
                            DetailText {
                                visible: row.env !== -1

                                text: "env " + row.env
                                color: Style.accent
                            }

                            DetailText {
                                Layout.fillWidth: true

                                text: row.modelData.tree
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideLeft
                            }
                        }
                    }
                }

                DetailText {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom

                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap

                    visible: root.notice !== "" || (root.mode === "list" && list.count === 0)
                    color: root.notice === "" ? Style.textMuted : Style.danger
                    text: {
                        if (root.notice !== "")
                            return root.notice;

                        return root.query === "" ? "No worktrees under the configured roots" : "No match for “" + root.query + "”";
                    }
                }
            }
        }
    }
}
