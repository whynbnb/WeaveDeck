import QtQuick
import QtQuick.Layouts
import OpenCodeSwitcher

Rectangle {
    id: root
    property var profiles: []
    property string selectedId: ""
    property string searchText: ""

    signal searchChanged(string text)
    signal profileSelected(string id)
    signal activateRequested(string id)
    signal createRequested()
    signal captureRequested()
    signal openLiveRequested()

    color: Theme.bg1
    width: 300

    // right edge soft separator glow
    Rectangle {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: Theme.borderSoft
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        // Brand
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Rectangle {
                width: 40
                height: 40
                radius: 12
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#8BA4FF" }
                    GradientStop { position: 1.0; color: "#4B64E8" }
                }
                Text {
                    anchors.centerIn: parent
                    text: "OC"
                    color: "white"
                    font.family: Theme.fontUi
                    font.weight: Font.Bold
                    font.pixelSize: 13
                }
            }
            Column {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: "OpenCode"
                    color: Theme.text
                    font.family: Theme.fontUi
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "Config Switcher"
                    color: Theme.textMute
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                }
            }
        }

        // Search
        AppTextField {
            id: searchField
            Layout.fillWidth: true
            placeholder: "搜索 profile / model…"
            onTextChanged: root.searchChanged(searchField.text)
        }

        // Actions
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            AppButton {
                Layout.fillWidth: true
                text: "＋  新建"
                variant: "primary"
                onClicked: root.createRequested()
            }
            AppButton {
                Layout.fillWidth: true
                text: "捕获 Live"
                variant: "secondary"
                onClicked: root.captureRequested()
            }
        }

        // Section label
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Text {
                text: "PROFILES"
                color: Theme.textMute
                font.family: Theme.fontUi
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.4
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                radius: 8
                color: Theme.bg3
                width: countLabel.implicitWidth + 12
                height: 20
                Text {
                    id: countLabel
                    anchors.centerIn: parent
                    text: "" + profiles.length
                    color: Theme.textDim
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }
        }

        // List
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: profiles
            boundsBehavior: Flickable.StopAtBounds

            delegate: ProfileCard {
                required property var modelData
                profile: modelData
                selected: modelData.id === root.selectedId
                onClicked: root.profileSelected(modelData.id)
                onActivateRequested: root.activateRequested(modelData.id)
            }
        }

        AppButton {
            Layout.fillWidth: true
            text: "打开 live 目录"
            variant: "ghost"
            onClicked: root.openLiveRequested()
        }
    }
}
