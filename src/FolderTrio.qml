import QtQuick
import QtQuick.Controls
import Tiroir

// yazi's three columns: the folder above, the folder being shown, and a look
// at the item under the cursor (what's inside a folder, or a file's
// preview), side by side in the widths yazi's `[mgr] ratio` gives them
// (1:4:3 unless yazi.toml says otherwise). Unlike Folio's columns nothing
// scrolls sideways: the three always fill the pane.
FocusScope {
    id: trio

    property alias currentIndex: here.currentIndex
    property real zoom: 1
    readonly property int rowHeight: Math.round(32 * zoom * theme.textScale)
    // The pane whose selected file the preview describes.
    property var detailsPane: null
    readonly property var details: preview.item

    // The share of the width each column takes; a 0 leaves that column out,
    // as in yazi.
    readonly property var ratio: YaziConfig.ratio
    readonly property real unit: {
        const total = ratio[0] + ratio[1] + ratio[2]
        const separators = (ratio[0] > 0 ? 1 : 0) + (ratio[2] > 0 ? 1 : 0)
        return total > 0 ? Math.max(0, width - separators) / total : 0
    }

    function select(row, keep) { selecting.select(row, keep) }
    signal cursorLetGo()
    function letGo() { selecting.letGo(); cursorLetGo() }
    function focusView() { here.forceActiveFocus() }
    // yazi's leave and enter (h, l): the parent folder, the one under the cursor.
    function leave() { backend.goUp() }
    function enter() { here.enter() }
    // The preview's ↑ and ↓: the row above or below in the current column.
    function stepRow(direction) { direction < 0 ? here.decrementCurrentIndex() : here.incrementCurrentIndex() }
    function menuAnchor() { return here.currentItem }
    // For yazi's commands (FolderPane.runCommand): how many rows, a
    // screenful, moving the cursor with the selection following it or
    // leaving the selection as it is, and adding or removing the cursor's item.
    readonly property int rowCount: here.count
    readonly property int pageRows: selecting.pageStep
    function moveCursor(row, keepSelection) {
        if (row < 0 || row >= here.count)
            return
        const down = row > here.currentIndex
        if (keepSelection)
            selecting.moveTo(row)
        else
            select(row, false)
        selecting.keepInSight(row, YaziConfig.scrolloff, down)
    }
    function toggleCursor() {
        if (here.currentIndex < 0)
            return
        backend.folder.toggleSelected(here.currentIndex)
        selecting.setAnchor(here.currentIndex)
    }
    // The rows reflow, so bring the cursor's row back into trio.
    onRowHeightChanged: Qt.callLater(() => {
        if (here.currentIndex >= 0) {
            here.forceLayout()
            here.positionViewAtIndex(here.currentIndex, ListView.Contain)
        }
    })

    Selecting { id: selecting; view: here; pageStep: Math.max(1, Math.floor(here.height / trio.rowHeight) - 1) }

    // Right-click on an item (selecting it) or on empty space, in any column.
    signal contextMenu(var item, string folder, point at)

    // The folder above, as yazi shows it: a real folder's parent, and
    // nothing for Recents, the trash, a plugin's view or /.
    readonly property string parentPath: {
        const p = backend.path
        if (!p.startsWith("/") || p === "/" || (detailsPane && detailsPane.inTrash))
            return ""
        const slash = p.lastIndexOf("/")
        return slash <= 0 ? "/" : p.slice(0, slash)
    }
    readonly property string hereName: {
        const p = backend.path
        return p.slice(p.lastIndexOf("/") + 1)
    }

    // The item under the cursor, held steady while Backend::go() updates the
    // folder, so the preview never flashes on a transient row 0.
    property var selected: ({})
    Binding {
        target: trio
        property: "selected"
        when: !backend.navigating
        restoreMode: Binding.RestoreNone
        value: {
            backend.folder.count
            return here.currentIndex >= 0 ? backend.folder.get(here.currentIndex) : ({})
        }
    }

    component Separator: Rectangle { width: 1; height: parent ? parent.height : 0; color: Qt.alpha(theme.foreground, 0.1) }
    // Where the first item would be, lined up with the names.
    component ColumnEmpty: TiroirText {
        readonly property int nameInset: 14 + Math.round(20 * trio.zoom * theme.textScale) + 12
        x: LayoutMirroring.enabled ? parent.width - width - nameInset : nameInset
        y: 8
        width: Math.max(0, parent.width - nameInset - 14)
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.Wrap
        color: theme.secondaryForeground
    }

    Row {
        id: row
        anchors.fill: parent

        // The folder above, with the one being shown marked; a click goes
        // to what's clicked, as yazi's parent column does.
        FileListView {
            id: above
            width: Math.floor(trio.ratio[0] * trio.unit)
            height: row.height
            visible: width > 0
            model: FolderModel {
                id: aboveFolder
                path: trio.ratio[0] > 0 ? trio.parentPath : ""
                showHidden: backend.folder.showHidden
                sortMode: { backend.sortsRevision; return backend.sortOf(aboveFolder.path) }
                foldersFirst: backend.folder.foldersFirst
                filter: backend.folder.filter
                onLoaded: above.revealHere()
            }
            function revealHere() {
                if (count === 0 || height <= 0)
                    return
                forceLayout()
                positionViewAtIndex(Math.max(0, aboveFolder.indexOf(trio.hereName)), ListView.Center)
            }
            Connections {
                target: trio
                function onHereNameChanged() { Qt.callLater(above.revealHere) }
            }
            Connections {
                target: translator
                function onChanged() { aboveFolder.reload() }
            }
            FolderDrop { parent: above; anchors.fill: parent; z: -1; folder: trio.parentPath }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: (point) => {
                    const index = above.indexAt(point.position.x, point.position.y + above.contentY)
                    trio.contextMenu(index >= 0 ? aboveFolder.get(index) : null, trio.parentPath, point.scenePosition)
                }
            }
            delegate: FileRow {
                width: above.width
                zoom: trio.zoom
                trail: name === trio.hereName
                pictures: false
                onClicked: { here.forceActiveFocus(); backend.showItem(path) }
                onActivated: backend.open(path)
            }
        }
        Separator { visible: above.visible }

        // The folder being shown: its selection is the window's.
        FileListView {
            id: here
            width: Math.floor(trio.ratio[1] * trio.unit)
            height: row.height
            focus: true
            // Arrow keys go through Selecting so Ctrl/Alt/Meta combos aren't taken by ListView.
            keyNavigationEnabled: false
            // No cursor of its own to start with: the pane puts it back
            // where the last view had it, and one on the first item would
            // select that instead.
            currentIndex: -1
            highlightFollowsCurrentItem: false
            model: backend.folder
            function letGo() { trio.letGo() }

            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: (point) => trio.contextMenu(selecting.menuAt(point), backend.path, point.scenePosition)
            }
            Band { view: here; rowHeight: trio.rowHeight }
            FolderDrop { parent: here; anchors.fill: parent; z: -1; folder: backend.path; items: trio }

            Keys.onPressed: (event) => selecting.handleKey(event)
            // → into the folder under the cursor, ← up to the one above;
            // mirrored, the other way round.
            function enter() {
                if (trio.selected.isDir === true)
                    backend.navigate(trio.selected.path)
            }
            Keys.onRightPressed: (event) => {
                if (!selecting.plain(event)) { event.accepted = false; return }
                trio.LayoutMirroring.enabled ? backend.goUp() : enter()
            }
            Keys.onLeftPressed: (event) => {
                if (!selecting.plain(event)) { event.accepted = false; return }
                trio.LayoutMirroring.enabled ? enter() : backend.goUp()
            }

            delegate: FileRow {
                width: here.width
                zoom: trio.zoom
                linemode: trio.detailsPane ? trio.detailsPane.linemode : YaziConfig.linemode
                current: selected
                cursor: ListView.isCurrentItem
                finding: backend.folder.finding
                foundLine: backend.folder.searchContents ? backend.folder.get(index).found || "" : ""
                onClicked: (modifiers) => { selecting.click(index, modifiers); here.forceActiveFocus() }
                onActivated: backend.open(path)
            }

            ColumnEmpty {
                readonly property bool searching: backend.folder.loading && backend.folder.query.length > 0
                visible: here.count === 0 && (!backend.folder.loading || searching) && backend.folder.error.length === 0
                text: searching ? qsTr("Searching…")
                    : backend.folder.query || backend.folder.narrow ? qsTr("No matches")
                    : plugins.views[backend.path] && plugins.views[backend.path].empty ? plugins.views[backend.path].empty : qsTr("Empty")
            }
        }
        Separator { visible: look.visible }

        // A look at the item under the cursor: what's inside a folder, or
        // the file's preview and facts.
        Item {
            id: look
            width: Math.max(0, row.width - above.width - here.width - (above.visible ? 1 : 0) - 1)
            height: row.height
            visible: trio.ratio[2] > 0 && width > 0

            FileListView {
                id: inside
                anchors.fill: parent
                visible: trio.selected.isDir === true
                model: FolderModel {
                    id: insideFolder
                    path: inside.visible ? trio.selected.path : ""
                    showHidden: backend.folder.showHidden
                    sortMode: { backend.sortsRevision; return backend.sortOf(insideFolder.path) }
                    foldersFirst: backend.folder.foldersFirst
                    filter: backend.folder.filter
                }
                Connections {
                    target: translator
                    function onChanged() { insideFolder.reload() }
                }
                FolderDrop { parent: inside; anchors.fill: parent; z: -1; folder: insideFolder.path }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (point) => {
                        const index = inside.indexAt(point.position.x, point.position.y + inside.contentY)
                        trio.contextMenu(index >= 0 ? insideFolder.get(index) : null, insideFolder.path, point.scenePosition)
                    }
                }
                delegate: FileRow {
                    width: inside.width
                    zoom: trio.zoom
                    pictures: false
                    onClicked: { here.forceActiveFocus(); backend.showItem(path) }
                    onActivated: backend.open(path)
                }
                ColumnEmpty {
                    visible: inside.count === 0 && !insideFolder.loading
                    text: insideFolder.error.length > 0 ? insideFolder.error : qsTr("Empty")
                }
            }

            // Loaded by URL so PreviewPane isn't compiled until a file is
            // under the cursor.
            Loader {
                id: preview
                anchors.fill: parent
                active: look.visible && trio.selected.path !== undefined && trio.selected.isDir !== true
                visible: active
                source: "PreviewPane.qml"
                onLoaded: item.folderPane = Qt.binding(() => trio.detailsPane)
                // Unloading while its button has the keyboard leaves it on
                // this FocusScope; hand it back to the files.
                onActiveChanged: if (!active && trio.activeFocus && !here.activeFocus) trio.focusView()
            }
            Connections {
                target: preview.item
                function onFinished() { trio.focusView() }
            }
        }
    }
}
