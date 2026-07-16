import QtQuick
import OpenCodeSwitcher

Column {
    id: root
    property string label: ""
    property string help: ""
    property alias content: slot.data
    width: parent ? parent.width : 200
    spacing: 6

    Row {
        spacing: 6
        Text {
            text: root.label
            color: Theme.textDim
            font.family: Theme.fontUi
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        Text {
            visible: root.help.length > 0
            text: "ⓘ"
            color: Theme.textMute
            font.pixelSize: 11
            anchors.verticalCenter: parent.verticalCenter
            HoverHandler { id: tipHover }
            ToolTipLike {
                visible: tipHover.hovered
                text: root.help
            }
        }
    }
    Item {
        id: slot
        width: parent.width
        height: childrenRect.height
    }
}
