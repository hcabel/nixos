import QtQuick
import QtQuick.Layouts
import qs.core
import qs.components

// What the bar's beads leave out. The indicator says an environment needs
// something and deliberately not what; this is the one keypress that answers
// it, by naming every environment and the state of the agent in it.
Panel {
    id: root

    name: "agent"

    // Narrower than the right edge's 420: these are one line each, where a
    // notification card or a device row carries wrapped text.
    depth: 300

    // Working is left out of the count on purpose — it is the one level that is
    // not waiting on anybody, and counting it would make a bar full of busy
    // agents read as a bar full of demands.
    readonly property int waiting: {
        let n = 0;

        for (const env in AgentState.levels) {
            const level = AgentState.levels[env];

            if (level === "blocked" || level === "finished")
                n++;
        }

        return n;
    }

    ColumnLayout {
        anchors.fill: parent

        spacing: Style.gap

        TitleText {
            text: "agents"
            font.pixelSize: 13
        }

        Text {
            Layout.fillWidth: true
            Layout.bottomMargin: 2

            text: root.waiting === 0 ? "NOTHING WAITING" : root.waiting + " WAITING"

            color: Style.fade(Style.text, 0.42)
            font.family: Style.fontFamily
            font.pixelSize: Style.fontSizeLabel
            font.letterSpacing: 0.7
            elide: Text.ElideRight
        }

        // A Repeater rather than a ListView: there are ten environments at the
        // very most, so there is nothing to recycle and nothing to scroll.
        Repeater {
            model: TaskEnv.envs

            delegate: RowLayout {
                id: entry

                required property var modelData

                readonly property int env: entry.modelData
                readonly property bool current: entry.env === TaskEnv.currentEnv
                readonly property string level: AgentState.levelOf(entry.env)

                Layout.fillWidth: true

                spacing: 9

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter

                    implicitWidth: 8
                    implicitHeight: 8

                    radius: 4
                    color: {
                        if (entry.level === "blocked")
                            return Style.danger;

                        if (entry.level === "finished")
                            return Style.accent;

                        if (entry.level === "working")
                            return Style.fade(Style.text, 0.45);

                        return Style.fade(Style.text, 0.15);
                    }

                    Behavior on color {
                        ColorEase {}
                    }
                }

                Text {
                    Layout.fillWidth: true

                    text: TaskEnv.nameOf(entry.env)

                    color: entry.current ? Style.accent : Style.text
                    font.family: Style.fontFamily
                    font.pixelSize: Style.fontSizeDetail
                    elide: Text.ElideRight
                }

                // Blank rather than the word "none": the dot already says an
                // environment has nothing waiting, and the column is there to
                // be scanned for the few rows that do.
                DetailText {
                    Layout.alignment: Qt.AlignVCenter

                    text: {
                        if (entry.level === "none" || entry.current)
                            return ""
                        return entry.level
                    }
                    color: entry.level === "blocked" ? Style.danger : Style.textMuted
                }

                TapHandler {
                    onTapped: TaskEnv.focusEnvSlot(entry.env, TaskEnv.landingSlot(entry.env))
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
