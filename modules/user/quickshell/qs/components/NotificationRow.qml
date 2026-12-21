import QtQuick
import QtQuick.Layouts
import qs.core

Rectangle {
    id: root

    required property var notification

    readonly property bool critical: Notifications.isCritical(root.notification)
    readonly property bool hovered: hover.hovered

    signal dismissed

    implicitHeight: pad.implicitHeight + 24

    radius: Style.cornerSmall
    color: root.hovered ? Qt.tint(Style.surfaceCard, Style.fade(Style.text, 0.07)) : Style.surfaceCard

    Behavior on color {
        ColorEase {}
    }

    HoverHandler {
        id: hover
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton

        onTapped: root.dismissed()
    }

    RowLayout {
        id: pad

        anchors.fill: parent
        anchors.margins: 12

        spacing: Style.gap + 1

        Rectangle {
            Layout.fillHeight: true

            implicitWidth: 2

            radius: 1
            color: Notifications.tintOf(root.notification)
        }

        ColumnLayout {
            Layout.fillWidth: true

            spacing: 5

            RowLayout {
                Layout.fillWidth: true

                spacing: 9

                Text {
                    Layout.fillWidth: true

                    text: root.notification?.summary ?? ""

                    color: Style.text
                    font.family: Style.fontFamily
                    font.pixelSize: Style.fontSizeDetail
                    font.bold: true
                    elide: Text.ElideRight
                }

                // The time and the dismiss button share one slot, sized to the
                // wider of the two so nothing shifts when the row is hovered.
                Item {
                    Layout.alignment: Qt.AlignVCenter

                    implicitWidth: Math.max(18, time.implicitWidth)
                    implicitHeight: 18

                    Text {
                        id: time

                        anchors.centerIn: parent

                        text: Notifications.timeOf(root.notification)
                        opacity: root.hovered ? 0 : 1

                        color: Style.fade(Style.text, 0.28)
                        font.family: Style.fontFamily
                        font.pixelSize: Style.fontSizeLabel

                        Behavior on opacity {
                            Ease {}
                        }
                    }

                    DismissButton {
                        anchors.centerIn: parent

                        revealed: root.hovered

                        onActivated: root.dismissed()
                    }
                }
            }

            Text {
                Layout.fillWidth: true

                visible: text !== ""
                text: root.notification?.body ?? ""

                color: Style.fade(Style.text, 0.6)
                font.family: Style.fontFamily
                font.pixelSize: Style.fontSizeDetail

                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            NotificationActions {
                Layout.fillWidth: true
                Layout.topMargin: 2

                notification: root.notification
            }
        }
    }
}
