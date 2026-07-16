import QtQuick
import QtQuick.Layouts
import OpenCodeSwitcher

Item {
    id: root
    property var general: ({})
    property var fields: []
    property string editMode: "gui"
    property string rawJson: ""
    property bool dirty: false

    signal saveGui(var form)
    signal saveJson(string jsonText)
    signal modeSelected(string mode)

    // field values
    property var values: ({})

    function loadFrom(g, raw) {
        values = Object.assign({}, g || {})
        modelField.text = values.model || ""
        smallModelField.text = values.small_model || ""
        agentField.text = values.default_agent || ""
        usernameField.text = values.username || ""
        shellField.text = values.shell || ""
        shareField.text = values.share || ""
        logField.text = values.logLevel || ""
        autoField.text = values.autoupdate || ""
        snapshotOn = values.snapshot !== false
        instructionsArea.text = values.instructions || ""
        enabledField.text = values.enabled_providers || ""
        disabledField.text = values.disabled_providers || ""
        rawArea.text = raw || ""
        dirty = false
    }

    property bool snapshotOn: true

    onGeneralChanged: loadFrom(general, rawJson)
    onRawJsonChanged: if (editMode === "json") rawArea.text = rawJson
    Component.onCompleted: loadFrom(general, rawJson)

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Column {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    text: "常规设置"
                    color: Theme.text
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "model / agent / share / providers 白名单等全局字段"
                    color: Theme.textMute
                    font.pixelSize: 11
                }
            }
            ModeToggle {
                mode: root.editMode
                onModeSelected: (m) => root.modeSelected(m)
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.editMode === "gui"
            contentHeight: formCol.implicitHeight + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: formCol
                width: parent.width
                spacing: 12

                Rectangle {
                    width: parent.width
                    implicitHeight: mcol.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: mcol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text {
                            text: "模型与 Agent"
                            color: Theme.textMute
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "model 格式必须是 provider/model-id，对应 provider 配置块中的键与 models。"
                            color: Theme.textMute
                            font.pixelSize: 11
                        }
                        Text { text: "主模型 model"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: modelField; width: parent.width; placeholder: "ely/grok-4.5"; onTextChanged: root.dirty = true }
                        Text { text: "小模型 small_model"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: smallModelField; width: parent.width; placeholder: "provider/small-model"; onTextChanged: root.dirty = true }
                        Text { text: "默认 Agent"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: agentField; width: parent.width; placeholder: "build"; onTextChanged: root.dirty = true }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: pcol.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: pcol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text {
                            text: "偏好"
                            color: Theme.textMute
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }
                        Text { text: "用户名 username"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: usernameField; width: parent.width; onTextChanged: root.dirty = true }
                        Text { text: "Shell"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: shellField; width: parent.width; placeholder: "/bin/zsh"; onTextChanged: root.dirty = true }
                        Text { text: "分享 share (manual/auto/disabled)"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: shareField; width: parent.width; placeholder: "manual"; onTextChanged: root.dirty = true }
                        Text { text: "日志级别 logLevel"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: logField; width: parent.width; placeholder: "INFO"; onTextChanged: root.dirty = true }
                        Text { text: "自动更新 autoupdate (true/false/notify)"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: autoField; width: parent.width; placeholder: "true"; onTextChanged: root.dirty = true }

                        RowLayout {
                            width: parent.width
                            spacing: 10
                            Rectangle {
                                width: 40
                                height: 22
                                radius: 11
                                color: root.snapshotOn ? Theme.accent : Theme.bg3
                                border.color: root.snapshotOn ? Theme.accent : Theme.border
                                border.width: 1
                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: "white"
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: root.snapshotOn ? parent.width - width - 3 : 3
                                    Behavior on x { NumberAnimation { duration: 120 } }
                                }
                                TapHandler {
                                    onTapped: {
                                        root.snapshotOn = !root.snapshotOn
                                        root.dirty = true
                                    }
                                }
                            }
                            Column {
                                Layout.fillWidth: true
                                Text { text: "文件系统快照 snapshot"; color: Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Text { text: "关闭后无法在 UI 中撤销 agent 改文件"; color: Theme.textMute; font.pixelSize: 11 }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: fcol.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: fcol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text {
                            text: "过滤与指令"
                            color: Theme.textMute
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }
                        Text { text: "仅启用 Providers（逗号分隔）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: enabledField; width: parent.width; placeholder: "anthropic, openai"; onTextChanged: root.dirty = true }
                        Text { text: "禁用 Providers（逗号分隔，优先于白名单）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: disabledField; width: parent.width; onTextChanged: root.dirty = true }
                        Text { text: "额外指令文件（每行一个）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Rectangle {
                            width: parent.width
                            height: 90
                            radius: Theme.radiusXs
                            color: Theme.bg2
                            border.color: Theme.border
                            border.width: 1
                            Flickable {
                                anchors.fill: parent
                                anchors.margins: 10
                                contentHeight: instructionsArea.contentHeight
                                clip: true
                                TextEdit {
                                    id: instructionsArea
                                    width: parent.width
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                    selectByMouse: true
                                    onTextChanged: root.dirty = true
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.editMode === "json"
            radius: Theme.radius
            color: "#0A0D14"
            border.color: Theme.borderSoft
            border.width: 1
            clip: true
            Text {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 10
                text: "opencode.json（完整）"
                color: Theme.textMute
                font.family: Theme.fontMono
                font.pixelSize: 11
            }
            Flickable {
                anchors.fill: parent
                anchors.topMargin: 32
                anchors.margins: 12
                contentWidth: Math.max(width, rawArea.contentWidth)
                contentHeight: Math.max(height, rawArea.contentHeight)
                clip: true
                TextEdit {
                    id: rawArea
                    width: Math.max(parent.width, contentWidth)
                    height: Math.max(parent.height, contentHeight)
                    color: "#D0D7E6"
                    font.family: Theme.fontMono
                    font.pixelSize: 12
                    selectByMouse: true
                    wrapMode: TextEdit.NoWrap
                    selectionColor: Theme.accent
                    onTextChanged: root.dirty = true
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            Text {
                visible: root.dirty
                text: "有未保存更改"
                color: Theme.warning
                font.pixelSize: 11
            }
            AppButton {
                text: root.editMode === "json" ? "保存完整 JSON" : "保存常规设置"
                variant: "primary"
                onClicked: {
                    if (root.editMode === "json") {
                        root.saveJson(rawArea.text)
                    } else {
                        root.saveGui({
                                         model: modelField.text,
                                         small_model: smallModelField.text,
                                         default_agent: agentField.text,
                                         username: usernameField.text,
                                         shell: shellField.text,
                                         share: shareField.text,
                                         logLevel: logField.text,
                                         autoupdate: autoField.text,
                                         snapshot: root.snapshotOn,
                                         instructions: instructionsArea.text,
                                         enabled_providers: enabledField.text,
                                         disabled_providers: disabledField.text
                                     })
                    }
                }
            }
        }
    }
}
