import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import qs.core
import qs.components

Item {
    id: root

    required property ShellScreen screen

    // Read from TaskEnv rather than from this screen's monitor: it is the one
    // owner of where in the grid the session is, and deriving a second answer
    // here drifted from it.
    readonly property int activeId: TaskEnv.activeId
    readonly property int env: TaskEnv.currentEnv

    // Null until Hyprland has actually created the workspace, which it only
    // does on first use — every slot is drawn regardless.
    function workspaceFor(id) {
        return Hyprland.workspaces.values.find(w => w.id === id) ?? null;
    }

    readonly property real beadSize: 8
    readonly property real pillWidth: 26
    readonly property real glowBlur: 10
    readonly property real glowOpacity: 0.6

    // Text needs more alpha than a dot to stay legible at the same weight.
    readonly property real dotEmpty: 0.15
    readonly property real dotOccupied: 0.75
    readonly property real nameEmpty: 0.15
    readonly property real nameOccupied: 0.75
    readonly property real slotHovered: 0.45

    implicitWidth: row.implicitWidth
    implicitHeight: Style.insets.top

    RowLayout {
        id: row

        anchors.fill: parent

        // The slots pad themselves so their hit areas tile edge to edge.
        spacing: 0

        Repeater {
            model: Style.workspaceCount

            delegate: Item {
                id: slot

                required property int index

                readonly property int number: slot.index + 1
                readonly property int id: TaskEnv.workspaceId(root.env, slot.number)
                readonly property var ws: root.workspaceFor(slot.id)
                readonly property bool active: slot.id === root.activeId
                readonly property bool occupied: (slot.ws?.toplevels?.values?.length ?? 0) > 0

                readonly property string label: Style.slotRoles[slot.number]?.label ?? ""
                readonly property bool named: slot.label !== ""

                function shade(empty, full) {
                    const base = slot.occupied ? full : empty;

                    return Qt.rgba(Style.text.r, Style.text.g, Style.text.b, slotHover.hovered ? Math.max(base, root.slotHovered) : base);
                }

                // Full strip height, so a 7px bead is still comfortably clickable.
                Layout.fillHeight: true

                implicitWidth: (slot.named ? nameForm.width : beadForm.width) + Style.gap

                Item {
                    id: beadForm

                    anchors.centerIn: parent

                    visible: !slot.named

                    width: slot.active ? root.pillWidth : root.beadSize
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

                        opacity: slot.active ? root.glowOpacity : 0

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
                        color: slot.active ? Style.accent : slot.shade(root.dotEmpty, root.dotOccupied)

                        Behavior on color {
                            ColorAnimation {
                                duration: Style.duration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                Item {
                    id: nameForm

                    anchors.centerIn: parent

                    visible: slot.named

                    width: name.implicitWidth
                    height: name.implicitHeight

                    Text {
                        id: name

                        anchors.fill: parent

                        text: slot.label
                        color: slot.active ? Style.accent : slot.shade(root.nameEmpty, root.nameOccupied)

                        visible: false

                        Behavior on color {
                            ColorAnimation {
                                duration: Style.duration
                                easing.type: Easing.OutCubic
                            }
                        }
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
                        shadowOpacity: slot.active ? root.glowOpacity : 0

                        Behavior on shadowOpacity {
                            NumberAnimation {
                                duration: Style.duration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                HoverHandler {
                    id: slotHover

                    cursorShape: Qt.PointingHandCursor
                }

                // Through TaskEnv rather than dispatching directly, so clicking
                // an empty role slot starts its application exactly as the
                // keybind does.
                TapHandler {
                    onTapped: TaskEnv.focusEnvSlot(root.env, slot.number)
                }
            }
        }
    }
}
