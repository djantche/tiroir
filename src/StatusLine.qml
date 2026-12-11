import QtQuick
import QtQuick.Layouts
import Tiroir 1.0
import "Format.js" as Format

// yazi's status line, under the files: the mode, the item under the cursor
// (its size and name), how many are selected and on the clipboard, then its
// permissions and where the cursor is in the folder.
Rectangle {
    id: line

    required property var pane
    readonly property var item: pane.current
    readonly property bool hasItem: item !== undefined && item.path !== undefined
    readonly property var stat: hasItem ? backend.statOf(item.path) : ({})
    readonly property int selected: backend.folder.selectedCount || 0
    // A file chooser's or a test's stand-in may not count the clipboard.
    readonly property int cut: fileOps.cutCount || 0
    readonly property int copied: fileOps.copiedCount || 0

    function showTasks() {
        if (pane.host)
            pane.host.tasksVisible = true
    }

    implicitHeight: Math.round(26 * theme.textScale)
    color: Qt.alpha(theme.foreground, 0.04)

    component Said: TiroirText {
        color: theme.secondaryForeground
        size: 12
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 12

        // yazi's mode names, which like key names aren't translated: normal,
        // or visual mode selecting (v) or unselecting (V).
        Rectangle {
            objectName: "statusMode"
            readonly property string mode: line.pane.visual === "select" ? "SEL" : line.pane.visual === "unset" ? "UNS" : "NOR"
            readonly property bool visual: mode !== "NOR"
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: modeText.implicitWidth + 14
            implicitHeight: modeText.implicitHeight + 4
            radius: Math.min(4, theme.radius)
            // Visual mode shows outlined, so the modes differ at a glance in
            // any theme.
            color: visual ? "transparent" : theme.accent
            border.width: 1
            border.color: theme.accent
            TiroirText {
                id: modeText
                anchors.centerIn: parent
                text: parent.mode
                color: parent.visual ? theme.accent : theme.accentForeground
                size: 11
                font.bold: true
            }
        }
        Said {
            visible: line.hasItem && !line.item.isDir && line.item.kind !== "item"
            text: { translator.language; return visible ? Format.size(line.item.size) : "" }
        }
        TiroirText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            text: line.hasItem ? line.item.name : ""
            color: theme.foreground
            size: 12
            elide: Text.ElideMiddle
        }
        // What runs in the task manager, a click or w away. Work that ends
        // at once never flashes it.
        Row {
            id: working
            objectName: "statusTasks"
            readonly property int active: Tasks.active
            property bool shown: false
            visible: shown && active > 0
            spacing: 6
            Layout.alignment: Qt.AlignVCenter
            onActiveChanged: {
                if (active === 0) {
                    soon.stop()
                    shown = false
                } else if (!shown && !soon.running) {
                    soon.start()
                }
            }
            Component.onCompleted: shown = active > 0
            Timer { id: soon; interval: 500; onTriggered: working.shown = true }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(48 * theme.textScale)
                height: Math.max(3, Math.round(3 * theme.textScale))
                color: Qt.alpha(theme.foreground, 0.12)
                Rectangle {
                    anchors.left: parent.left
                    height: parent.height
                    width: Math.round(parent.width * (Tasks.progress < 0 ? 1 : Math.min(1, Tasks.progress)))
                    color: Qt.alpha(theme.accent, Tasks.progress < 0 ? 0.4 : 1)
                }
            }
            Said {
                text: qsTr("%Ln tasks", "", working.active)
                TapHandler { onTapped: line.showTasks() }
            }
        }
        Said {
            objectName: "statusFailed"
            visible: Tasks.failed > 0
            text: qsTr("%Ln failed", "", Tasks.failed)
            color: theme.red
            TapHandler { onTapped: line.showTasks() }
        }
        Said {
            objectName: "statusSelected"
            visible: line.selected > 1 || line.pane.marking
            text: qsTr("%Ln selected", "", line.selected)
            color: theme.accent
        }
        Said {
            objectName: "statusClipboard"
            visible: line.cut > 0 || line.copied > 0
            text: line.cut > 0 ? qsTr("%Ln cut", "", line.cut) : qsTr("%Ln copied", "", line.copied)
        }
        Said {
            visible: text.length > 0
            text: line.stat.permissions || ""
        }
        Said {
            objectName: "statusPosition"
            text: { translator.language; return (line.pane.currentIndex + 1).toLocaleString(Qt.locale(), "f", 0) + "/" + backend.folder.count.toLocaleString(Qt.locale(), "f", 0) }
        }
    }
}
