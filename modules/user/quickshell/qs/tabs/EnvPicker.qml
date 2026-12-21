import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.core
import qs.components

Tab {
    id: root

    name: "EnvPicker"
    wantsFocus: true

    readonly property int listWidth: 420
    readonly property int listRows: 7
    readonly property int rowHeight: 34

    property string query: ""
    property var candidates: []
    property string notice: ""

    readonly property var roots: {
        try {
            const parsed = JSON.parse(rootsFile.text());

            return parsed?.roots ?? [];
        } catch (e) {
            return [];
        }
    }

    // A root is either a project itself or a directory of them, and the user has
    // both: ~/nixos is a checkout, ~/aive holds a worktree per task. Offering any
    // git working tree found at the root or one level under it covers both
    // without a second config key — and keeps a root's non-project children
    // (hosts/, modules/) out of the list. A worktree's .git is a file rather
    // than a directory, hence -e and not -d.
    readonly property string scanScript: {
        let out = "";

        for (const dir of root.roots) {
            const quoted = TaskEnv.shellQuote(dir);

            out += "[ -e " + quoted + "/.git ] && printf '%s\\n' " + quoted + "; ";
            out += "for d in " + quoted + "/*/; do [ -e \"${d%/}/.git\" ] && printf '%s\\n' \"${d%/}\"; done; ";
        }

        return out + "true";
    }

    function labelOf(path) {
        return path.replace(/\/+$/, "").split("/").pop();
    }

    readonly property var results: {
        const needle = root.query.trim().toLowerCase();

        if (needle === "")
            return root.candidates;

        return root.candidates.filter(p => root.labelOf(p).toLowerCase().indexOf(needle) !== -1 || p.toLowerCase().indexOf(needle) !== -1);
    }

    onResultsChanged: list.currentIndex = 0

    function pick(path) {
        if (!path)
            return;

        const refusal = TaskEnv.create(path);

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

        root.notice = "";
        search.text = "";
        scan.running = true;
        search.focusInput();
    }

    FileView {
        id: rootsFile

        path: (Quickshell.env("XDG_CONFIG_HOME") || (TaskEnv.home + "/.config")) + "/hcabel-shell/env-roots.json"

        blockLoading: true
        watchChanges: true
        printErrors: false

        onFileChanged: rootsFile.reload()
    }

    Process {
        id: scan

        command: ["sh", "-c", root.scanScript]

        stdout: StdioCollector {
            onStreamFinished: root.candidates = this.text.split("\n").filter(l => l !== "")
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

                    text: "New environment"
                }

                InputBar {
                    id: search

                    Layout.fillWidth: true

                    placeholder: "Search worktrees…"

                    onTextChanged: root.query = text
                    onAccepted: root.pick(root.results[list.currentIndex])

                    onKeyPressed: event => {
                        if (event.key === Qt.Key_Escape)
                            TabState.close(root.name);
                        else if (event.key === Qt.Key_Up)
                            list.decrementCurrentIndex();
                        else if (event.key === Qt.Key_Down)
                            list.incrementCurrentIndex();
                        else
                            return;

                        event.accepted = true;
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: list

                    anchors.fill: parent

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

                            TitleText {
                                text: root.labelOf(row.modelData)

                                font.pixelSize: Style.fontSizeDetail
                            }

                            DetailText {
                                Layout.fillWidth: true

                                text: row.modelData
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideLeft
                            }
                        }
                    }
                }

                DetailText {
                    anchors.centerIn: parent

                    visible: list.count === 0 || root.notice !== ""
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
