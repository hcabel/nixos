import QtQuick
import QtQuick.Layouts
import qs.core
import qs.components

BarChip {
    id: root

    spacing: 12

    // Absent rather than empty when nothing has been reported: an empty meter
    // says the quota is untouched, which is a different claim from having
    // nothing to report. Same reason Battery hides without a battery.
    visible: ClaudeUsage.available

    Gauge {
        label: "5H"
        value: ClaudeUsage.fiveHour.value
    }

    Gauge {
        label: "7D"
        value: ClaudeUsage.sevenDay.value
    }

    component Gauge: RowLayout {
        id: gauge

        required property string label
        required property real value

        // Past four fifths of a window there is little enough left that the
        // number is worth reading, so the meter stops looking like its
        // neighbours before the user has read anything.
        readonly property bool tight: gauge.value >= 0.8
        readonly property color tone: gauge.tight ? Style.danger : Style.accent

        spacing: 6

        Text {
            text: gauge.label

            color: Style.textMuted
            font.family: Style.fontFamily
            font.pixelSize: Style.fontSizeDetail
            font.letterSpacing: 0.8
        }

        Meter {
            value: gauge.value
            fill: gauge.tone

            Behavior on fill {
                ColorAnimation {
                    duration: Style.duration
                    easing.type: Easing.OutCubic
                }
            }
        }

        Text {
            // The font is monospaced, so the number never shifts its neighbours
            // as it climbs through the tens.
            text: Math.round(gauge.value * 100)

            color: gauge.tight ? Style.danger : Style.text
            font.family: Style.fontFamily
            font.pixelSize: Style.fontSizeDetail
            font.bold: true

            Behavior on color {
                ColorAnimation {
                    duration: Style.duration
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
