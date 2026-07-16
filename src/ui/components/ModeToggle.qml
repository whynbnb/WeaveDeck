import QtQuick
import OpenCodeSwitcher

Rectangle {
    id: root
    property string mode: "gui" // gui | json
    signal modeSelected(string mode)

    width: row.implicitWidth + 6
    height: 34
    radius: 10
    color: Theme.bg2
    border.color: Theme.border
    border.width: 1

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: [
                { id: "gui", label: "GUI" },
                { id: "json", label: "JSON" }
            ]
            delegate: Rectangle {
                required property var modelData
                width: lab.implicitWidth + 18
                height: 26
                radius: 8
                color: root.mode === modelData.id ? Theme.accentSoft : "transparent"
                border.color: root.mode === modelData.id ? Theme.accent + "66" : "transparent"
                border.width: 1
                Text {
                    id: lab
                    anchors.centerIn: parent
                    text: modelData.label
                    color: root.mode === modelData.id ? Theme.accent : Theme.textDim
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                TapHandler {
                    onTapped: {
                        root.mode = modelData.id
                        root.modeSelected(modelData.id)
                    }
                }
            }
        }
    }
}
