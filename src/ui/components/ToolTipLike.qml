import QtQuick
import OpenCodeSwitcher

Rectangle {
    id: root
    property string text: ""
    width: Math.min(320, label.implicitWidth + 20)
    height: label.implicitHeight + 14
    radius: 8
    color: Theme.bg3
    border.color: Theme.border
    border.width: 1
    z: 200
    anchors.bottom: parent.top
    anchors.bottomMargin: 6
    anchors.left: parent.left

    Text {
        id: label
        anchors.centerIn: parent
        width: Math.min(300, implicitWidth)
        wrapMode: Text.WordWrap
        text: root.text
        color: Theme.text
        font.family: Theme.fontUi
        font.pixelSize: 11
        lineHeight: 1.3
    }
}
