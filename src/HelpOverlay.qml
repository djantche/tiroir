import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Tiroir 1.0

// Every shortcut, one keypress away (?), in groups: what it does on the
// left, its keys as keycaps on the right. The groups flow into as many
// columns as the window has room for. It has the keyboard while it's shown,
// so the arrows scroll it rather than move through the files behind.
Rectangle {
    id: overlay

    signal dismissed()

    color: "transparent"

    // ↑ ↓, Page Up, Page Down, Home and End, for a window too short for it
    // all. Tab stays here too, rather than going on to a button behind the
    // overlay.
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            event.accepted = true
            return
        }
        const page = flick.height - 40
        const by = { [Qt.Key_Up]: -40, [Qt.Key_Down]: 40, [Qt.Key_PageUp]: -page, [Qt.Key_PageDown]: page,
                     [Qt.Key_Home]: -flick.contentHeight, [Qt.Key_End]: flick.contentHeight }[event.key]
        if (by === undefined)
            return
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + by))
        event.accepted = true
    }

    // Each shortcut is what it does, then its keys: the ways to do it, each
    // a list of keys pressed together. A word starting with ~ is something
    // done with the mouse ("click"), said rather than drawn as a key. Key
    // names (Shift, Alt, Ctrl) stay as they are in every language.
    // The preview window gives its own, in the same form.
    readonly property bool mirrored: LayoutMirroring.enabled
    // yazi's keys first, from the keymap as it is now (a keymap.toml of the
    // user's included), each with yazi's own description, its keys merged
    // where several do the same. Reading KeyMap.error ties it to the
    // keymap's changes.
    function keymapGroup(title, layer) {
        KeyMap.error
        const rows = []
        const byDesc = {}
        for (const b of KeyMap.bindings(layer)) {
            const desc = b.desc || b.run
            if (!(desc in byDesc)) {
                byDesc[desc] = [desc, []]
                rows.push(byDesc[desc])
            }
            byDesc[desc][1].push(b.on)
        }
        return { title: title, shortcuts: rows }
    }
    property var groups: [keymapGroup(qsTr("yazi's keys"), "mgr"), keymapGroup(qsTr("Task manager"), "tasks"),
        { title: qsTr("Moving around"), shortcuts: [
            [qsTr("Move the selection"), [["←", "↑", "→", "↓"]]],
            [qsTr("Into a folder / back out"), mirrored ? [["←"], ["→"]] : [["→"], ["←"]]],
            [qsTr("A screenful up or down"), [["Page Up"], ["Page Down"]]],
            [qsTr("First or last item"), [["Home"], ["End"]]],
            [qsTr("Open"), [["⏎"]]],
            [qsTr("Go to the parent folder"), [["Backspace"]]],
            [qsTr("In the list: close or open a folder in place"), [["h"], ["l"]]],
            [qsTr("In the grid: the tile left, below, above, right"), [["h"], ["j"], ["k"], ["l"]]],
            [qsTr("Go into the folder, in any view"), [["o"], ["⏎"]]],
            [qsTr("Back / forward"), [["Alt", "←"], ["Alt", "→"]]],
            [qsTr("Go home"), [["Alt", "Home"]]],
            [qsTr("Type a path or a server's address"), [["Alt", "D"]]],
            [qsTr("Show only what matches, as you type"), [["f"]]],
            [qsTr("Search this folder and below"), [["s"]]],
            [qsTr("Search by extension, alone or after a name"), [["s", "~ext:jpg,png"]]],
            [qsTr("Search inside the files below"), [["S"]]],
            [qsTr("End a search"), [["Ctrl", "S"]]],
            [qsTr("Find a name here, down / up"), [["/"], ["?"]]],
            [qsTr("The next / previous name found"), [["n"], ["N"]]],
            [qsTr("Jump below / to a folder you've been to"), [["z"], ["Z"]]],
            [qsTr("Sidebar, panes and details"), [["F6"], ["Shift", "F6"]]],
            [qsTr("To the sidebar / back to the files"), mirrored ? [["Ctrl", "L"], ["Ctrl", "H"]] : [["Ctrl", "H"], ["Ctrl", "L"]]]
        ]},
        { title: qsTr("Selecting"), shortcuts: [
            [qsTr("Select a range"), [["Shift", "~" + qsTr("click")], ["Shift", "↑↓"]]],
            [qsTr("Add or remove one"), [["Ctrl", "~" + qsTr("click")], ["Ctrl", "Space"]]],
            [qsTr("Move without changing the selection"), [["Ctrl", "↑↓"]]],
            [qsTr("Select with a rectangle"), [["~" + qsTr("drag on empty space")]]],
            [qsTr("Select everything"), [["Ctrl", "A"]]]
        ]},
        { title: qsTr("Files"), shortcuts: [
            [qsTr("Copy, cut, paste"), [["Ctrl", "C"], ["Ctrl", "X"], ["Ctrl", "V"]]],
            [qsTr("Copy the path as text"), [["Ctrl", "Shift", "C"]]],
            [qsTr("Rename"), [["r"], ["F2"]]],
            [qsTr("Duplicate"), [["Ctrl", "Shift", "D"]]],
            [qsTr("New folder"), [["Ctrl", "Shift", "N"]]],
            [qsTr("Preview the selected file"), [["Tab"]]],
            [qsTr("Move to the trash"), [["d"], ["Delete"]]],
            [qsTr("Delete permanently (asks first)"), [["D"], ["Shift", "Delete"]]],
            [qsTr("Undo / redo"), [["Ctrl", "Z"], ["Ctrl", "Shift", "Z"]]],
            [qsTr("Pin or unpin the folder"), [["Ctrl", "P"]]],
            [qsTr("Everything else"), [["~" + qsTr("right-click")], ["Alt", "⏎"]]]
        ]},
        { title: qsTr("View"), shortcuts: [
            [qsTr("Columns, list or grid"), [["Ctrl", "1"], ["Ctrl", "2"], ["Ctrl", "3"]]],
            [qsTr("yazi's three columns"), [["Ctrl", "4"]]],
            [qsTr("Bigger, smaller or normal tiles and rows"), [["Ctrl", "="], ["Ctrl", "-"], ["Ctrl", "0"]]],
            [qsTr("Next or previous sort order"), [["Ctrl", "Shift", "S"]]],
            [qsTr("Folders first"), [["Ctrl", "Alt", "S"]]],
            [qsTr("Show hidden files"), [["."]]],
            [qsTr("Reload"), [["F5"]]]
        ]},
        { title: qsTr("Window"), shortcuts: [
            [qsTr("New window"), [["Ctrl", "N"]]],
            [qsTr("Unpin from the sidebar"), [["Delete"]]],
            [qsTr("Show these shortcuts"), [["~"], ["F1"]]]
        ]}
    ]

    // As many columns as fit cleanly at the current text scale, capped at the
    // number of groups, and balanced so the tallest column is about as short as
    // it can be. Each column takes its natural width when there is room, and
    // narrows to fit a small window (the preview's can be 480 wide), eliding
    // descriptions first; anything taller than the card scrolls with a visible
    // scroll bar.
    readonly property int cardMargin: 24
    readonly property int cardPadding: 24
    readonly property int columnGap: Math.round(40 * theme.textScale)
    readonly property int availableWidth: Math.max(0, width - cardMargin * 2 - cardPadding * 2)
    // Sized for the longest English row ("Search by extension, alone or after a name" plus its keycaps).
    readonly property int minColumnWidth: Math.round(520 * theme.textScale)
    readonly property int columnCount: Math.max(1, Math.min(3, groups.length,
        Math.floor((availableWidth + columnGap) / (minColumnWidth + columnGap))))
    readonly property var columns: {
        const columns = [], lengths = []
        for (let i = 0; i < columnCount; ++i) {
            columns.push([])
            lengths.push(0)
        }
        const ordered = columnCount > 1 ? [...groups].sort((a, b) => b.shortcuts.length - a.shortcuts.length) : groups
        for (const group of ordered) {
            const shortest = lengths.indexOf(Math.min(...lengths))
            columns[shortest].push(group)
            lengths[shortest] += group.shortcuts.length + 2
        }
        if (columnCount > 1) {
            const rank = g => groups.indexOf(g)
            for (const c of columns)
                c.sort((a, b) => rank(a) - rank(b))
            columns.sort((a, b) => rank(a[0]) - rank(b[0]))
        }
        return columns
    }

    MouseArea { anchors.fill: parent; onClicked: overlay.dismissed() }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - overlay.cardMargin * 2, Math.ceil(content.implicitWidth) + overlay.cardPadding * 2)
        height: Math.min(parent.height - overlay.cardMargin * 2, Math.ceil(content.implicitHeight) + overlay.cardPadding * 2)
        color: theme.background
        border.width: 1
        border.color: theme.accent
        radius: theme.radius
        // Clicks inside don't dismiss it.
        MouseArea { anchors.fill: parent }

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.topMargin: overlay.cardPadding
            anchors.bottomMargin: overlay.cardPadding
            anchors.leftMargin: overlay.cardPadding / 2
            anchors.rightMargin: overlay.cardPadding / 2
            contentWidth: width
            contentHeight: Math.ceil(content.implicitHeight)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: TiroirScrollBar { policy: ScrollBar.AlwaysOn }

            ColumnLayout {
                id: content
                x: overlay.cardPadding / 2
                width: flick.width - overlay.cardPadding
                spacing: 16

                RowLayout {
                    Layout.fillWidth: true
                    TiroirText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: qsTr("Keyboard shortcuts")
                        color: theme.brightForeground
                        size: 16
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    TiroirText { text: qsTr("Escape closes"); color: theme.secondaryForeground; size: 12 }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: overlay.columnGap
                    Repeater {
                        model: overlay.columns
                        ColumnLayout {
                            id: column
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            spacing: 14
                            Repeater {
                                model: column.modelData
                                Group { }
                            }
                        }
                    }
                }
            }
        }
    }

    // A group: its title, then a row for each shortcut.
    component Group: ColumnLayout {
        id: group
        required property var modelData
        Layout.fillWidth: true
        spacing: 2
        TiroirText {
            Layout.fillWidth: true
            Layout.bottomMargin: 4
            horizontalAlignment: Text.AlignLeft
            text: group.modelData.title
            color: theme.secondaryForeground
            size: 11
            font.letterSpacing: 1.3
            font.capitalization: Font.AllUppercase
            elide: Text.ElideRight
        }
        Repeater {
            model: group.modelData.shortcuts
            RowLayout {
                id: shortcut
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(25 * theme.textScale)
                spacing: 16
                // Aligned explicitly, so that it's mirrored with the rest.
                TiroirText {
                    objectName: "shortcutDescription"
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: shortcut.modelData[0]
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                Row {
                    spacing: 6
                    Repeater {
                        model: shortcut.modelData[1]
                        Row {
                            id: way
                            required property var modelData
                            required property int index
                            spacing: 4
                            TiroirText {
                                visible: way.index > 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "/"
                                color: theme.secondaryForeground
                                size: 12
                            }
                            Repeater {
                                model: way.modelData
                                Key { }
                            }
                        }
                    }
                }
            }
        }
    }

    // A key as a keycap, or something done with the mouse as a word.
    component Key: Item {
        id: key
        required property string modelData
        // "~" alone is yazi's help key, not a word.
        readonly property bool word: modelData.startsWith("~") && modelData.length > 1
        implicitWidth: word ? said.implicitWidth : Math.max(Math.round(24 * theme.textScale), cap.implicitWidth + Math.round(14 * theme.textScale))
        implicitHeight: Math.round(22 * theme.textScale)
        Rectangle {
            visible: !key.word
            anchors.fill: parent
            radius: Math.min(4, theme.radius)
            color: Qt.alpha(theme.foreground, 0.06)
            border.width: 1
            border.color: Qt.alpha(theme.foreground, 0.18)
        }
        TiroirText {
            id: cap
            visible: !key.word
            anchors.centerIn: parent
            text: key.modelData
            color: theme.accent
            size: 12
        }
        TiroirText {
            id: said
            visible: key.word
            anchors.verticalCenter: parent.verticalCenter
            text: key.modelData.slice(1)
            color: theme.secondaryForeground
            size: 12
        }
    }
}
