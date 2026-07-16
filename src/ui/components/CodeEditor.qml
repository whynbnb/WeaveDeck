import QtQuick
import OpenCodeSwitcher

Rectangle {
    id: root
    property alias text: area.text
    property string title: "JSON"
    property bool readOnly: false
    signal saveRequested()

    radius: Theme.radius
    color: "#0A0D14"
    border.color: Theme.borderSoft
    border.width: 1
    clip: true

    Row {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 12
        spacing: 6
        Repeater {
            model: ["#FF5F57", "#FEBC2E", "#28C840"]
            Rectangle {
                required property color modelData
                width: 9
                height: 9
                radius: 4.5
                color: modelData
                opacity: 0.85
            }
        }
    }

    Text {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: 10
        text: root.title
        color: Theme.textMute
        font.family: Theme.fontMono
        font.pixelSize: 11
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.topMargin: 32
        anchors.margins: 12
        contentWidth: Math.max(width, area.contentWidth)
        contentHeight: Math.max(height, area.contentHeight)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        TextEdit {
            id: area
            width: Math.max(flick.width, contentWidth)
            height: Math.max(flick.height, contentHeight)
            readOnly: root.readOnly
            wrapMode: TextEdit.NoWrap
            selectByMouse: true
            color: "#D0D7E6"
            font.family: Theme.fontMono
            font.pixelSize: 12
            selectionColor: Theme.accent
            selectedTextColor: "white"
            persistentSelection: true
            tabStopDistance: 16
        }
    }
}
