import QtQuick
import QtQuick.Layouts
import OpenCodeSwitcher

Item {
    id: root
    property var provider: ({})
    property string editMode: "gui"
    property bool dirty: false
    property bool setCacheKey: false

    signal saveGui(string providerId, var form, string modelsText)
    signal saveJson(string providerId, string jsonText)
    signal deleteRequested(string providerId)
    signal renameRequested(string oldId, string newId)
    signal modeSelected(string mode)

    function loadFrom(p) {
        dirty = false
        if (!p || !p.id) {
            idField.text = ""
            npmField.text = ""
            baseField.text = ""
            keyField.text = ""
            nameField.text = ""
            apiField.text = ""
            timeoutField.text = ""
            modelsArea.text = ""
            jsonArea.text = "{\n}\n"
            setCacheKey = false
            return
        }
        idField.text = p.id || ""
        npmField.text = p.npm || ""
        baseField.text = p.baseURL || ""
        keyField.text = p.apiKey || ""
        nameField.text = p.name || ""
        apiField.text = p.api || ""
        timeoutField.text = (p.timeout === undefined || p.timeout === null || p.timeout === "")
                ? "" : ("" + p.timeout)
        modelsArea.text = (p.modelIds || []).join("\n")
        jsonArea.text = p.rawJson || "{\n}\n"
        setCacheKey = !!p.setCacheKey
        dirty = false
    }

    onProviderChanged: loadFrom(provider)
    Component.onCompleted: loadFrom(provider)

    readonly property bool hasProvider: !!(provider && provider.id)

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Column {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    text: hasProvider ? provider.id : "未选择 Provider"
                    color: Theme.text
                    font.family: Theme.fontUi
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                Text {
                    text: hasProvider
                          ? ("独立编辑块 · 模型引用 " + provider.id + "/model-id")
                          : "从左侧列表选择一个 Provider"
                    color: Theme.textMute
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                }
            }
            ModeToggle {
                visible: hasProvider
                mode: root.editMode
                onModeSelected: (m) => root.modeSelected(m)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: hasProvider
            implicitHeight: banner.implicitHeight + 20
            radius: Theme.radiusXs
            color: Theme.accentSoft
            border.color: Theme.accent + "44"
            border.width: 1
            Column {
                id: banner
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 3
                Text {
                    text: "Provider 含义"
                    color: Theme.accent
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "定义模型来源。npm=AI SDK 包；options.baseURL/apiKey=接口；models=可用模型。全局 model 字段写作 providerId/modelId。密钥支持 {env:VAR} / {file:path}。"
                    color: Theme.textDim
                    font.pixelSize: 11
                    lineHeight: 1.35
                }
            }
        }

        // GUI
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: hasProvider && root.editMode === "gui"
            contentHeight: guiCol.implicitHeight + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: guiCol
                width: parent.width
                spacing: 12

                Rectangle {
                    width: parent.width
                    implicitHeight: idCol.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: idCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text {
                            text: "标识"
                            color: Theme.textMute
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }
                        Text {
                            text: "Provider ID（opencode.json 中的键名）"
                            color: Theme.textDim
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                        RowLayout {
                            width: parent.width
                            spacing: 8
                            AppTextField {
                                id: idField
                                Layout.fillWidth: true
                                placeholder: "provider-id"
                                onTextChanged: root.dirty = true
                            }
                            AppButton {
                                text: "重命名键"
                                variant: "secondary"
                                onClicked: {
                                    if (idField.text.trim().length && idField.text.trim() !== provider.id)
                                        root.renameRequested(provider.id, idField.text.trim())
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: connCol.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: connCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text {
                            text: "连接"
                            color: Theme.textMute
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }

                        Text { text: "npm 包"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField {
                            id: npmField
                            width: parent.width
                            placeholder: "@ai-sdk/openai-compatible"
                            onTextChanged: root.dirty = true
                        }
                        Text { text: "Base URL"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField {
                            id: baseField
                            width: parent.width
                            placeholder: "https://api.example.com/v1"
                            onTextChanged: root.dirty = true
                        }
                        Text { text: "API Key"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField {
                            id: keyField
                            width: parent.width
                            placeholder: "{env:API_KEY}"
                            onTextChanged: root.dirty = true
                        }
                        Text { text: "显示名（可选）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField {
                            id: nameField
                            width: parent.width
                            onTextChanged: root.dirty = true
                        }
                        Text { text: "API 类型（可选）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField {
                            id: apiField
                            width: parent.width
                            onTextChanged: root.dirty = true
                        }
                        Text { text: "超时 ms"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField {
                            id: timeoutField
                            width: parent.width
                            placeholder: "300000 或 false"
                            onTextChanged: root.dirty = true
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 10
                            Rectangle {
                                width: 40
                                height: 22
                                radius: 11
                                color: root.setCacheKey ? Theme.accent : Theme.bg3
                                border.color: root.setCacheKey ? Theme.accent : Theme.border
                                border.width: 1
                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: "white"
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: root.setCacheKey ? parent.width - width - 3 : 3
                                    Behavior on x { NumberAnimation { duration: 120 } }
                                }
                                TapHandler {
                                    onTapped: {
                                        root.setCacheKey = !root.setCacheKey
                                        root.dirty = true
                                    }
                                }
                            }
                            Column {
                                Layout.fillWidth: true
                                Text {
                                    text: "Prompt Cache Key"
                                    color: Theme.text
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: "options.setCacheKey"
                                    color: Theme.textMute
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    implicitHeight: modelCol.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: modelCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text {
                            text: "模型"
                            color: Theme.textMute
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "每行一个 model id。已有模型的 modalities 等扩展字段会保留；新增 id 创建占位。"
                            color: Theme.textMute
                            font.pixelSize: 11
                        }
                        Rectangle {
                            width: parent.width
                            height: 130
                            radius: Theme.radiusXs
                            color: Theme.bg2
                            border.color: Theme.border
                            border.width: 1
                            Flickable {
                                anchors.fill: parent
                                anchors.margins: 10
                                contentHeight: modelsArea.contentHeight
                                clip: true
                                TextEdit {
                                    id: modelsArea
                                    width: parent.width
                                    color: Theme.text
                                    font.family: Theme.fontMono
                                    font.pixelSize: 12
                                    selectByMouse: true
                                    wrapMode: TextEdit.NoWrap
                                    onTextChanged: root.dirty = true
                                }
                            }
                        }
                    }
                }
            }
        }

        // JSON for this provider only
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: hasProvider && root.editMode === "json"
            radius: Theme.radius
            color: "#0A0D14"
            border.color: Theme.borderSoft
            border.width: 1
            clip: true

            Text {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 10
                text: "provider[\"" + (provider.id || "") + "\"]"
                color: Theme.textMute
                font.family: Theme.fontMono
                font.pixelSize: 11
            }

            Flickable {
                anchors.fill: parent
                anchors.topMargin: 32
                anchors.margins: 12
                contentWidth: Math.max(width, jsonArea.contentWidth)
                contentHeight: Math.max(height, jsonArea.contentHeight)
                clip: true
                TextEdit {
                    id: jsonArea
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

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !hasProvider
            Text {
                anchors.centerIn: parent
                text: "选择或新建 Provider 后在此隔离编辑"
                color: Theme.textDim
                font.pixelSize: 13
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: hasProvider
            AppButton {
                text: "删除"
                variant: "danger"
                onClicked: root.deleteRequested(provider.id)
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: root.dirty
                text: "有未保存更改"
                color: Theme.warning
                font.pixelSize: 11
            }
            AppButton {
                text: root.editMode === "json" ? "保存 JSON" : "保存 Provider"
                variant: "primary"
                onClicked: {
                    if (root.editMode === "json") {
                        root.saveJson(provider.id, jsonArea.text)
                    } else {
                        root.saveGui(provider.id, {
                                         npm: npmField.text,
                                         name: nameField.text,
                                         api: apiField.text,
                                         baseURL: baseField.text,
                                         apiKey: keyField.text,
                                         setCacheKey: root.setCacheKey,
                                         timeout: timeoutField.text
                                     }, modelsArea.text)
                    }
                }
            }
        }
    }
}
