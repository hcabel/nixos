import QtQuick
import qs.core

Rectangle {
    id: root

    signal clicked

    // A button that only exists to be a surface: no cursor, no hover lift, no
    // taps. Chips in the bar that merely display something use this.
    property bool interactive: true

    readonly property bool hovered: hover.hovered
    readonly property bool pressed: tap.pressed

    default property alias content: pad.data

    radius: Style.cornerSmall
    color: Style.fade(Style.text, root.pressed ? 0.22 : root.hovered ? 0.16 : 0.08)

    Behavior on color {
        ColorEase {}
    }

    HoverHandler {
        id: hover

        enabled: root.interactive

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        id: tap

        enabled: root.interactive

        onTapped: root.clicked()
    }

    Item {
        id: pad

        anchors.fill: parent
    }
}
