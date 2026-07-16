pragma Singleton
import QtQuick

QtObject {
    // Surfaces
    readonly property color bg0: "#07090F"
    readonly property color bg1: "#0E121A"
    readonly property color bg2: "#161C28"
    readonly property color bg3: "#1E2636"
    readonly property color bgElevated: "#1A2130"
    readonly property color glass: "#141A24E6"

    // Borders
    readonly property color border: "#2A3348"
    readonly property color borderSoft: "#1C2433"
    readonly property color borderFocus: "#6C8CFF88"

    // Text
    readonly property color text: "#F1F4FB"
    readonly property color textDim: "#9AA3B8"
    readonly property color textMute: "#5F6A82"

    // Accents
    readonly property color accent: "#6C8CFF"
    readonly property color accentHover: "#7E9BFF"
    readonly property color accentPress: "#5A78E6"
    readonly property color accentSoft: "#6C8CFF22"
    readonly property color accentGlow: "#6C8CFF44"
    readonly property color success: "#3DDC97"
    readonly property color successSoft: "#3DDC9722"
    readonly property color warning: "#F5B942"
    readonly property color danger: "#FF6B7A"
    readonly property color dangerSoft: "#FF6B7A22"
    readonly property color cardHover: "#1A2232"

    // Geometry
    readonly property int radius: 16
    readonly property int radiusSm: 12
    readonly property int radiusXs: 8
    readonly property int gap: 12

    // Fonts — system fallbacks (no SF dependency)
    readonly property string fontUi: "Helvetica Neue"
    readonly property string fontMono: "Menlo"
}
