import QtQuick
import OpenCodeSwitcher

Item {
    id: root
    property var profile: ({})
    property bool selected: false
    signal clicked()
    signal activateRequested()

    width: parent ? parent.width : 280
    height: 84

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        radius: Theme.radiusSm
        color: selected ? Theme.accentSoft : (hover.hovered ? Theme.cardHover : "transparent")
        border.width: selected ? 1 : 0
        border.color: selected ? (profile.color || Theme.accent) + "AA" : "transparent"

        Behavior on color { ColorAnimation { duration: 140 } }

        // left accent bar
        Rectangle {
            width: 3
            height: parent.height - 24
            radius: 2
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            color: profile.color || Theme.accent
            opacity: selected || profile.isActive ? 1 : 0.35
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 28
            anchors.rightMargin: 14
            spacing: 5

            Row {
                spacing: 8
                width: parent.width
                Text {
                    text: profile.name || ""
                    color: Theme.text
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    width: parent.width - (profile.isActive ? 58 : 0)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    visible: !!profile.isActive
                    radius: 7
                    color: Theme.successSoft
                    border.color: Theme.success + "66"
                    border.width: 1
                    width: badge.implicitWidth + 12
                    height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        id: badge
                        anchors.centerIn: parent
                        text: "ACTIVE"
                        color: Theme.success
                        font.family: Theme.fontUi
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                    }
                }
            }

            Text {
                width: parent.width
                text: {
                    const bits = []
                    if (profile.model) bits.push(profile.model)
                    else if (profile.providerCount) bits.push(profile.providerCount + " providers")
                    if (profile.description) bits.push(profile.description)
                    return bits.join("  ·  ") || "空配置"
                }
                color: Theme.textDim
                font.family: Theme.fontUi
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        HoverHandler { id: hover }
        TapHandler {
            onTapped: root.clicked()
            onDoubleTapped: root.activateRequested()
        }
    }
}
