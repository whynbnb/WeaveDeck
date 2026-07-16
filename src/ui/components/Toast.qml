import QtQuick
import OpenCodeSwitcher

Item {
    id: root
    property string message: ""
    property string level: "ok"
    property bool showing: false

    width: Math.min(parent.width - 48, Math.max(220, toastBox.implicitWidth + 8))
    height: toastBox.implicitHeight + 4
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: showing ? 32 : -100
    opacity: showing ? 1 : 0
    z: 1000

    Behavior on anchors.bottomMargin { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 180 } }

    Timer {
        id: hideTimer
        interval: 3000
        onTriggered: root.showing = false
    }

    function show(msg, lvl) {
        message = msg
        level = lvl || "ok"
        showing = true
        hideTimer.restart()
    }

    Rectangle {
        id: toastBox
        anchors.fill: parent
        radius: 14
        color: level === "error" ? "#241218" : "#0F1F1A"
        border.color: level === "error" ? Theme.danger : Theme.success
        border.width: 1
        implicitWidth: row.implicitWidth + 28
        implicitHeight: row.implicitHeight + 22

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 10
            Rectangle {
                width: 22
                height: 22
                radius: 11
                color: level === "error" ? Theme.dangerSoft : Theme.successSoft
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    anchors.centerIn: parent
                    text: level === "error" ? "!" : "✓"
                    color: level === "error" ? Theme.danger : Theme.success
                    font.pixelSize: 12
                    font.bold: true
                }
            }
            Text {
                text: root.message
                color: Theme.text
                font.family: Theme.fontUi
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                width: Math.min(400, implicitWidth)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
