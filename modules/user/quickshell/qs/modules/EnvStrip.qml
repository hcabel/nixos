import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import qs.core

// One bead per task environment, with only the current one named. Three
// worktree labels would not fit beside the nine slot indicators and the status
// modules, and the full list is a keypress away in the picker.
Item {
    id: root

    readonly property real beadSize: 8
    readonly property real pillWidth: 20
    readonly property real glowBlur: 10
    readonly property real glowOpacity: 0.6

    readonly property real beadEmpty: 0.15
    readonly property real beadOccupied: 0.75
    readonly property real beadHovered: 0.45

    function nameOf(env) {
        const label = TaskEnv.labelOf(env);
        return label !== "" ? label : "env " + env;
    }

    implicitWidth: row.implicitWidth
    implicitHeight: Style.insets.top

    RowLayout {
        id: row

        anchors.fill: parent

        spacing: 0

        Repeater {
            model: TaskEnv.envs

            delegate: Item {
                id: chip

                required property var modelData

                readonly property int env: chip.modelData
                readonly property bool current: chip.env === TaskEnv.currentEnv
                readonly property bool occupied: TaskEnv.envOccupied(chip.env)

                Layout.fillHeight: true

                implicitWidth: (chip.current ? root.pillWidth : root.beadSize) + Style.gap

                Item {
                    anchors.centerIn: parent

                    width: chip.current ? root.pillWidth : root.beadSize
                    height: root.beadSize

                    Behavior on width {
                        NumberAnimation {
                            duration: Style.duration
                            easing.type: Easing.OutCubic
                        }
                    }

                    RectangularShadow {
                        anchors.fill: bead

                        radius: bead.radius
                        blur: root.glowBlur
                        spread: 0
                        offset: Qt.vector2d(0, 0)
                        color: Style.accent

                        opacity: chip.current ? root.glowOpacity : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Style.duration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Rectangle {
                        id: bead

                        anchors.fill: parent

                        radius: 4
                        color: {
                            if (chip.current)
                                return Style.accent;

                            const base = chip.occupied ? root.beadOccupied : root.beadEmpty;

                            return Qt.rgba(Style.text.r, Style.text.g, Style.text.b, beadHover.hovered ? Math.max(base, root.beadHovered) : base);
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: Style.duration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                HoverHandler {
                    id: beadHover

                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    onTapped: TaskEnv.focusEnvSlot(chip.env, TaskEnv.landingSlot(chip.env))
                }
            }
        }

        Item {
            id: nameForm

            Layout.leftMargin: Style.gap / 2
            Layout.alignment: Qt.AlignVCenter

            implicitWidth: name.implicitWidth
            implicitHeight: name.implicitHeight

            Text {
                id: name

                anchors.fill: parent

                text: root.nameOf(TaskEnv.currentEnv)
                color: Style.accent

                font.family: Style.fontFamily
                font.pixelSize: Style.fontSizeLabel

                visible: false
            }

            MultiEffect {
                anchors.fill: name

                source: name
                autoPaddingEnabled: true

                shadowEnabled: true
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
                shadowBlur: 1.0
                blurMax: 24
                shadowColor: Style.accent
                shadowOpacity: root.glowOpacity
            }
        }
    }
}
