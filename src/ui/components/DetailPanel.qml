import QtQuick
import QtQuick.Layouts
import OpenCodeSwitcher

Rectangle {
    id: root
    property var profile: ({})
    property string shellHint: ""

    // bound from App
    property string section: "overview"
    property string editMode: "gui"
    property var general: ({})
    property var providers: []
    property var mcpServers: []
    property var plugins: []
    property string rawConfig: ""
    property string selectedProviderId: ""
    property var selectedProvider: ({})
    property string selectedMcpId: ""
    property var selectedMcp: ({})

    signal activateRequested()
    signal deleteRequested()
    signal duplicateRequested()
    signal openFolderRequested()
    signal colorRequested(string color)
    signal sectionSelected(string section)
    signal editModeSelected(string mode)
    signal providerSelected(string id)
    signal mcpSelected(string id)
    signal saveGeneral(var form)
    signal saveRaw(string json)
    signal saveProviderGui(string id, var form, string models)
    signal saveProviderJson(string id, string json)
    signal addProvider()
    signal deleteProvider(string id)
    signal renameProvider(string oldId, string newId)
    signal saveMcpGui(string id, var form)
    signal saveMcpJson(string id, string json)
    signal addMcp()
    signal deleteMcp(string id)

    color: Theme.bg0
    readonly property bool hasProfile: !!(profile && profile.id)

    readonly property var colors: [
        "#6C8CFF", "#3DDC97", "#F5B942", "#FF6B7A",
        "#A78BFA", "#22D3EE", "#FB7185", "#84CC16"
    ]

    readonly property var navItems: [
        { id: "overview", label: "概览", icon: "◉" },
        { id: "general", label: "常规", icon: "⚙" },
        { id: "providers", label: "Providers", icon: "◈" },
        { id: "mcp", label: "MCP", icon: "⬡" },
        { id: "raw", label: "完整 JSON", icon: "{}" },
        { id: "shell", label: "Shell", icon: ">_" }
    ]

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 0

        // Top bar
        Rectangle {
            Layout.fillWidth: true
            height: 72
            color: Theme.bg1
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Theme.borderSoft
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 14

                Rectangle {
                    width: 40
                    height: 40
                    radius: 12
                    color: hasProfile ? ((profile.color || Theme.accent) + "22") : Theme.bg2
                    border.color: hasProfile ? ((profile.color || Theme.accent) + "66") : Theme.border
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: hasProfile ? (profile.name || "?").charAt(0).toUpperCase() : "?"
                        color: profile.color || Theme.accent
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: hasProfile ? profile.name : "未选择配置"
                        color: Theme.text
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: hasProfile ? (profile.description || profile.path || "") : "从左侧选择 profile"
                        color: Theme.textMute
                        font.pixelSize: 11
                        elide: Text.ElideMiddle
                        width: parent.width
                    }
                }

                AppButton {
                    visible: hasProfile
                    enabled: !profile.isActive
                    text: profile.isActive ? "使用中" : "立即切换"
                    variant: profile.isActive ? "secondary" : "primary"
                    onClicked: root.activateRequested()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0
            visible: hasProfile

            // Section nav
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 148
                color: Theme.bg1
                Rectangle {
                    anchors.right: parent.right
                    width: 1
                    height: parent.height
                    color: Theme.borderSoft
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    Repeater {
                        model: root.navItems
                        delegate: Rectangle {
                            required property var modelData
                            width: parent.width
                            height: 36
                            radius: 9
                            color: root.section === modelData.id ? Theme.accentSoft : (navHover.hovered ? Theme.cardHover : "transparent")
                            border.color: root.section === modelData.id ? Theme.accent + "55" : "transparent"
                            border.width: 1
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                spacing: 8
                                Text {
                                    text: modelData.icon
                                    color: root.section === modelData.id ? Theme.accent : Theme.textMute
                                    font.pixelSize: 12
                                }
                                Text {
                                    text: modelData.label
                                    color: root.section === modelData.id ? Theme.text : Theme.textDim
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: root.section === modelData.id ? Font.DemiBold : Font.Normal
                                }
                            }
                            HoverHandler { id: navHover }
                            TapHandler { onTapped: root.sectionSelected(modelData.id) }
                        }
                    }

                    Item { width: 1; height: 12 }

                    Text {
                        text: "操作"
                        color: Theme.textMute
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        leftPadding: 10
                    }
                    Item { width: 1; height: 4 }
                    AppButton {
                        width: parent.width
                        text: "打开目录"
                        variant: "ghost"
                        onClicked: root.openFolderRequested()
                    }
                    Item { width: 1; height: 4 }
                    AppButton {
                        width: parent.width
                        text: "复制 Profile"
                        variant: "ghost"
                        onClicked: root.duplicateRequested()
                    }
                    Item { width: 1; height: 4 }
                    AppButton {
                        width: parent.width
                        text: "删除"
                        variant: "ghost"
                        enabled: !profile.isActive
                        onClicked: root.deleteRequested()
                    }
                }
            }

            // Content
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // OVERVIEW
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 24
                    visible: root.section === "overview"
                    contentHeight: ov.implicitHeight + 20
                    clip: true
                    Column {
                        id: ov
                        width: parent.width
                        spacing: 16

                        Row {
                            spacing: 8
                            Repeater {
                                model: root.colors
                                delegate: Item {
                                    required property color modelData
                                    width: 22
                                    height: 22
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: profile.color === modelData ? 20 : 14
                                        height: width
                                        radius: width / 2
                                        color: modelData
                                        border.width: profile.color === modelData ? 2 : 0
                                        border.color: "#fff"
                                    }
                                    TapHandler { onTapped: root.colorRequested(modelData) }
                                }
                            }
                        }

                        RowLayout {
                            width: parent.width
                            spacing: 10
                            Repeater {
                                model: [
                                    { k: "Providers", v: profile.providerCount || 0, c: Theme.accent },
                                    { k: "MCP", v: profile.mcpCount || 0, c: "#22D3EE" },
                                    { k: "Agents", v: profile.agentCount || 0, c: "#A78BFA" },
                                    { k: "Commands", v: profile.commandCount || 0, c: Theme.warning },
                                    { k: "Skills", v: profile.skillCount || 0, c: Theme.success },
                                    { k: "Plugins", v: profile.pluginCount || 0, c: "#FB7185" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    height: 68
                                    radius: Theme.radiusSm
                                    color: Theme.bg1
                                    border.color: Theme.borderSoft
                                    border.width: 1
                                    Rectangle {
                                        anchors.top: parent.top
                                        width: parent.width
                                        height: 2
                                        color: modelData.c
                                        opacity: 0.75
                                    }
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 3
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "" + modelData.v
                                            color: Theme.text
                                            font.pixelSize: 18
                                            font.weight: Font.Bold
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: modelData.k
                                            color: Theme.textMute
                                            font.pixelSize: 10
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            implicitHeight: meta.implicitHeight + 28
                            radius: Theme.radiusSm
                            color: Theme.bg1
                            border.color: Theme.borderSoft
                            border.width: 1
                            Column {
                                id: meta
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 16
                                spacing: 10
                                MetaLine { k: "Model"; v: profile.model || "—" }
                                MetaLine { k: "Default agent"; v: profile.defaultAgent || "—" }
                                MetaLine { k: "Path"; v: profile.path || "—" }
                            }
                        }

                        Text {
                            visible: providers && providers.length
                            text: "Providers（点击进入隔离编辑）"
                            color: Theme.textMute
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 0.6
                        }

                        Flow {
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: providers || []
                                delegate: Rectangle {
                                    required property var modelData
                                    radius: 10
                                    color: Theme.bg2
                                    border.color: Theme.border
                                    border.width: 1
                                    width: chipCol.implicitWidth + 20
                                    height: chipCol.implicitHeight + 16
                                    Column {
                                        id: chipCol
                                        anchors.centerIn: parent
                                        spacing: 2
                                        Text {
                                            text: modelData.id
                                            color: Theme.text
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            text: (modelData.modelCount || 0) + " models · " + (modelData.baseURL || modelData.npm || "")
                                            color: Theme.textMute
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                            width: 180
                                        }
                                    }
                                    TapHandler {
                                        onTapped: {
                                            root.providerSelected(modelData.id)
                                            root.sectionSelected("providers")
                                        }
                                    }
                                    HoverHandler { id: ch }
                                    opacity: ch.hovered ? 1 : 0.9
                                }
                            }
                        }

                        Text {
                            text: "提示：配置修改后，若该 profile 为 ACTIVE，会同步写入 ~/.config/opencode；请重启 opencode 生效。"
                            width: parent.width
                            wrapMode: Text.WordWrap
                            color: Theme.textMute
                            font.pixelSize: 11
                            lineHeight: 1.35
                        }
                    }
                }

                // GENERAL
                GeneralEditor {
                    anchors.fill: parent
                    anchors.margins: 20
                    visible: root.section === "general"
                    general: root.general
                    rawJson: root.rawConfig
                    editMode: root.editMode
                    onModeSelected: (m) => root.editModeSelected(m)
                    onSaveGui: (form) => root.saveGeneral(form)
                    onSaveJson: (json) => root.saveRaw(json)
                }

                // PROVIDERS — split list + editor
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12
                    visible: root.section === "providers"

                    Rectangle {
                        Layout.preferredWidth: 220
                        Layout.fillHeight: true
                        radius: Theme.radiusSm
                        color: Theme.bg1
                        border.color: Theme.borderSoft
                        border.width: 1

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "PROVIDERS"
                                    color: Theme.textMute
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1
                                    Layout.fillWidth: true
                                }
                                AppButton {
                                    text: "＋"
                                    variant: "primary"
                                    implicitWidth: 36
                                    onClicked: root.addProvider()
                                }
                            }

                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 4
                                model: providers
                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width
                                    height: 56
                                    radius: 10
                                    color: modelData.id === root.selectedProviderId ? Theme.accentSoft : (ph.hovered ? Theme.cardHover : "transparent")
                                    border.color: modelData.id === root.selectedProviderId ? Theme.accent + "66" : "transparent"
                                    border.width: 1
                                    Column {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.margins: 12
                                        spacing: 3
                                        Text {
                                            text: modelData.id
                                            color: Theme.text
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            width: parent.width
                                        }
                                        Text {
                                            text: (modelData.modelCount || 0) + " models"
                                                  + (modelData.baseURL ? " · " + modelData.baseURL : "")
                                            color: Theme.textMute
                                            font.pixelSize: 10
                                            elide: Text.ElideMiddle
                                            width: parent.width
                                        }
                                    }
                                    HoverHandler { id: ph }
                                    TapHandler { onTapped: root.providerSelected(modelData.id) }
                                }
                            }
                        }
                    }

                    ProviderEditor {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        provider: root.selectedProvider
                        editMode: root.editMode
                        onModeSelected: (m) => root.editModeSelected(m)
                        onSaveGui: (id, form, models) => root.saveProviderGui(id, form, models)
                        onSaveJson: (id, json) => root.saveProviderJson(id, json)
                        onDeleteRequested: (id) => root.deleteProvider(id)
                        onRenameRequested: (oldId, newId) => root.renameProvider(oldId, newId)
                    }
                }

                // MCP
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12
                    visible: root.section === "mcp"

                    Rectangle {
                        Layout.preferredWidth: 220
                        Layout.fillHeight: true
                        radius: Theme.radiusSm
                        color: Theme.bg1
                        border.color: Theme.borderSoft
                        border.width: 1
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "MCP SERVERS"
                                    color: Theme.textMute
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1
                                    Layout.fillWidth: true
                                }
                                AppButton {
                                    text: "＋"
                                    variant: "primary"
                                    implicitWidth: 36
                                    onClicked: root.addMcp()
                                }
                            }
                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 4
                                model: mcpServers
                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width
                                    height: 52
                                    radius: 10
                                    color: modelData.id === root.selectedMcpId ? Theme.accentSoft : (mh.hovered ? Theme.cardHover : "transparent")
                                    border.color: modelData.id === root.selectedMcpId ? Theme.accent + "66" : "transparent"
                                    border.width: 1
                                    Column {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.margins: 12
                                        spacing: 2
                                        Text {
                                            text: modelData.id
                                            color: Theme.text
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            text: (modelData.type || "?") + (modelData.enabled === false ? " · disabled" : "")
                                            color: Theme.textMute
                                            font.pixelSize: 10
                                        }
                                    }
                                    HoverHandler { id: mh }
                                    TapHandler { onTapped: root.mcpSelected(modelData.id) }
                                }
                            }
                        }
                    }

                    McpEditor {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        server: root.selectedMcp
                        editMode: root.editMode
                        onModeSelected: (m) => root.editModeSelected(m)
                        onSaveGui: (id, form) => root.saveMcpGui(id, form)
                        onSaveJson: (id, json) => root.saveMcpJson(id, json)
                        onDeleteRequested: (id) => root.deleteMcp(id)
                    }
                }

                // RAW full json
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 12
                    visible: root.section === "raw"
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "完整 opencode.json"
                            color: Theme.text
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                        }
                        AppButton {
                            text: "保存"
                            variant: "primary"
                            onClicked: root.saveRaw(fullRaw.text)
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: "#0A0D14"
                        border.color: Theme.borderSoft
                        border.width: 1
                        clip: true
                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 14
                            contentWidth: Math.max(width, fullRaw.contentWidth)
                            contentHeight: Math.max(height, fullRaw.contentHeight)
                            clip: true
                            TextEdit {
                                id: fullRaw
                                width: Math.max(parent.width, contentWidth)
                                height: Math.max(parent.height, contentHeight)
                                text: root.rawConfig
                                color: "#D0D7E6"
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                                selectByMouse: true
                                wrapMode: TextEdit.NoWrap
                                selectionColor: Theme.accent
                            }
                        }
                    }
                    // keep text in sync when config reloads
                    Connections {
                        target: root
                        function onRawConfigChanged() { fullRaw.text = root.rawConfig }
                    }
                }

                // SHELL
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 12
                    visible: root.section === "shell"
                    Text {
                        text: "临时使用（不改全局）"
                        color: Theme.text
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "OPENCODE_CONFIG_DIR 会加载该 profile 目录下的 agents/commands/plugins；OPENCODE_CONFIG 只额外 merge 一个 json。"
                        color: Theme.textDim
                        font.pixelSize: 12
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radius
                        color: "#0A0D14"
                        border.color: Theme.borderSoft
                        border.width: 1
                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 16
                            contentHeight: shellText.implicitHeight
                            clip: true
                            Text {
                                id: shellText
                                width: parent.width
                                text: root.shellHint
                                color: "#D0D7E6"
                                font.family: Theme.fontMono
                                font.pixelSize: 12
                                wrapMode: Text.WrapAnywhere
                                lineHeight: 1.45
                            }
                        }
                    }
                }
            }
        }

        // Empty
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !hasProfile
            Column {
                anchors.centerIn: parent
                spacing: 12
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "选择或捕获一个配置开始编辑"
                    color: Theme.textDim
                    font.pixelSize: 14
                }
            }
        }
    }

    component MetaLine: Item {
        property string k: ""
        property string v: ""
        width: parent ? parent.width : 200
        height: 20
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 110
            text: k
            color: Theme.textMute
            font.pixelSize: 12
        }
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 110
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: v
            color: Theme.text
            font.pixelSize: 13
            elide: Text.ElideMiddle
            font.family: k === "Path" ? Theme.fontMono : Theme.fontUi
        }
    }
}
