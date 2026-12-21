import QtQuick

// The house transition. Every `Behavior` in the tree uses this or ColorEase,
// so a panel, a bead and a meter all settle on the same curve.
NumberAnimation {
    duration: Style.duration
    easing.type: Easing.OutCubic
}
