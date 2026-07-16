import QtQuick
import QtQuick.Controls
import OpenCodeSwitcher

Item {
    id: root
    property string text: ""
    property string variant: "primary" // primary | secondary | ghost | danger | success
    property bool busy: false
    // use Item.enabled
    signal clicked()

    implicitWidth: Math.max(96, label.implicitWidth + 28)
    implicitHeight: 40
    opacity: enabled ? 1 : 0.45

    readonly property color bg: {
        if (variant === "primary") return hover.hovered ? Theme.accentHover : Theme.accent
        if (variant === "success") return hover.hovered ? "#4AE8A6" : Theme.success
        if (variant === "danger") return hover.hovered ? "#FF7F8C" : Theme.danger
        if (variant === "secondary") return hover.hovered ? Theme.bg3 : Theme.bg2
        return hover.hovered ? Theme.bg2 : "transparent"
    }
    readonly property color fg: {
        if (variant === "primary" || variant === "success" || variant === "danger") return "#FFFFFF"
        if (variant === "ghost") return Theme.textDim
        return Theme.text
    }
    readonly property color bd: {
        if (variant === "secondary" || variant === "ghost") return Theme.border
        return "transparent"
    }

    Rectangle {
        id: body
        anchors.fill: parent
        radius: Theme.radiusXs
        color: mouse.pressed && root.enabled ? Qt.darker(root.bg, 1.12) : root.bg
        border.color: root.bd
        border.width: (variant === "secondary" || variant === "ghost") ? 1 : 0

        // soft glow for primary
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            radius: parent.radius + 1
            color: "transparent"
            border.width: variant === "primary" && hover.hovered ? 1 : 0
            border.color: Theme.accentGlow
            z: -1
        }

        Behavior on color { ColorAnimation { duration: 120 } }

        Text {
            id: label
            anchors.centerIn: parent
            text: root.busy ? "…" : root.text
            color: root.fg
            font.family: Theme.fontUi
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    HoverHandler { id: hover }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabled && !root.busy
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
