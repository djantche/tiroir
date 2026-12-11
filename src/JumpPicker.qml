import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Tiroir 1.0

// yazi's z and Z, in the window rather than a terminal's fzf: everything
// under the folder (z) or the folders zoxide remembers (Z), filtered as
// it's typed, the best first. ↑ ↓ (or Ctrl+J, Ctrl+K) choose, Enter goes
// there (to a file, to it in its folder), Escape closes.
TiroirDialog {
    id: dialog

    property string kind: "folders"
    property var results: []
    property int cursor: 0

    title: kind === "files" ? qsTr("Jump to a file or folder below") : qsTr("Jump to a folder you've been to")
    cardWidth: 680
    visible: false
    onScrimClicked: close()

    function open(which, folder) {
        kind = which
        field.text = ""
        Jumper.list(which, folder)
        refresh()
        visible = true
        field.forceActiveFocus()
    }
    function close() { visible = false }
    function refresh() {
        results = Jumper.matches(field.text, 200)
        cursor = 0
        list.positionViewAtBeginning()
    }
    function move(by) {
        if (results.length === 0)
            return
        cursor = Math.max(0, Math.min(results.length - 1, cursor + by))
        list.positionViewAtIndex(cursor, ListView.Contain)
    }
    function go() {
        const chosen = results[cursor]
        if (!chosen)
            return
        close()
        if (chosen.isDir)
            backend.navigate(chosen.path)
        else
            backend.showItem(chosen.path)
    }

    // What's listed arrives a piece at a time; the list follows it, a few
    // times a second at most.
    Connections {
        target: Jumper
        function onListChanged() { if (dialog.visible && !again.running) again.start() }
    }
    Timer { id: again; interval: 150; onTriggered: { const at = dialog.cursor; dialog.refresh(); dialog.cursor = Math.min(at, Math.max(0, dialog.results.length - 1)) } }

    PlainField {
        id: field
        objectName: "jumpField"
        Layout.fillWidth: true
        placeholderText: dialog.kind === "files" ? qsTr("Letters of the name or the path") : qsTr("Letters of the folder")
        onTextEdited: dialog.refresh()
        Keys.onPressed: (event) => {
            const ctrl = event.modifiers & Qt.ControlModifier
            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N)))
                dialog.move(1)
            else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P)))
                dialog.move(-1)
            else if (event.key === Qt.Key_PageDown)
                dialog.move(10)
            else if (event.key === Qt.Key_PageUp)
                dialog.move(-10)
            else
                return
            event.accepted = true
        }
        Keys.onReturnPressed: dialog.go()
        Keys.onEnterPressed: dialog.go()
        Keys.onEscapePressed: dialog.close()
    }

    TiroirText {
        objectName: "jumpStatus"
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        text: Jumper.error ? Jumper.error
              : Jumper.loading && dialog.results.length === 0 ? qsTr("Listing…")
              : dialog.results.length === 0 ? qsTr("No matches")
              : qsTr("%Ln matches", "", dialog.results.length)
        color: Jumper.error ? theme.red : theme.secondaryForeground
        size: 12
        wrapMode: Text.Wrap
    }

    ListView {
        id: list
        objectName: "jumpList"
        Layout.fillWidth: true
        readonly property int rowHeight: Math.round(40 * theme.textScale)
        Layout.preferredHeight: rowHeight * 9
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: TiroirScrollBar { }
        model: dialog.results
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            objectName: "jumpRow"
            width: list.width
            height: list.rowHeight
            radius: Math.min(4, theme.radius)
            color: index === dialog.cursor ? Qt.alpha(theme.accent, 0.18) : "transparent"
            border.width: index === dialog.cursor ? 1 : 0
            border.color: theme.accent
            MouseArea {
                anchors.fill: parent
                onClicked: dialog.cursor = row.index
                onDoubleClicked: { dialog.cursor = row.index; dialog.go() }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10
                Glyph {
                    name: row.modelData.isDir ? "folder" : "file"
                    size: 16
                    color: row.modelData.isDir ? theme.accent : theme.secondaryForeground
                }
                TiroirText {
                    text: row.modelData.name
                    color: row.index === dialog.cursor ? theme.accent : theme.foreground
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: list.width * 0.5
                }
                TiroirText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: row.modelData.where
                    color: theme.secondaryForeground
                    size: 12
                    elide: Text.ElideMiddle
                }
            }
        }
    }
}
