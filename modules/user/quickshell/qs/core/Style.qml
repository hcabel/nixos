pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // The same colour at a different alpha, which is how nearly every surface,
    // border and dimmed glyph in the tree is derived from a token below.
    function fade(tint, alpha) {
        return Qt.rgba(tint.r, tint.g, tint.b, alpha);
    }

    readonly property color surface: "#18162C"

    readonly property real surfaceOpacity: 0.25
    readonly property color surfaceTranslucent: root.fade(root.surface, root.surfaceOpacity)
    readonly property color surfaceCard: root.fade(root.surface, 0.58)

    readonly property color text: "#faf3e6"
    readonly property color textMuted: root.fade(root.text, 0.6)
    readonly property color accent: "#7aa2f7"
    readonly property color danger: "#f7768e"
    readonly property color neutral: "#8b8a99"
    readonly property string fontFamily: "SpaceMono Nerd Font"

    // Background image for the bar and the greeter. Kept in sync by hand with
    // modules/user/quickshell/wallpaper.nix, the Nix-side source of truth —
    // QML can't import a Nix value directly.
    //
    // Relative to somewhere inside this tree and never above it: Quickshell
    // interns the config tree rooted at the directory it was launched from, and
    // a source that climbs out of that root resolves to nothing. The Image then
    // fails with no symptom beyond a flat surface where the wallpaper was.
    readonly property string wallpaperSource: "../anime-cafe.jpg"

    readonly property int duration: 250
    readonly property real corner: 18
    readonly property real cornerSmall: 13
    readonly property real cornerChip: 5

    readonly property real padding: 18
    readonly property real gap: 8

    readonly property int fontSizeTitle: 18
    readonly property int fontSizeDetail: 11
    readonly property int fontSizeLabel: 10

    readonly property real chipHeight: 20

    // Slots per environment and how many environments exist — the grid is
    // workspaceCount wide by envCount tall. core/TaskEnv.qml owns how a
    // workspace id encodes a position in it.
    readonly property int workspaceCount: 9
    readonly property int envCount: 10

    // The terminal is what both creating an environment and arriving in an empty
    // one open on, because neither opening a task nor walking through one should
    // start an agent you did not ask for. The agent slot is reached by its own
    // key, and is named here only so arriving in an environment that already has
    // one running returns to it.
    readonly property int agentSlot: 4
    readonly property int terminalSlot: 6

    // Slot roles, and the command each launches when its slot is focused while
    // empty. The command lives in this table rather than inline in the dispatch
    // so the editor can become a GUI application later without touching the
    // navigation path. {cwd} is replaced with the environment's directory,
    // already shell-quoted by core/TaskEnv.qml.
    readonly property var slotRoles: ({
        4: {
            label: "agent",
            command: "kitty --directory {cwd} claude"
        },
        5: {
            label: "nvim",
            command: "kitty --directory {cwd} nvim"
        },
        6: {
            label: "term",
            command: "kitty --directory {cwd}"
        }
    })

    readonly property var insets: ({
        top: 42,
        bottom: 10,
        left: 10,
        right: 10
    })

    // --- Saturn stage identity -------------------------------------------
    // Shared by the greeter (qs.greeter) and, baked into pixels at build time,
    // by the Plymouth theme in modules/sys/plymouth. The two stages have to
    // agree on these numbers, or the lockup jumps as the splash hands over.

    // Far stop of the accent gradient. Named for its role rather than its hue,
    // to match accent/danger/neutral above. Build gradients where they are
    // used: a Gradient is a QObject, and sharing one across windows reparents
    // it out from under the first.
    readonly property color accentAlt: "#f28fad"

    // The scrim that darkens the wallpaper under the content column: three
    // stops along a 100 degree vector, near edge to far.
    readonly property color scrim: "#05070a"
    readonly property real scrimNear: 0.90
    readonly property real scrimMid: 0.60
    readonly property real scrimFar: 0.05

    // Stage surfaces are authored at this size and scale uniformly from it, so
    // every coordinate below is in design pixels.
    readonly property real designWidth: 1920
    readonly property real designHeight: 1080

    readonly property var lockup: ({
        x: 130,
        y: 286,
        contentY: 380,
        markSize: 44,
        gap: 14
    })

    readonly property int fontSizeClock: 96
    readonly property int fontSizeHero: 34
}
