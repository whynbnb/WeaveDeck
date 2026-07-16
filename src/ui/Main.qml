import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import OpenCodeSwitcher
import "components"

ApplicationWindow {
    id: win
    width: 1280
    height: 800
    minimumWidth: 1040
    minimumHeight: 680
    visible: true
    title: "OpenCode Switcher"
    color: Theme.bg0

    property var selected: App.selectedProfile

    // Subtle mesh background
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#07090F" }
            GradientStop { position: 1.0; color: "#0A0E16" }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        SideBar {
            Layout.fillHeight: true
            Layout.preferredWidth: 300
            profiles: App.profiles
            selectedId: App.selectedId
            onSearchChanged: (text) => App.searchText = text
            onProfileSelected: (id) => App.selectedId = id
            onActivateRequested: (id) => App.activateProfile(id)
            onCreateRequested: createDialog.show()
            onCaptureRequested: {
                captureNameField.text = "default"
                captureDialog.show()
                captureNameField.forceActiveFocus()
            }
            onOpenLiveRequested: App.openLiveFolder()
        }

        DetailPanel {
            Layout.fillWidth: true
            Layout.fillHeight: true
            profile: win.selected
            shellHint: win.selected && win.selected.id ? App.shellHint(win.selected.id) : ""
            section: App.editorSection
            editMode: App.editMode
            general: App.general
            providers: App.providers
            mcpServers: App.mcpServers
            plugins: App.plugins
            rawConfig: App.rawConfig
            selectedProviderId: App.selectedProviderId
            selectedProvider: App.selectedProvider
            selectedMcpId: App.selectedMcpId
            selectedMcp: App.selectedMcp

            onActivateRequested: {
                if (win.selected && win.selected.id)
                    App.activateProfile(win.selected.id)
            }
            onDeleteRequested: {
                if (win.selected && win.selected.id)
                    deleteDialog.show()
            }
            onDuplicateRequested: {
                if (win.selected && win.selected.id)
                    App.duplicateProfile(win.selected.id, (win.selected.name || "") + " 副本")
            }
            onOpenFolderRequested: {
                if (win.selected && win.selected.id)
                    App.openProfileFolder(win.selected.id)
            }
            onColorRequested: (c) => {
                if (win.selected && win.selected.id)
                    App.updateColor(win.selected.id, c)
            }
            onSectionSelected: (s) => App.editorSection = s
            onEditModeSelected: (m) => App.editMode = m
            onProviderSelected: (id) => App.selectedProviderId = id
            onMcpSelected: (id) => App.selectedMcpId = id
            onSaveGeneral: (form) => App.saveGeneral(form)
            onSaveRaw: (json) => App.saveRawConfig(json)
            onSaveProviderGui: (id, form, models) => App.saveProviderGui(id, form, models)
            onSaveProviderJson: (id, json) => App.saveProviderJson(id, json)
            onAddProvider: () => App.addProvider("")
            onDeleteProvider: (id) => App.deleteProvider(id)
            onRenameProvider: (oldId, newId) => App.renameProvider(oldId, newId)
            onSaveMcpGui: (id, form) => App.saveMcpGui(id, form)
            onSaveMcpJson: (id, json) => App.saveMcpJson(id, json)
            onAddMcp: () => App.addMcp("", "local")
            onDeleteMcp: (id) => App.deleteMcp(id)
        }
    }

    Toast { id: toast }

    Connections {
        target: App
        function onToast(message, level) { toast.show(message, level) }
    }

    // —— Create profile ——
    ModalDialog {
        id: createDialog
        title: "新建配置"
        subtitle: "创建一个独立的 opencode profile，可随时一键切换。"
        iconText: "＋"
        iconColor: Theme.accent
        primaryText: "创建"
        primaryEnabled: nameField.text.trim().length > 0

        Column {
            width: parent.width
            spacing: 14

            Text {
                text: "名称"
                color: Theme.textDim
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            AppTextField {
                id: nameField
                width: parent.width
                placeholder: "例如 work · personal · claude-safe"
                onAccepted: {
                    if (createDialog.primaryEnabled)
                        createDialog.accepted()
                }
            }

            Text {
                text: "描述（可选）"
                color: Theme.textDim
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            AppTextField {
                id: descField
                width: parent.width
                placeholder: "简短说明这个 profile 的用途"
            }

            // Clone toggle card
            Rectangle {
                width: parent.width
                height: 52
                radius: Theme.radiusXs
                color: cloneToggle.checked ? Theme.accentSoft : Theme.bg2
                border.color: cloneToggle.checked ? Theme.accent + "66" : Theme.border
                border.width: 1

                Behavior on color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Rectangle {
                        id: cloneToggle
                        property bool checked: true
                        width: 40
                        height: 22
                        radius: 11
                        color: checked ? Theme.accent : Theme.bg3
                        border.color: checked ? Theme.accent : Theme.border
                        border.width: 1

                        Rectangle {
                            width: 16
                            height: 16
                            radius: 8
                            anchors.verticalCenter: parent.verticalCenter
                            x: cloneToggle.checked ? parent.width - width - 3 : 3
                            color: "white"
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                        TapHandler { onTapped: cloneToggle.checked = !cloneToggle.checked }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: "从当前 Live 克隆"
                            color: Theme.text
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "~/.config/opencode"
                            color: Theme.textMute
                            font.family: Theme.fontMono
                            font.pixelSize: 10
                        }
                    }
                }
                TapHandler {
                    onTapped: cloneToggle.checked = !cloneToggle.checked
                }
            }
        }

        onAccepted: {
            if (nameField.text.trim().length === 0)
                return
            App.createProfile(nameField.text.trim(), descField.text, "#6C8CFF", cloneToggle.checked)
            nameField.clear()
            descField.clear()
            cloneToggle.checked = true
        }
        onRejected: {
            nameField.clear()
            descField.clear()
        }
    }

    // —— Capture live ——
    ModalDialog {
        id: captureDialog
        title: "捕获 Live 配置"
        subtitle: "将 ~/.config/opencode 中的 opencode.json、tui.json、agents、commands、skills、plugins 快照为 profile。"
        iconText: "↓"
        iconColor: Theme.success
        primaryText: "捕获"
        primaryVariant: "success"
        primaryEnabled: captureNameField.text.trim().length > 0

        Column {
            width: parent.width
            spacing: 14

            Text {
                text: "Profile 名称"
                color: Theme.textDim
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            AppTextField {
                id: captureNameField
                width: parent.width
                placeholder: "例如 default"
                onAccepted: {
                    if (captureDialog.primaryEnabled)
                        captureDialog.accepted()
                }
            }
        }

        onAccepted: {
            if (captureNameField.text.trim().length)
                App.captureLive(captureNameField.text.trim())
            captureNameField.clear()
        }
        onRejected: captureNameField.clear()
    }

    // —— Delete confirm ——
    ModalDialog {
        id: deleteDialog
        title: "删除配置"
        subtitle: "确定删除「" + ((win.selected && win.selected.name) || "") + "」？文件会移入回收站目录，不会立刻永久删除。"
        iconText: "!"
        iconColor: Theme.danger
        primaryText: "删除"
        primaryVariant: "danger"
        secondaryText: "保留"

        Item { width: 1; height: 4 }

        onAccepted: {
            if (win.selected && win.selected.id)
                App.deleteProfile(win.selected.id)
        }
    }

    Component.onCompleted: {
        if (!App.profiles || App.profiles.length === 0) {
            captureNameField.text = "default"
            captureDialog.show()
            captureNameField.forceActiveFocus()
        }
    }
}
