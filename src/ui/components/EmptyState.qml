import QtQuick
import QtQuick.Controls
import OpenCodeSwitcher

Item {
    id: root
    signal createRequested()

    Column {
        anchors.centerIn: parent
        spacing: 16
        width: 360

        Rectangle {
            width: 72
            height: 72
            radius: 20
            anchors.horizontalCenter: parent.horizontalCenter
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#2A3350" }
                GradientStop { position: 1.0; color: "#1A2030" }
            }
            Text {
                anchors.centerIn: parent
                text: "⚙"
                font.pixelSize: 32
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "还没有配置 Profile"
            color: Theme.text
            font.pixelSize: 18
            font.bold: true
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "从当前 ~/.config/opencode 捕获，或创建空白配置。切换会原子替换全局配置，opencode 需重启后生效。"
            color: Theme.textDim
            font.pixelSize: 13
            lineHeight: 1.35
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Button {
                text: "捕获当前配置"
                onClicked: root.createRequested()
                background: Rectangle {
                    radius: 10
                    color: Theme.accent
                }
                contentItem: Text {
                    text: parent.text
                    color: "white"
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 14
                    rightPadding: 14
                    topPadding: 8
                    bottomPadding: 8
                }
            }
        }
    }
}
