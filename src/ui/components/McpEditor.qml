import QtQuick
import QtQuick.Layouts
import OpenCodeSwitcher

Item {
    id: root
    property var server: ({})
    property string editMode: "gui"
    property bool dirty: false
    property bool enabledOn: true

    signal saveGui(string serverId, var form)
    signal saveJson(string serverId, string jsonText)
    signal deleteRequested(string serverId)
    signal modeSelected(string mode)

    function loadFrom(s) {
        dirty = false
        if (!s || !s.id) {
            typeField.text = "local"
            urlField.text = ""
            cmdField.text = ""
            cwdField.text = ""
            timeoutField.text = ""
            jsonArea.text = "{\n}\n"
            enabledOn = true
            return
        }
        typeField.text = s.type || "local"
        urlField.text = s.url || ""
        cmdField.text = s.command || ""
        cwdField.text = s.cwd || ""
        timeoutField.text = (s.timeout === undefined || s.timeout === null || s.timeout === "")
                ? "" : ("" + s.timeout)
        jsonArea.text = s.rawJson || "{\n}\n"
        enabledOn = s.enabled !== false
        dirty = false
    }

    onServerChanged: loadFrom(server)
    Component.onCompleted: loadFrom(server)

    readonly property bool hasServer: !!(server && server.id)

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            Column {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    text: hasServer ? server.id : "未选择 MCP"
                    color: Theme.text
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                Text {
                    text: "Model Context Protocol 服务器 · type=local|remote"
                    color: Theme.textMute
                    font.pixelSize: 11
                }
            }
            ModeToggle {
                visible: hasServer
                mode: root.editMode
                onModeSelected: (m) => root.modeSelected(m)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: hasServer
            implicitHeight: b.implicitHeight + 20
            radius: Theme.radiusXs
            color: "#22D3EE18"
            border.color: "#22D3EE44"
            border.width: 1
            Column {
                id: b
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 3
                Text {
                    text: "MCP 含义"
                    color: "#22D3EE"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "local：command 为字符串数组启动进程；remote：url 指向远程 MCP。enabled:false 可禁用继承的服务器。"
                    color: Theme.textDim
                    font.pixelSize: 11
                    lineHeight: 1.35
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: hasServer && root.editMode === "gui"
            contentHeight: col.implicitHeight + 8
            clip: true
            Column {
                id: col
                width: parent.width
                spacing: 12
                Rectangle {
                    width: parent.width
                    implicitHeight: inner.implicitHeight + 24
                    radius: Theme.radiusSm
                    color: Theme.bg1
                    border.color: Theme.borderSoft
                    border.width: 1
                    Column {
                        id: inner
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 14
                        spacing: 10
                        Text { text: "连接"; color: Theme.textMute; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1 }

                        RowLayout {
                            width: parent.width
                            spacing: 10
                            Rectangle {
                                width: 40
                                height: 22
                                radius: 11
                                color: root.enabledOn ? Theme.success : Theme.bg3
                                border.color: root.enabledOn ? Theme.success : Theme.border
                                border.width: 1
                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: "white"
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: root.enabledOn ? parent.width - width - 3 : 3
                                    Behavior on x { NumberAnimation { duration: 120 } }
                                }
                                TapHandler {
                                    onTapped: {
                                        root.enabledOn = !root.enabledOn
                                        root.dirty = true
                                    }
                                }
                            }
                            Text {
                                text: "启用 enabled"
                                color: Theme.text
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                        }

                        Text { text: "类型 type"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: typeField; width: parent.width; placeholder: "local 或 remote"; onTextChanged: root.dirty = true }
                        Text { text: "Command（local，空格分隔）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: cmdField; width: parent.width; placeholder: "npx -y @playwright/mcp"; onTextChanged: root.dirty = true }
                        Text { text: "URL（remote）"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: urlField; width: parent.width; placeholder: "https://…"; onTextChanged: root.dirty = true }
                        Text { text: "工作目录 cwd"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: cwdField; width: parent.width; onTextChanged: root.dirty = true }
                        Text { text: "超时 ms"; color: Theme.textDim; font.pixelSize: 12; font.weight: Font.DemiBold }
                        AppTextField { id: timeoutField; width: parent.width; placeholder: "5000"; onTextChanged: root.dirty = true }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: hasServer && root.editMode === "json"
            radius: Theme.radius
            color: "#0A0D14"
            border.color: Theme.borderSoft
            border.width: 1
            clip: true
            Text {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 10
                text: "mcp[\"" + (server.id || "") + "\"]"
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
                    onTextChanged: root.dirty = true
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !hasServer
            Text {
                anchors.centerIn: parent
                text: "选择或新建 MCP 服务器"
                color: Theme.textDim
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: hasServer
            AppButton {
                text: "删除"
                variant: "danger"
                onClicked: root.deleteRequested(server.id)
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: root.dirty
                text: "有未保存更改"
                color: Theme.warning
                font.pixelSize: 11
            }
            AppButton {
                text: root.editMode === "json" ? "保存 JSON" : "保存 MCP"
                variant: "primary"
                onClicked: {
                    if (root.editMode === "json")
                        root.saveJson(server.id, jsonArea.text)
                    else
                        root.saveGui(server.id, {
                                         type: typeField.text,
                                         enabled: root.enabledOn,
                                         command: cmdField.text,
                                         url: urlField.text,
                                         cwd: cwdField.text,
                                         timeout: timeoutField.text
                                     })
                }
            }
        }
    }
}
