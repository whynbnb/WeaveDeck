import QtQuick
import OpenCodeSwitcher

Rectangle {
    id: root
    property alias text: input.text
    property string placeholder: ""
    property bool focused: input.activeFocus
    signal accepted()

    implicitHeight: 44
    radius: Theme.radiusXs
    color: Theme.bg2
    border.width: 1
    border.color: focused ? Theme.accent : (hover.hovered ? Theme.border : Theme.borderSoft)

    Behavior on border.color { ColorAnimation { duration: 140 } }

    Text {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        verticalAlignment: Text.AlignVCenter
        text: root.placeholder
        color: Theme.textMute
        font.family: Theme.fontUi
        font.pixelSize: 13
        visible: input.text.length === 0 && !input.activeFocus
        elide: Text.ElideRight
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        verticalAlignment: Text.AlignVCenter
        color: Theme.text
        font.family: Theme.fontUi
        font.pixelSize: 13
        selectionColor: Theme.accent
        selectedTextColor: "white"
        clip: true
        onAccepted: root.accepted()
    }

    HoverHandler { id: hover }

    function forceActiveFocus() { input.forceActiveFocus() }
    function clear() { input.text = "" }
}
