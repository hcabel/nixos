import QtQuick
import qs.core

// The ✕ a row reveals on hover. Faded in rather than shown, so the input
// handlers have to be gated on `revealed` as well — a zero-opacity item still
// takes taps.
Rectangle {
    id: root

    property bool revealed: false

    signal activated

    implicitWidth: 18
    implicitHeight: 18

    radius: 6
    opacity: root.revealed ? 1 : 0
    color: Style.fade(Style.text, 0.08)

    Behavior on opacity {
        Ease {}
    }

    Text {
        anchors.centerIn: parent

        text: "✕"
        color: Style.fade(Style.text, 0.6)
        font.family: Style.fontFamily
        font.pixelSize: 9
    }

    HoverHandler {
        enabled: root.revealed

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: root.revealed

        onTapped: root.activated()
    }
}
