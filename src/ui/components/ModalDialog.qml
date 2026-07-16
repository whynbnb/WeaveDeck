import QtQuick
import QtQuick.Layouts
import OpenCodeSwitcher
// AppButton lives in same components module via URI

Item {
    id: root
    anchors.fill: parent
    visible: opacity > 0.01
    opacity: open ? 1 : 0
    z: 500

    property bool open: false
    property string title: ""
    property string subtitle: ""
    property string iconText: "✦"
    property color iconColor: Theme.accent
    property string primaryText: "确定"
    property string secondaryText: "取消"
    property string primaryVariant: "primary"
    property bool primaryEnabled: true
    property real cardWidth: 440

    default property alias contentData: body.data

    signal accepted()
    signal rejected()

    function show() { open = true }
    function hide() { open = false }

    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    // Scrim
    Rectangle {
        anchors.fill: parent
        color: "#00000099"
        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.open = false
                root.rejected()
            }
        }
    }

    // Card
    Rectangle {
        id: card
        width: Math.min(root.cardWidth, parent.width - 48)
        height: col.implicitHeight
        anchors.centerIn: parent
        radius: 20
        color: Theme.bgElevated
        border.color: Theme.border
        border.width: 1
        clip: true

        // top accent line
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.3; color: root.iconColor }
                GradientStop { position: 0.7; color: root.iconColor }
                GradientStop { position: 1.0; color: "transparent" }
            }
            opacity: 0.7
        }

        scale: root.open ? 1 : 0.94
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 0

            // Header
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.topMargin: 22
                Layout.bottomMargin: 6
                spacing: 14

                Rectangle {
                    width: 42
                    height: 42
                    radius: 12
                    color: root.iconColor + "28"
                    border.color: root.iconColor + "55"
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: root.iconText
                        color: root.iconColor
                        font.pixelSize: 18
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        text: root.title
                        color: Theme.text
                        font.family: Theme.fontUi
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                    Text {
                        visible: root.subtitle.length > 0
                        width: parent.width
                        text: root.subtitle
                        color: Theme.textDim
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        lineHeight: 1.35
                    }
                }
            }

            // Body
            Item {
                id: body
                Layout.fillWidth: true
                Layout.leftMargin: 22
                Layout.rightMargin: 22
                Layout.topMargin: 16
                Layout.bottomMargin: 8
                implicitHeight: childrenRect.height
            }

            // Footer
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 12
                height: 1
                color: Theme.borderSoft
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 18
                Layout.topMargin: 14
                Layout.bottomMargin: 18
                spacing: 10

                Item { Layout.fillWidth: true }

                AppButton {
                    text: root.secondaryText
                    variant: "secondary"
                    onClicked: {
                        root.open = false
                        root.rejected()
                    }
                }
                AppButton {
                    text: root.primaryText
                    variant: root.primaryVariant
                    enabled: root.primaryEnabled
                    onClicked: {
                        root.open = false
                        root.accepted()
                    }
                }
            }
        }
    }

    // keyboard: Enter / Escape
    Keys.onEscapePressed: {
        root.open = false
        root.rejected()
    }
    Keys.onReturnPressed: {
        if (root.primaryEnabled) {
            root.open = false
            root.accepted()
        }
    }
    onOpenChanged: if (open) forceActiveFocus()
}
