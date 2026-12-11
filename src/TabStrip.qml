import QtQuick
import QtQuick.Layouts

// yazi's tabs, under the path once there are two: each with its number, the
// key that goes to it, and its folder's name or the name it was given. A
// click goes to one, a middle click closes it.
Rectangle {
    id: strip

    required property var host

    implicitHeight: Math.round(32 * theme.textScale)
    color: "transparent"

    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.12) }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 4

        Repeater {
            model: strip.host.tabs
            delegate: Rectangle {
                id: tab
                required property var modelData
                required property int index
                readonly property bool current: modelData === strip.host.activePane
                objectName: "tab"
                // The tabs share the strip; each as wide as its name needs,
                // when there's room.
                Layout.fillWidth: true
                Layout.maximumWidth: Math.ceil(label.implicitWidth) + 24
                Layout.fillHeight: true
                Layout.topMargin: 3
                Layout.bottomMargin: 4
                radius: Math.min(4, theme.radius)
                color: current ? Qt.alpha(theme.accent, 0.16) : hover.hovered ? Qt.alpha(theme.foreground, 0.06) : "transparent"
                border.width: current ? 1 : 0
                border.color: theme.accent

                TiroirText {
                    id: label
                    objectName: "tabLabel"
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    // The backend's title (Home, Trash) is translated in C++.
                    text: {
                        translator.language
                        return (tab.index + 1) + "  " + (tab.modelData.tabName || tab.modelData.paneBackend.title)
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: tab.current ? theme.accent : theme.secondaryForeground
                    size: 12
                }
                HoverHandler { id: hover }
                TapHandler {
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onTapped: (point, button) => {
                        if (button === Qt.MiddleButton)
                            strip.host.closeTab(tab.modelData)
                        else
                            strip.host.showTab(tab.modelData)
                    }
                }
            }
        }
        Item { Layout.fillWidth: true }
    }
}
