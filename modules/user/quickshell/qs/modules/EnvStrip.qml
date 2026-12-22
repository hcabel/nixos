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
    readonly property real chipWidth: 14
    readonly property real pillWidth: 20
    readonly property real glowBlur: 10
    readonly property real glowOpacity: 0.6

    readonly property real beadEmpty: 0.15
    readonly property real beadOccupied: 0.75
    readonly property real beadHovered: 0.45

    // An environment waiting on the user has to be tellable from one that has
    // merely finished with the colour disregarded, so each level is a shape or
    // a motion first: a ring leaving a filled chip, a mark travelling inside a
    // dim one, an outline with nothing in it, and the bare bead for an
    // environment whose agent is not waiting on anything.
    readonly property real sweepSize: 5
    readonly property real sweepInset: 2
    readonly property real sweepTint: 0.7
    readonly property real workingTint: 0.22
    readonly property int sweepDuration: 1400
    readonly property int sweepPause: 200
    readonly property int pulseDuration: 1500
    readonly property real pulseScale: 2.2
    readonly property real pulseOpacity: 0.9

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

                readonly property string level: AgentState.levelOf(chip.env)
                readonly property bool flagged: chip.level !== "none"

                // Flagged and current are never the same environment — arriving
                // in one clears it — so the three widths cannot collide.
                readonly property real span: chip.current ? root.pillWidth : chip.flagged ? root.chipWidth : root.beadSize

                Layout.fillHeight: true

                implicitWidth: chip.span + Style.gap

                Item {
                    anchors.centerIn: parent

                    width: chip.span
                    height: root.beadSize

                    Behavior on width {
                        Ease {}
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
                            Ease {}
                        }
                    }

                    Rectangle {
                        id: bead

                        anchors.fill: parent

                        radius: 4
                        color: {
                            if (chip.current)
                                return Style.accent;

                            if (chip.level === "blocked")
                                return Style.danger;

                            // Nothing in it: the outline is the whole form, so
                            // finished reads as "nobody is waiting on you".
                            if (chip.level === "finished")
                                return "transparent";

                            if (chip.level === "working")
                                return Style.fade(Style.text, root.workingTint);

                            const base = chip.occupied ? root.beadOccupied : root.beadEmpty;

                            return Style.fade(Style.text, beadHover.hovered ? Math.max(base, root.beadHovered) : base);
                        }

                        border.width: chip.level === "finished" ? 1 : 0
                        border.color: Style.accent

                        Behavior on color {
                            ColorEase {}
                        }
                    }

                    // Travels inside the chip instead of the chip itself
                    // breathing, which would be the same motion as the ring
                    // below at a different speed. Inset so it never reaches the
                    // rounded ends, which clipping would square off.
                    Rectangle {
                        id: sweep

                        anchors.verticalCenter: bead.verticalCenter

                        width: root.sweepSize
                        height: bead.height - root.sweepInset * 2
                        radius: sweep.height / 2

                        color: Style.fade(Style.text, root.sweepTint)

                        visible: chip.level === "working"

                        SequentialAnimation {
                            running: sweep.visible
                            loops: Animation.Infinite

                            NumberAnimation {
                                target: sweep
                                property: "x"
                                from: root.sweepInset
                                to: bead.width - sweep.width - root.sweepInset
                                duration: root.sweepDuration
                                easing.type: Easing.InOutQuad
                            }

                            PauseAnimation {
                                duration: root.sweepPause
                            }

                            NumberAnimation {
                                target: sweep
                                property: "x"
                                from: bead.width - sweep.width - root.sweepInset
                                to: root.sweepInset
                                duration: root.sweepDuration
                                easing.type: Easing.InOutQuad
                            }

                            PauseAnimation {
                                duration: root.sweepPause
                            }
                        }
                    }

                    // Leaves the chip rather than pulsing it, so what says "this
                    // one needs a decision" is a shape crossing the gap between
                    // beads and not a shade of the bead itself.
                    Rectangle {
                        id: ring

                        anchors.centerIn: bead

                        width: bead.width
                        height: bead.height
                        radius: bead.radius

                        color: "transparent"
                        border.width: 1
                        border.color: Style.danger

                        visible: chip.level === "blocked"

                        ParallelAnimation {
                            running: ring.visible
                            loops: Animation.Infinite

                            NumberAnimation {
                                target: ring
                                property: "scale"
                                from: 1
                                to: root.pulseScale
                                duration: root.pulseDuration
                                easing.type: Easing.OutCubic
                            }

                            NumberAnimation {
                                target: ring
                                property: "opacity"
                                from: root.pulseOpacity
                                to: 0
                                duration: root.pulseDuration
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

                text: TaskEnv.nameOf(TaskEnv.currentEnv)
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
