import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Tiroir 1.0

// One folder pane: its path bar, problems banner and the files (yazi's
// three columns, or Folio's columns, list or grid), with its own menu and dialogs, and its own folder,
// history, selection and preview through its own `backend` and `fileOps`.
FocusScope {
    id: pane

    // The window this pane is in, for the state the panes share.
    readonly property var host: ApplicationWindow.window
    readonly property bool active: !!host && host.activePane === pane
    readonly property var paneBackend: backend
    readonly property var paneFileOps: fileOps
    // yazi's tab_rename: what the tab is called instead of its folder.
    property string tabName: ""
    // Stops following the window's remembered view, which another tab may
    // now change.
    function keepView() {
        const view = viewMode
        viewMode = view
    }
    function say(glyph, text) { sortSaid.say(glyph, text) }
    // Each sort order, for the sidebar's button and its menu, and for Ctrl+S
    // and Ctrl+Shift+S.
    readonly property var sortOrders: [
        { mode: "name", label: qsTr("Name"), glyph: "sort-name", tip: qsTr("Sorted by name") },
        { mode: "kind", label: qsTr("Kind"), glyph: "sort-kind", tip: qsTr("Sorted by kind") },
        { mode: "modified", label: qsTr("Newest"), glyph: "sort-newest", tip: qsTr("Newest first") },
        { mode: "oldest", label: qsTr("Oldest"), glyph: "sort-oldest", tip: qsTr("Oldest first") },
        { mode: "size", label: qsTr("Size"), glyph: "sort-size", tip: qsTr("Biggest first") }
    ]
    // The other orders yazi's `sort` reaches, which the menu leaves out.
    readonly property var yaziSorts: [
        { mode: "name-reverse", glyph: "sort-name", tip: qsTr("Sorted by name, Z to A") },
        { mode: "size-reverse", glyph: "sort-size", tip: qsTr("Smallest first") },
        { mode: "extension", glyph: "sort-kind", tip: qsTr("Sorted by extension") },
        { mode: "extension-reverse", glyph: "sort-kind", tip: qsTr("Sorted by extension, Z to A") }
    ]
    readonly property var currentSort: sortOrders.find(o => o.mode === backend.folder.sortMode)
                                       || yaziSorts.find(o => o.mode === backend.folder.sortMode) || sortOrders[0]
    // Ctrl+S and Ctrl+Shift+S, through the sort orders.
    function stepSort(by) {
        const i = sortOrders.findIndex(o => o.mode === backend.folder.sortMode)
        backend.chooseSort(sortOrders[(i + by + sortOrders.length) % sortOrders.length].mode)
        // The sort button is out at the sidebar's foot: the order chosen
        // from the keyboard is said over the files, where the eyes are.
        sortSaid.say(currentSort.glyph, currentSort.tip)
    }
    function toggleFoldersFirst() {
        backend.setFoldersFirst(!backend.folder.foldersFirst)
        sortSaid.say("folder", backend.folder.foldersFirst ? qsTr("Folders first") : qsTr("Folders mixed in"))
    }
    // How far this pane's path bar reaches left, over the sidebar, so the
    // first pane's path starts at the window's edge.
    property int barLeft: 0
    // The columns' details column, while it shows a file, for Tab to reach.
    readonly property var details: view.item && view.item.details ? view.item.details : null

    // The view, remembered between launches by the window.
    property string viewMode: host ? host.viewMode : "columns"
    onViewModeChanged: if (host) host.viewMode = viewMode
    // How big the grid's tiles are, in steps (Ctrl+= / Ctrl+- / Ctrl+0, or
    // Ctrl+scroll), shared and remembered the same way as the view.
    property real zoom: host ? host.zoom : 1
    onZoomChanged: if (host) host.zoom = zoom
    readonly property var zoomSteps: [0.75, 1, 1.25, 1.5, 2]
    function zoomBy(step) {
        const at = zoomSteps.indexOf(zoom)
        zoom = zoomSteps[Math.max(0, Math.min(zoomSteps.length - 1, (at < 0 ? 1 : at) + step))]
    }
    readonly property var viewModes: ["trio", "columns", "list", "grid"]
    function cycleView() {
        viewMode = viewModes[(viewModes.indexOf(viewMode) + 1) % viewModes.length]
    }
    // yazi's line mode in the three columns: yazi.toml's, until `linemode`
    // (m and a letter) picks another for this pane.
    property string linemodeChosen: ""
    readonly property string linemode: linemodeChosen || YaziConfig.linemode

    // The cursor's item, carried across a switch of view and a re-read of
    // the folder. By path: Recents can list two files of the same name.
    property string lastPath: ""
    property string loadedPath: ""
    // The search the loaded listing answered.
    property string loadedQuery: ""
    // Set when a click on empty space lets go of the cursor: a re-read or a
    // switch of view leaves it let go of, until it moves again or another
    // folder arrives.
    property bool cursorLetGo: false
    // While a text field has the keyboard (renaming, a password), single-key
    // and clipboard shortcuts stand aside so typing works.
    // Whether a path is being typed in the pane's bar.
    readonly property bool editingPath: pathBar.editing
    // Whether a modal dialog or the shortcuts overlay covers the pane.
    readonly property bool modalOpen: asking || (!!host && (!!host.helpVisible || !!host.tasksVisible || !!host.chooserAsking))
    readonly property bool typing: modalOpen || pathBar.editing || pathBar.searchFocused || findBar.typing
                                   || (!!host && !!host.chooserTyping)
    // Whether one of the pane's dialogs is up, waiting on an answer.
    readonly property bool asking: (!!dialogLoader.item && dialogLoader.item.visible)
                                || !!fileOps.clash.name
                                || backend.mounter.asking
    onAskingChanged: {
        // A tab out of sight that needs an answer (a name clash in a copy
        // it's making) comes forward rather than waiting unseen.
        if (asking && !active && host && host.showTab)
            host.showTab(pane)
        if (asking || !active)
            return
        if (host && host.tasksVisible)
            host.returnKeyboard()
        else
            focusView()
    }
    function showFileMenu(item, folder, anchor, at, openedWithShift) {
        fileMenuLoader.active = true
        fileMenuLoader.item.show(item, folder, anchor, at, openedWithShift === true)
    }
    function openDialog(qml, init) {
        if (dialogLoader.item && dialogLoader.item.visible)
            return
        dialogLoader.source = qml
        init(dialogLoader.item)
    }
    function openRename(target) { openDialog("RenameDialog.qml", d => d.open(target)) }
    function openNewFolder(folder) {
        if (!folder.startsWith("/")) {
            backend.showMessage(qsTr("Folders can't be made here."))
            return
        }
        openDialog("RenameDialog.qml", d => d.openNewFolder(folder))
    }
    function openConfirm(heading, body, button, onConfirm, erases) { openDialog("ConfirmDialog.qml", d => d.ask(heading, body, button, onConfirm, erases)) }
    function openFormat(disk) { openDialog("FormatDialog.qml", d => d.open(disk)) }
    // Other Application… in an item's Open With menu.
    function openOpenWith(path, mime) { openDialog("OpenWithDialog.qml", d => d.open(path, mime)) }
    // View and navigation shortcuts work from the path and search bars too,
    // standing aside only while a modal dialog or the shortcuts overlay is up.
    readonly property bool viewKeys: active && !modalOpen
    // Keys for the pane as a whole (undo, a new window, searching) work
    // wherever the keyboard is, except while typing; keys for its files only
    // while the files have it, not while Tab has put it in the sidebar or the
    // details, where Delete or Space would act on files out of the keyboard's sight.
    readonly property bool paneKeys: active && !typing
    // The details column is inside the pane, so the pane keeps the keyboard
    // while Tab has put it there.
    readonly property bool keys: paneKeys && activeFocus && !(details && details.hasKeyboard)
    // What file actions act on: everything selected, or the item under
    // the cursor when nothing is.
    function selectedPaths() {
        return backend.folder.selectedCount > 0 ? backend.folder.selectedPaths() : (current.path ? [current.path] : [])
    }
    // The cursor's row, for the details to read the files beside it ahead.
    readonly property int currentIndex: view.item ? view.item.currentIndex : -1
    // Held steady while Backend::go() updates folder and breadcrumbs so
    // PreviewPane and shortcuts never flash on a transient row 0.
    property var current: ({})
    Binding {
        target: pane
        property: "current"
        when: !backend.navigating
        restoreMode: Binding.RestoreNone
        value: {
            // Re-read when the folder changes underneath the selection.
            backend.folder.count
            const index = view.item ? view.item.currentIndex : -1
            return index >= 0 ? backend.folder.get(index) : ({})
        }
    }
    // An open preview stays on the selected item, followed once the
    // folder's loaded has put the cursor back on it: a re-read leaves
    // another item on the cursor's row for a moment. A plugin's item isn't
    // a file: the preview keeps what it showed last.
    onCurrentChanged: Qt.callLater(follow)
    function follow() { if (backend.previewing && current.path && current.kind !== "item") backend.followSelection(current.path) }

    // In the trash, Delete means for good (after asking), and there's
    // Restore and Empty Trash. Nothing is renamed or made there: an item
    // without its note (or under another name) can't be restored.
    readonly property bool inTrash: fileOps.inTrash(backend.path)
    // Plugins' views list items, not files: there's nothing to copy, move,
    // rename, make, pin or preview there, only items to open.
    readonly property bool inView: backend.path.startsWith("plugin:")
    readonly property bool fileKeys: keys && !inView
    Binding { target: backend.folder; property: "items"; value: (plugins.views[backend.path] || {}).items || [] }
    // In a file chooser, only the files that fit the app's filter.
    Binding { target: backend.folder; property: "filter"; value: chooser ? chooser.patterns : [] }
    function deleteSelected() {
        const paths = pane.selectedPaths()
        if (pane.inTrash)
            confirmDelete(paths)
        else
            fileOps.trash(paths)
    }
    function confirmDelete(paths) {
        if (paths.length === 0)
            return
        const name = paths[0].slice(paths[0].lastIndexOf("/") + 1)
        openConfirm(qsTr("Delete for good?"),
                    paths.length === 1 ? qsTr("%1 will be deleted permanently. This can't be undone.").arg(name)
                                       : qsTr("%Ln items will be deleted permanently. This can't be undone.", "", paths.length),
                    qsTr("Delete"), () => fileOps.deleteForever(paths))
    }
    function emptyTrash() {
        const count = fileOps.trashCount()
        if (count === 0)
            return
        openConfirm(qsTr("Empty the trash?"),
                    qsTr("%Ln items will be deleted permanently. This can't be undone.", "", count),
                    qsTr("Empty Trash"), () => fileOps.emptyTrash())
    }

    // Burn from an image's menu.
    function confirmBurn(path, drive) {
        const name = path.slice(path.lastIndexOf("/") + 1)
        openConfirm(qsTr("Burn %1?").arg(name),
                    qsTr("Burning %1 erases everything on %2. This can't be undone.").arg(name, drive.title),
                    qsTr("Burn"), () => fileOps.burn(path, drive.id), true)
    }

    // Whichever pane has the keyboard is the one keys and the sidebar
    // follow.
    onActiveFocusChanged: if (activeFocus && host) host.activePane = pane
    function focusView() { if (view.item) view.item.focusView() }
    // Rename… in a sidebar folder's menu.
    function renameFolder(path) { openRename({ path: path, isDir: true }) }
    // A place picked in the sidebar: the columns start at it.
    function startAt(path) { if (view.item && view.item.startAt) view.item.startAt(path) }

    // Pins a folder to the sidebar, or unpins it when it's pinned already.
    function togglePin(target) {
        if (places.isPinned(target)) {
            places.unpin(target)
            return
        }
        const problem = places.pin(target)
        if (problem.length > 0)
            backend.showMessage(problem)
    }

    Shortcut { sequences: [StandardKey.Copy]; enabled: pane.fileKeys; onActivated: fileOps.copy(pane.selectedPaths()) }
    // Ctrl+X alone: StandardKey.Cut is Shift+Delete too on Linux, which
    // deletes for good here.
    Shortcut { sequence: "Ctrl+X"; enabled: pane.fileKeys; onActivated: fileOps.cut(pane.selectedPaths()) }
    Shortcut { sequences: [StandardKey.Paste]; enabled: pane.fileKeys; onActivated: fileOps.paste(backend.path) }
    // "Yank": the selected path (or the folder's) as text, for a terminal.
    Shortcut { sequence: "Ctrl+Shift+C"; enabled: pane.fileKeys; onActivated: { const paths = pane.selectedPaths(); fileOps.yank(paths.length > 0 ? paths : [backend.path]) } }
    Shortcut { sequence: "Delete"; enabled: pane.fileKeys; onActivated: pane.deleteSelected() }
    // Shift+Delete skips the trash, after asking.
    Shortcut { sequence: "Shift+Del"; enabled: pane.fileKeys; onActivated: pane.confirmDelete(pane.selectedPaths()) }
    Shortcut { sequence: "F2"; enabled: pane.fileKeys && !pane.inTrash; onActivated: if (pane.current.path) pane.openRename(pane.current) }
    Shortcut { sequence: "Ctrl+Z"; enabled: pane.paneKeys; onActivated: fileOps.undo() }
    Shortcut { sequences: ["Ctrl+Shift+Z", "Ctrl+Y"]; enabled: pane.paneKeys; onActivated: fileOps.redo() }
    Shortcut { sequences: [StandardKey.SelectAll]; enabled: pane.keys; onActivated: backend.folder.selectAll() }
    // Escape dismisses a problem the banner says, narrows a selection of
    // several back to the cursor, then ends a search. File work is stopped
    // in the task manager, as in yazi.
    Shortcut {
        sequence: "Escape"
        enabled: pane.keys
                 && (backend.message.length > 0 || backend.folder.selectedCount > 1
                     || backend.folder.query.length > 0 || backend.folder.narrow.length > 0)
        onActivated: {
            if (backend.message.length > 0)
                backend.dismissMessage()
            else if (backend.folder.selectedCount > 1)
                backend.folder.selectOnly(view.item ? view.item.currentIndex : -1)
            else
                pathBar.endSearch()
        }
    }
    Shortcut { sequence: "/"; enabled: pane.paneKeys && backend.path !== "recent:"; onActivated: pathBar.search() }
    // The right-click menu from the keyboard, beside the selected item.
    function showKeyFileMenu(openedWithShift) {
        const anchor = view.item && view.item.menuAnchor ? view.item.menuAnchor() : null
        pane.showFileMenu(pane.current.path ? pane.current : null, backend.path, anchor, null, openedWithShift)
    }
    Shortcut { sequences: ["Alt+Return", "Alt+Enter", "Menu"]; enabled: pane.keys; onActivated: pane.showKeyFileMenu(false) }
    Shortcut { sequence: "Shift+F10"; enabled: pane.keys; onActivated: pane.showKeyFileMenu(true) }
    Shortcut { sequence: "Ctrl+Shift+D"; enabled: pane.fileKeys && !pane.inTrash; onActivated: if (pane.current.path) fileOps.duplicate(pane.current.path) }
    Shortcut { sequences: [StandardKey.New]; enabled: pane.paneKeys; onActivated: backend.newWindow() }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: pane.fileKeys && !pane.inTrash; onActivated: pane.openNewFolder(backend.path) }
    // Works from the path and search fields too; pressed again in the path bar, it selects the path to replace.
    // Ctrl+L is vim's way to the pane on the right (see Main.qml), so a
    // path is typed after Alt+D, as in a browser.
    Shortcut { sequence: "Alt+D"; enabled: pane.viewKeys; onActivated: pathBar.editPath() }
    // Pins the selected folder, or the folder being shown when a file is
    // selected; pressed again, unpins it.
    Shortcut { sequence: "Ctrl+P"; enabled: pane.viewKeys && !pane.inView; onActivated: pane.togglePin(pane.current.isDir ? pane.current.path : backend.path) }
    Shortcut { sequence: "Ctrl+1"; enabled: pane.viewKeys; onActivated: pane.viewMode = "columns" }
    Shortcut { sequence: "Ctrl+2"; enabled: pane.viewKeys; onActivated: pane.viewMode = "list" }
    Shortcut { sequence: "Ctrl+3"; enabled: pane.viewKeys; onActivated: pane.viewMode = "grid" }
    Shortcut { sequence: "Ctrl+4"; enabled: pane.viewKeys; onActivated: pane.viewMode = "trio" }
    Shortcut { sequences: [StandardKey.ZoomIn, "Ctrl+="]; enabled: pane.viewKeys; onActivated: pane.zoomBy(1) }
    Shortcut { sequences: [StandardKey.ZoomOut]; enabled: pane.viewKeys; onActivated: pane.zoomBy(-1) }
    Shortcut { sequence: "Ctrl+0"; enabled: pane.viewKeys; onActivated: pane.zoom = 1 }
    Shortcut { sequences: ["Return", "Enter"]; enabled: pane.keys; onActivated: if (pane.current.path) backend.open(pane.current.path) }
    Shortcut { sequences: ["Backspace", "Alt+Up"]; enabled: pane.keys; onActivated: backend.goUp() }
    Shortcut { sequences: ["Alt+Left", "Back"]; enabled: pane.viewKeys; onActivated: backend.back() }
    Shortcut { sequences: ["Alt+Right", "Forward"]; enabled: pane.viewKeys; onActivated: backend.forward() }
    Shortcut { sequence: "Alt+Home"; enabled: pane.viewKeys; onActivated: backend.navigate(places.home) }
    // Ctrl+S steps through the sort orders, Ctrl+Shift+S back; Ctrl+Alt+S
    // toggles folders first. With a modifier, so that S, like every letter,
    // is typed to narrow the folder.
    Shortcut { sequence: "Ctrl+S"; enabled: pane.viewKeys; onActivated: pane.stepSort(1) }
    Shortcut { sequence: "Ctrl+Shift+S"; enabled: pane.viewKeys; onActivated: pane.stepSort(-1) }
    Shortcut { sequence: "Ctrl+Alt+S"; enabled: pane.viewKeys; onActivated: pane.toggleFoldersFirst() }
    Shortcut { sequences: ["F5", "Refresh"]; enabled: pane.viewKeys; onActivated: { backend.folder.reload(); places.refresh(); plugins.refresh() } }
    // yazi's commands, as the window's KeyEngine runs them from the keymap
    // (each as KeyMap::parseCommand takes it apart). Tiroir is vim-first: a
    // bare letter is a command, never typed into a filter (that's `f`).
    // What Tiroir can't do yet is said in the window rather than ignored.
    function runCommands(commands) {
        for (const command of commands)
            runCommand(command)
    }
    function runCommand(command) {
        const args = command.args
        const opts = command.opts
        if (command.layer === "tasks" && command.name === "show") {
            if (host)
                host.tasksVisible = true
            return
        }
        if (command.layer !== "mgr") {
            notYet(command)
            return
        }
        switch (command.name) {
        case "arrow": arrow(args[0] || "0"); break
        // Each view says what h and l mean in it (see their leave and
        // enter): the parent and the child in the columns, closing and
        // opening a folder in place in the list's tree, the tile beside in
        // the grid. o or Enter goes into a folder in any of them.
        case "leave": if (view.item && view.item.leave) view.item.leave(keepsMarks()); else backend.goUp(); break
        case "enter":
            if (view.item && view.item.enter)
                view.item.enter(keepsMarks())
            else if (current.isDir)
                backend.open(current.path)
            break
        case "back": backend.back(); break
        case "forward": backend.forward(); break
        // To where the link under the cursor points, that item under the cursor.
        case "follow": {
            const target = current.path ? backend.statOf(current.path).target || "" : ""
            if (target)
                backend.showItem(target)
            else
                backend.showMessage(qsTr("%1 isn't a link").arg(current.name || ""))
            break
        }
        // A path's folder, with it under the cursor.
        case "reveal":
            if (args.length > 0)
                backend.showItem(args[0] === "~" || args[0].startsWith("~/") ? places.home + args[0].slice(1) : args[0])
            break
        case "cd":
            if (opts.interactive)
                pathBar.editPath()
            else if (args.length > 0)
                backend.navigate(args[0] === "~" || args[0].startsWith("~/") ? places.home + args[0].slice(1) : args[0])
            break
        case "hidden":
            backend.folder.showHidden = args[0] === "show" ? true : args[0] === "hide" ? false : !backend.folder.showHidden
            break
        case "open":
            if (!current.path)
                break
            if (opts.interactive) {
                openOpenWith(current.path, current.mime || "")
            } else {
                // yazi opens the selection, or the cursor's item with --hovered.
                if (opts.hovered !== true)
                    escapeVisual()
                openPaths(opts.hovered === true || backend.folder.selectedCount < 2 ? [current.path] : backend.folder.selectedPaths())
            }
            break
        case "spot": backend.togglePreview(current.path || ""); break
        case "sort": sortBy(args[0] || "", opts); break
        case "linemode":
            if (["none", "size", "mtime", "btime", "permissions", "owner"].includes(args[0] || ""))
                linemodeChosen = args[0]
            else
                notYet(command)
            break
        // yazi's escape, all of it or one of its steps (--search for C-s).
        case "escape":
            if (opts.search)
                pathBar.endSearch()
            else if (opts.find)
                endFind()
            else if (opts.visual)
                escapeVisual()
            else if (opts.select)
                escapeSelect()
            else
                escapeKey()
            break
        case "find": findBar.open(opts.previous === true); findOrigin = currentIndex; break
        case "find_arrow": findArrow(opts.previous === true); break
        case "toggle": toggleMark(); break
        case "toggle_all":
            if (opts.state === "on")
                backend.folder.selectAll()
            else if (opts.state === "off") {
                backend.folder.clearSelection()
                marking = false
            }
            else
                backend.folder.invertSelection()
            break
        // As yazi does: what's selected (or under the cursor) goes on the
        // clipboard, and the selection is let go of.
        case "yank":
            if (!fileKeys || inTrash)
                break
            escapeVisual()
            if (opts.cut)
                fileOps.cut(selectedPaths())
            else
                fileOps.copy(selectedPaths())
            escapeSelect()
            break
        case "unyank": fileOps.unyank(); break
        case "paste": if (fileKeys && !inTrash) fileOps.paste(backend.path, opts.force === true); break
        case "link":
        case "hardlink":
            if (fileKeys && !inTrash)
                linkYanked(command.name === "hardlink", opts.relative === true)
            break
        case "create": if (fileKeys && !inTrash && backend.path.startsWith("/")) openDialog("RenameDialog.qml", d => d.openCreate(backend.path, opts.dir === true)); break
        case "copy": copyText(args[0] || "path"); break
        case "visual_mode": visualMode(opts.unset === true); break
        case "remove":
            if (!fileKeys)
                break
            escapeVisual()
            if (opts.permanently)
                confirmDelete(selectedPaths())
            else
                deleteSelected()
            break
        case "rename":
            // yazi: with files selected, and no --hovered, every selected
            // name is edited at once, in an editor. Two or more: one is as
            // often only where Tiroir left the cursor after an arrival.
            if (fileKeys && !inTrash && backend.path.startsWith("/") && opts.hovered !== true && backend.folder.selectedCount > 1) {
                escapeVisual()
                fileOps.bulkRename(backend.folder.selectedPaths())
            } else if (fileKeys && !inTrash && current.path) {
                openDialog("RenameDialog.qml", d => d.openAt(current, opts.cursor || ""))
            }
            break
        case "bulk_rename":
            if (fileKeys && !inTrash && backend.path.startsWith("/")) {
                escapeVisual()
                fileOps.bulkRename(selectedPaths())
            }
            break
        case "bulk_create":
            if (fileKeys && !inTrash && backend.path.startsWith("/"))
                fileOps.bulkCreate(backend.path)
            break
        case "shell": runShell(args[0] || "", opts); break
        case "filter": pathBar.narrowBy(""); break
        case "plugin":
            // Folio's search, by name in this folder and every one below it,
            // is what yazi's fd plugin does; rg looks inside the files.
            if ((args[0] === "fd" || args[0] === "rg") && backend.path !== "recent:")
                pathBar.search(args[0] === "rg")
            else if (args[0] === "zoxide")
                openDialog("JumpPicker.qml", d => d.open("folders", backend.path))
            else if (args[0] === "fzf" && backend.path.startsWith("/"))
                openDialog("JumpPicker.qml", d => d.open("files", backend.path))
            else if (args[0] === "trash")
                backend.navigate((places.views.find(v => v.icon === "trash") || {}).path || "")
            else
                notYet(command)
            break
        case "help": if (host) host.helpVisible = true; break
        // Work under way goes on after a tab or the window closes.
        case "quit": if (host) host.close(); break
        case "close":
        case "tab_close": if (host) host.closeTab(); break
        case "tab_create":
            if (host)
                host.newTab(opts.current ? "" : args[0] ? args[0].replace(/^~(?=\/|$)/, places.home) : places.home)
            break
        case "tab_switch": if (host) host.switchTab(parseInt(args[0] || "0"), opts.relative === true); break
        case "tab_swap": if (host) host.swapTab(parseInt(args[0] || "0")); break
        case "tab_rename":
            if (opts.interactive)
                openDialog("TabNameDialog.qml", d => d.open(pane))
            else
                tabName = args[0] || ""
            break
        default: notYet(command)
        }
    }
    // How many tiles the grid has across, or 0 in the views made of rows.
    readonly property int gridColumns: viewMode === "grid" && view.item && view.item.columns !== undefined
                                       ? Math.max(1, view.item.columns) : 0
    // yazi's steps: "prev" and "next" wrap around, "top" and "bot", a number
    // of rows, or a percentage of a screenful ("50%" is half of one). In the
    // grid a row is a row of tiles: j and k go up and down, keeping to the
    // column, and stop at the ends rather than wrapping.
    function arrow(step) {
        const v = view.item
        if (!v || v.rowCount === 0)
            return
        const count = v.rowCount
        const from = Math.max(0, v.currentIndex)
        const across = Math.max(1, gridColumns)
        let to
        if (step === "top")
            to = 0
        else if (step === "bot")
            to = count - 1
        else if ((step === "prev" || step === "next") && across === 1)
            to = ((from + (step === "next" ? 1 : -1)) % count + count) % count
        else if (step === "prev" || step === "next")
            to = from + (step === "next" ? across : -across)
        else if (step.endsWith("%"))
            to = from + Math.trunc(parseInt(step) * Math.max(1, Math.round(v.pageRows / across)) / 100) * across
        else
            to = from + (parseInt(step) || 0) * across
        // Down from a row above a shorter last one, the last tile; down from
        // the last row, nowhere.
        if (to > count - 1 && Math.floor(from / across) === Math.floor((count - 1) / across))
            to = from
        to = Math.max(0, Math.min(count - 1, to))
        v.moveCursor(to, keepsMarks())
    }
    // Whether moving the cursor leaves the selection alone: while marking,
    // or with several items selected.
    function keepsMarks() { return marking || backend.folder.selectedCount > 1 }
    // yazi's cursor moves without touching the selection, while Folio's
    // views select what the cursor lands on. Both meet here: with nothing
    // marked, the item the cursor selected is yazi's hovered one, which
    // commands act on. Space (or v) starts marking: the item it's pressed on
    // stays selected (it already was, having the cursor), the next presses
    // add or remove theirs, and moving leaves the marks alone until Escape.
    property bool marking: false
    Connections {
        target: backend
        function onPathChanged() {
            pane.marking = false
            pane.escapeVisual()
            pane.endFind()
            // zoxide learns where the user goes, as yazi's zoxide plugin
            // has it, for Z to offer.
            Jumper.learn(backend.path)
        }
    }
    function toggleMark() {
        const v = view.item
        if (!v || v.currentIndex < 0)
            return
        const onlyCursor = backend.folder.selectedCount === 1 && backend.folder.isSelected(v.currentIndex)
        if (marking || !onlyCursor)
            v.toggleCursor()
        marking = true
    }
    // Escape, in yazi's order: visual mode (keeping what it selected),
    // then a problem the banner says, then a filter or search, then the
    // selection back to the cursor. With nothing left, a file chooser's dialog is cancelled, as
    // Escape does in any dialog.
    function escapeKey() {
        if (visual)
            escapeVisual()
        else if (backend.folder.finding.length > 0)
            endFind()
        else if (backend.message.length > 0)
            backend.dismissMessage()
        else if (pathBar.searching)
            pathBar.endSearch()
        else if (backend.folder.selectedCount > 1 || marking)
            escapeSelect()
        else if (chooser)
            chooser.cancel()
    }
    // yazi's find (/, ?) and find_arrow (n, N): the names that hold what's
    // typed, ignoring case unless it has a capital. The cursor goes to the
    // next one from where it is, round the end, and the rows mark what
    // matched until Escape or another folder.
    property int findOrigin: -1
    readonly property int findCount: {
        const q = backend.folder.finding
        if (!q)
            return 0
        backend.folder.count
        let n = 0
        for (let i = 0; i < backend.folder.count; ++i)
            if (findMatches(backend.folder.get(i).name, q))
                ++n
        return n
    }
    function findMatches(name, q) {
        return q !== q.toLowerCase() ? name.includes(q) : name.toLowerCase().includes(q.toLowerCase())
    }
    // The row of the next match from `from` (itself included when `here`),
    // going up when `backward`, or -1.
    function findFrom(q, from, backward, here) {
        const count = backend.folder.count
        if (!q || count === 0)
            return -1
        const start = Math.max(0, from)
        for (let step = here ? 0 : 1; step <= count; ++step) {
            const row = ((start + (backward ? -step : step)) % count + count) % count
            if (findMatches(backend.folder.get(row).name, q))
                return row
        }
        return -1
    }
    function findTo(row) {
        if (row >= 0 && view.item)
            view.item.moveCursor(row, keepsMarks())
    }
    function findArrow(previous) {
        const q = backend.folder.finding
        if (!q) {
            backend.showNotice(qsTr("Nothing to find again: / looks for a name."))
            return
        }
        const row = findFrom(q, currentIndex, previous, false)
        if (row < 0)
            backend.showNotice(qsTr("No name here holds %1").arg(q))
        findTo(row)
    }
    function endFind() {
        backend.folder.finding = ""
        findOrigin = -1
    }
    function escapeSelect() {
        backend.folder.selectOnly(view.item ? view.item.currentIndex : -1)
        marking = false
    }

    // yazi's visual mode (v, V): from where it starts to the cursor, the
    // rows are selected (or, with V, unselected) on top of what was before,
    // as the cursor moves. Escape keeps the result.
    property string visual: ""
    property int visualStart: -1
    property var visualBefore: []
    function visualMode(unset) {
        const v = view.item
        if (!v || v.currentIndex < 0)
            return
        // The cursor's own row is no mark until Space or v made it one.
        visualBefore = marking || backend.folder.selectedCount > 1 ? backend.folder.selectedPaths() : []
        visualStart = v.currentIndex
        visual = unset ? "unset" : "select"
        marking = true
        applyVisual()
    }
    function applyVisual() {
        if (!visual || !view.item || currentIndex < 0)
            return
        const rows = new Set(visualBefore.map(p => backend.folder.indexOfPath(p)).filter(r => r >= 0))
        for (let r = Math.min(visualStart, currentIndex); r <= Math.max(visualStart, currentIndex); ++r) {
            if (visual === "unset")
                rows.delete(r)
            else
                rows.add(r)
        }
        backend.folder.selectRows(Array.from(rows))
    }
    onCurrentIndexChanged: applyVisual()
    function escapeVisual() {
        visual = ""
        visualBefore = []
    }

    // yazi's link, link --relative and hardlink: links here to what's
    // yanked, copied or cut.
    function linkYanked(hard, relative) {
        const paths = fileOps.clipboardPaths()
        if (paths.length === 0)
            backend.showMessage(qsTr("Nothing is yanked to link to."))
        else
            fileOps.link(paths, backend.path, relative, hard)
    }
    // yazi's copy (c then a letter): the paths, folders, names or names
    // without their extension of what's selected, one a line, as text.
    function copyText(what) {
        escapeVisual()
        const paths = selectedPaths()
        if (paths.length === 0)
            return
        const lines = paths.map(p => {
            const name = p.slice(p.lastIndexOf("/") + 1)
            const dot = fileOps.extensionStart(name, false)
            switch (what) {
            // A local file's url is its path.
            case "dirname":
            case "dirurl":
            case "dirpath": return p.slice(0, Math.max(1, p.lastIndexOf("/")))
            case "filename": return name
            case "name_without_ext": return dot > 0 ? name.slice(0, dot) : name
            default: return p
            }
        })
        fileOps.yank(lines)
    }
    // yazi's `sort`, on the orders Folio keeps: by name (alphabetical or
    // natural, both the language's natural order here), modified time, size
    // or extension, either way round, remembered for the folder as the sort
    // menu's are. Folders first or mixed in is the window's, as in Folio.
    function sortBy(by, opts) {
        const reverse = opts.reverse === true || opts.reverse === "yes" || opts.reverse === "true"
        const modes = {
            alphabetical: ["name", "name-reverse"],
            natural: ["name", "name-reverse"],
            mtime: ["oldest", "modified"],
            size: ["size-reverse", "size"],
            extension: ["extension", "extension-reverse"]
        }
        if (!(by in modes)) {
            notYet({ run: "sort " + by })
            return
        }
        backend.chooseSort(modes[by][reverse ? 1 : 0])
        if ("dir-first" in opts) {
            const first = opts["dir-first"] === true || opts["dir-first"] === "yes" || opts["dir-first"] === "true"
            if (first !== backend.folder.foldersFirst)
                backend.setFoldersFirst(first)
        }
        sortSaid.say(currentSort.glyph, currentSort.tip)
    }
    // A mistake in keymap.toml or yazi.toml is said in the banner, when the
    // pane opens and each time the file is saved with one, so it's never
    // only in the log.
    function sayConfigErrors() {
        const error = KeyMap.error || YaziConfig.error
        if (error)
            backend.showMessage(qsTr("A setting can't be read: %1").arg(error))
    }
    Connections {
        target: KeyMap
        function onChanged() { pane.sayConfigErrors() }
    }
    Connections {
        target: YaziConfig
        function onChanged() { pane.sayConfigErrors() }
    }
    Component.onCompleted: Qt.callLater(sayConfigErrors)
    // yazi's shell: the command in a dialog that shows what it will run, and
    // runs it on Enter (see ShellDialog). Typed (--interactive), or one from
    // a key of the user's own, which is never run without being shown.
    // yazi's open: each file by the user's own [open] rules, one command for
    // all the files a rule gives to the same opener when it takes them all at
    // once, and the desktop's default app for what no rule names. One folder
    // is entered, as ever.
    function openPaths(paths) {
        if (paths.length === 1 && YaziConfig.openersFor(paths[0]).length === 0) {
            backend.open(paths[0])
            return
        }
        const commands = []
        const archives = []
        for (const path of paths) {
            const openers = YaziConfig.openersFor(path)
            if (openers.length === 0) {
                if (fileOps.canExtract([path]))
                    archives.push(path)
                else if (!fileOps.isFolder(path))
                    backend.open(path)
                continue
            }
            const opener = openers[0]
            const same = commands.find(c => c.opener.run === opener.run && c.opener.block === opener.block
                                            && c.opener.orphan === opener.orphan && ShellCommand.spread(opener.run))
            if (same)
                same.files.push(path)
            else
                commands.push({ opener: opener, files: [path] })
        }
        if (archives.length > 0)
            fileOps.extract(archives)
        for (const c of commands)
            fileOps.runCommand(ShellCommand.splat(c.opener.run, [{ selected: c.files, hovered: c.files[0] }], 0, []),
                               backend.path.startsWith("/") ? backend.path : places.home, c.opener.block, c.opener.orphan)
    }
    function shellTabs() {
        const panes = host && host.tabs && host.tabs.length > 0 ? host.tabs : [pane]
        return panes.map(p => ({ selected: p.selectedPaths(), hovered: p.current.path || "" }))
    }
    function runShell(run, opts) {
        if (!fileKeys || (!opts.interactive && run.length === 0))
            return
        if (!backend.path.startsWith("/")) {
            say("code", qsTr("A command runs in a folder: this isn't one."))
            return
        }
        escapeVisual()
        const cwd = typeof opts.cwd === "string" && opts.cwd.length > 0 ? opts.cwd.replace(/^~(?=\/|$)/, places.home) : backend.path
        openDialog("ShellDialog.qml", d => d.open({
            run: run, cursor: opts.cursor, block: opts.block === true, orphan: opts.orphan === true,
            cwd: cwd, tabs: shellTabs(), tab: host ? Math.max(0, host.tabIndex) : 0, yanked: fileOps.clipboardPaths()
        }))
    }
    function notYet(command) {
        sortSaid.say("code", qsTr("%1 isn't in Tiroir yet").arg(command.run))
    }

    // A drive being ejected can't be in use: a pane showing a folder on it
    // goes home, and its preview closes.
    // What an editor changed in a bulk rename or create, said for a yes or no
    // before anything is done. The lines are kept as they are written.
    Connections {
        target: fileOps
        function onBulkAsk(heading, lines, plan) {
            const shown = lines.length > 12 ? lines.slice(0, 12).concat([qsTr("…and %Ln more", "", lines.length - 12)]) : lines
            pane.openConfirm(heading, shown.join("\n"), plan.kind === "rename" ? qsTr("Rename") : qsTr("Create"),
                             () => fileOps.applyBulk(plan))
        }
    }
    Connections {
        target: places
        function onReleasing(root) {
            if (backend.path !== root && !backend.path.startsWith(root + "/"))
                return
            if (backend.previewing)
                backend.togglePreview("")
            backend.navigate(places.home)
        }
    }

    Connections {
        target: backend
        function onPathChanged() {
            if (dialogLoader.item && dialogLoader.item.creating)
                dialogLoader.item.close()
        }
        function onSelectRequested(name) { if (view.item) view.item.select(backend.folder.indexOf(name), false) }
        function onSelectPathRequested(path) {
            const row = backend.folder.indexOfPath(path)
            if (view.item && row >= 0)
                view.item.select(row, false)
        }
        // Followed now, not later as a re-read is: the preview waits for the
        // new item before its next arrow.
        function onStepRequested(direction) { if (view.item) { view.item.stepRow(direction); pane.follow() } }
        function onActivateRequested() { if (pane.host) { pane.host.raise(); pane.host.requestActivate() } }
    }

    Connections {
        target: view.item
        function onContextMenu(item, folder, at) { pane.focusView(); pane.showFileMenu(item, folder, null, at) }
        function onCursorLetGo() { pane.cursorLetGo = true }
        // The cursor's item is remembered as the cursor moves, and once the
        // folder's loaded has placed it. Not when a re-read leaves the cursor
        // on its row while a new file pushes its item down: loaded then puts
        // it back on the item.
        function onCurrentIndexChanged() {
            if (backend.navigating)
                return
            const path = backend.folder.get(view.item.currentIndex).path
            if (path) {
                pane.lastPath = path
                pane.cursorLetGo = false
            }
        }
    }

    // Finished file work selects what it made (the pasted file, the new
    // folder, the new name): right away when the folder already lists it
    // (a long move's folder arrived long before the move was done),
    // otherwise once the folder has re-read.
    // Names sort by the language's alphabet, so a switch lists the folder
    // again.
    Connections {
        target: translator
        function onChanged() { backend.folder.reload() }
    }

    Connections {
        target: fileOps
        // A pinned folder's pin, or a folder hidden from Home, follows it
        // through a rename, and through undoing and redoing one.
        function onRenamed(from, to) { places.renamed(from, to) }
        function onDone(folder, name) {
            // Done inside a folder opened in place (the list's tree): its
            // item is found by its whole path, now or once the folder's
            // been read again.
            if (folder !== backend.path) {
                if (!backend.folder.expandable || !folder.startsWith(backend.path + "/"))
                    return
                const path = folder + "/" + name
                const inside = backend.folder.indexOfPath(path)
                if (inside >= 0 && view.item) {
                    view.item.select(inside, false)
                } else {
                    pane.lastPath = path
                    pane.cursorLetGo = false
                }
                return
            }
            const row = backend.folder.indexOf(name)
            if (row >= 0 && view.item)
                view.item.select(row, false)
            else
                backend.expectSelection(name)
        }
        function onFailed(message) { backend.showMessage(message) }
        function onNotice(notice) { backend.showNotice(notice) }
        // Work asked for takes the last problem's place in the banner: a
        // copy tried again isn't hidden under the one that failed. Only
        // what's asked for does: an extraction's problems stay said while
        // it goes on to place what it did unpack.
        function onAsked() { backend.dismissMessage() }
        function onActivateRequested() { if (pane.host) { pane.host.raise(); pane.host.requestActivate() } }
        // Work done (a folder of home's trashed, say) shows in the sidebar
        // at once, not at its next look in 15 seconds.
        // And the folders shown are counted again: what was put in one
        // isn't a change to this folder, which lists it.
        function onJobFinished() { places.refresh(); backend.folder.recount() }
        // A drive about to be formatted or burned is left first, by every
        // pane, and the sidebar shows it as it is afterwards.
        function onReleasing(root) { places.leave(root) }
        function onDrivesChanged() { places.refresh() }
    }

    Connections {
        target: backend.folder
        // Narrowed, the cursor goes to the first match, for Enter to open it;
        // no longer narrowed, it stays on the item it was on.
        function onNarrowChanged() {
            if (!view.item || backend.folder.path !== pane.loadedPath || backend.folder.query.length > 0)
                return
            pane.cursorLetGo = false
            view.item.select(backend.folder.narrow.length > 0 ? -1 : backend.folder.indexOfPath(pane.lastPath), false)
            const path = backend.folder.get(view.item.currentIndex).path
            if (path)
                pane.lastPath = path
        }
        // A folder arriving selects where we came from (or the first item);
        // the same folder re-read (a remembered listing refreshed, or files
        // changing on disk) keeps what was selected, and the cursor on its
        // item. When that's gone (trashed, or moved away), the cursor stays
        // on its row, so Delete pressed again takes the next item, not the
        // first.
        function onLoaded() {
            if (!view.item)
                return
            const leftBehind = backend.leftBehind()
            const leaveUnselected = backend.leaveUnselected()
            const pending = backend.takeSelection()
            const same = backend.folder.path === pane.loadedPath
            // A new search starts on its first result; ending one keeps the
            // cursor on what it found.
            const newSearch = backend.folder.query.length > 0
                            && backend.folder.query !== pane.loadedQuery
            pane.loadedPath = backend.folder.path
            pane.loadedQuery = backend.folder.query
            const row = backend.folder.indexOfPath(pane.lastPath)
            // A file chooser answering with the folder shown (saving, or
            // picking a folder) arrives with no cursor: one on a subfolder,
            // the first or the one just left, would look chosen, its
            // contents beside it in the columns, while the answer is the
            // folder shown. An item picked to show is still shown.
            const answersHere = !!chooser && chooser.mode !== "open"
            // Going up or back names the folder just left, whether or not it
            // had loaded; anything else pending was picked.
            const arrived = pending ? leftBehind : !same
            if (pending || !same)
                pane.cursorLetGo = false
            if ((answersHere || leaveUnselected) && arrived) {
                backend.folder.selectOnly(-1)
                view.item.letGo()
            } else if (pending)
                view.item.select(backend.folder.indexOf(pending), false)
            else if (!same || newSearch)
                view.item.select(-1, false)
            else if (answersHere && pane.lastPath.length > 0 && row < 0 && backend.folder.selectedCount === 0) {
                backend.folder.selectOnly(-1)
                view.item.letGo()
            } else if (!pane.cursorLetGo)
                view.item.select(row >= 0 ? row : Math.min(view.item.currentIndex, backend.folder.count - 1), true)
            // Remembered here too: put on the row it was already on, the
            // cursor doesn't signal a move, and an item from the folder
            // before would stay remembered.
            pane.lastPath = backend.folder.get(view.item.currentIndex).path || ""
        }
    }

    // Right-click menu is created lazily on first open so cold start and new
    // panes don't compile or instantiate its items ahead of time.
    Loader {
        id: fileMenuLoader
        active: false
        visible: false
        source: "FileMenu.qml"
    }
    Connections {
        target: fileMenuLoader.item
        function onRenameRequested(target) { pane.openRename(target) }
        function onNewFolderRequested(folder) { pane.openNewFolder(folder) }
        function onDeleteRequested(paths) { pane.confirmDelete(paths) }
        function onEmptyTrashRequested() { pane.emptyTrash() }
        function onPinRequested(path) { pane.togglePin(path) }
        function onBurnRequested(path, drive) { pane.confirmBurn(path, drive) }
        function onOpenWithRequested(path, mime) { pane.openOpenWith(path, mime) }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Room for the path bar, which is drawn on top so it can reach over
        // the sidebar.
        Item { Layout.fillWidth: true; implicitHeight: pathBar.implicitHeight }
        // The tabs, once there's more than one.
        Loader {
            Layout.fillWidth: true
            active: !!pane.host && !!pane.host.tabs && pane.host.tabs.length > 1
            visible: active
            sourceComponent: TabStrip { host: pane.host }
        }
        // Slow work of the backend's own (connecting to a server) that ends
        // within a second never flashes the banner. File work is in the
        // task manager and the status line.
        Timer {
            id: slowWork
            interval: 1000
            readonly property string working: backend.busy
            property bool shown: false
            onWorkingChanged: {
                if (!working) {
                    stop()
                    shown = false
                } else if (!shown && !running) {
                    start()
                }
            }
            onTriggered: shown = working.length > 0
        }
        // Problems and slow work are said in the window, not swallowed.
        Rectangle {
            id: statusBanner
            readonly property bool showingWork: backend.busy.length > 0 && bannerText.text === backend.busy
            Layout.fillWidth: true
            implicitHeight: Math.max(Math.round(40 * theme.textScale),
                                     Math.ceil(bannerRow.implicitHeight) + (showingWork ? progressTrack.height + 4 : 4))
            visible: bannerText.text.length > 0
            clip: true
            color: backend.message.length > 0 || backend.folder.error.length > 0 ? Qt.alpha(theme.red, 0.14) : Qt.alpha(theme.accent, 0.10)

            RowLayout {
                id: bannerRow
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 12
                anchors.bottomMargin: statusBanner.showingWork ? progressTrack.height : 0
                TiroirText {
                    id: bannerText
                    Layout.fillWidth: true
                    text: backend.message || backend.folder.error || (slowWork.shown ? slowWork.working : "") || backend.notice
                    color: theme.brightForeground
                    elide: Text.ElideRight
                }
                IconButton {
                    visible: backend.message.length > 0
                    glyph: "close"
                    text: qsTr("Dismiss")
                    onClicked: backend.dismissMessage()
                }
            }

            // The work has no fraction to show: a bar sliding along the
            // bottom edge.
            Item {
                id: progressTrack
                objectName: "progressBar"
                visible: statusBanner.showingWork
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: Math.max(3, Math.round(3 * theme.textScale))
                clip: true

                Rectangle {
                    anchors.fill: parent
                    color: Qt.alpha(theme.foreground, 0.12)
                }
                Rectangle {
                    id: indeterminateFill
                    objectName: "indeterminateFill"
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * 0.28)
                    color: theme.accent
                    property real phase: 0
                    x: LayoutMirroring.enabled
                       ? Math.round(parent.width - (parent.width + width) * phase)
                       : Math.round((parent.width + width) * phase - width)
                    NumberAnimation on phase {
                        running: progressTrack.visible
                        from: 0
                        to: 1
                        duration: 1400
                        loops: Animation.Infinite
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }

        // The trash offers one thing: emptying it.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.max(Math.round(48 * theme.textScale), Math.ceil(emptyTrashButton.implicitHeight) + 12)
            visible: pane.inTrash && backend.folder.count > 0
            color: Qt.alpha(theme.foreground, 0.04)
            PlainButton {
                id: emptyTrashButton
                anchors.centerIn: parent
                text: qsTr("Empty Trash")
                onClicked: pane.emptyTrash()
            }
        }

        Item { implicitHeight: 16 }

        // Columns, list or grid: each takes the folder's model and keeps the
        // pane's one selection. Loaded by URL so unused views aren't compiled
        // at cold start.
        Loader {
            id: view
            enabled: !pane.asking
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: pane.viewMode === "grid" ? 24 : pane.viewMode === "list" ? 20 : 0
            Layout.rightMargin: pane.viewMode === "columns" || pane.viewMode === "trio" ? 0 : 24
            source: pane.viewMode === "list" ? "FolderList.qml"
                  : pane.viewMode === "columns" ? "FolderColumns.qml"
                  : pane.viewMode === "grid" ? "FolderGrid.qml"
                  : "FolderTrio.qml"
            // A new view picks up the selection the old one had.
            onLoaded: {
                if (pane.viewMode === "columns" || pane.viewMode === "trio")
                    item.detailsPane = pane
                item.zoom = Qt.binding(() => pane.zoom)
                if (pane.cursorLetGo)
                    item.letGo()
                else
                    item.select(backend.folder.indexOfPath(pane.lastPath), true)
                // A new tab isn't shown yet: it mustn't take the keyboard.
                if (!pane.modalOpen && !(pane.host && pane.host.chooserTyping)
                    && (pane.active || !pane.host || !pane.host.activePane))
                    item.focusView()
            }

            // Files dropped on empty space land in this folder. The columns
            // take drops on each column themselves, for the folder it shows.
            FolderDrop {
                anchors.fill: parent
                z: -1
                enabled: pane.viewMode !== "columns" && pane.viewMode !== "trio"
                folder: backend.path
                items: view.item
            }

            // Empty-folder / search-empty notice for list and grid (columns show
            // their own per-column placeholders).
            TiroirText {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                elide: Text.ElideRight
                clip: true
                // A search says it's looking until it finds something, or is done.
                readonly property bool searching: backend.folder.loading && backend.folder.query.length > 0
                visible: pane.viewMode !== "columns" && pane.viewMode !== "trio" && backend.folder.count === 0
                      && (!backend.folder.loading || searching) && backend.folder.error.length === 0
                text: searching ? qsTr("Searching…")
                    : backend.folder.query || backend.folder.narrow
                      ? qsTr("Nothing matches “%1”").arg(backend.folder.query || backend.folder.narrow)
                    : plugins.views[backend.path] && plugins.views[backend.path].empty
                      ? plugins.views[backend.path].empty : qsTr("This folder is empty")
                color: theme.secondaryForeground
            }

            // The order just chosen from the keyboard (a sort order, or
            // folders first or not), for a moment, over the files' foot: its
            // icon and its name, as the sort button's tooltip and menu say
            // them. It takes no clicks and moves nothing. The sort menu
            // doesn't need it: what's picked there is in sight.
            Rectangle {
                id: sortSaid
                objectName: "sortSaid"
                property string glyph: ""
                property string text: ""
                function say(glyphName, words) {
                    glyph = glyphName
                    text = words
                    sortSaidFade.stop()
                    opacity = 1
                    sortSaidTimer.restart()
                }
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 24
                // Above the view, which the Loader makes after it: the files'
                // names would show through otherwise.
                z: 1
                clip: true
                // Never wider than the files: in a narrow pane (a split, or
                // large text) the words wrap rather than spill over the
                // sidebar or the pane beside.
                readonly property real room: Math.max(0, parent.width - 24)
                width: Math.min(sortSaidRow.implicitWidth + 32, room)
                height: sortSaidRow.implicitHeight + 18
                radius: theme.radius > 0 ? Math.min(height / 2, Math.round(16 * theme.textScale)) : 0
                // A tooltip's colors, as it says what the sort button's tooltip
                // does, set apart from the files behind it.
                color: theme.tooltipBackground
                border.width: 1
                border.color: Qt.alpha(theme.foreground, 0.16)
                opacity: 0
                visible: opacity > 0
                Row {
                    id: sortSaidRow
                    anchors.centerIn: parent
                    spacing: 10
                    Glyph {
                        id: sortSaidGlyph
                        anchors.verticalCenter: parent.verticalCenter
                        name: sortSaid.glyph
                        color: theme.tooltipForeground
                    }
                    TiroirText {
                        objectName: "sortSaidText"
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(0, sortSaid.room - 32 - sortSaidGlyph.width - sortSaidRow.spacing))
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignLeft
                        text: sortSaid.text
                        color: theme.tooltipForeground
                        size: 14
                    }
                }
                Timer {
                    id: sortSaidTimer
                    interval: 1200
                    onTriggered: sortSaidFade.start()
                }
                NumberAnimation on opacity {
                    id: sortSaidFade
                    objectName: "sortSaidFade"
                    running: false
                    to: 0
                    duration: 250
                }
            }

            // Ctrl+scroll over any view steps its size, as Ctrl+= and Ctrl+- do.
            // Sitting above the loaded view lets it take Ctrl+wheel before
            // nested scrollable columns do, while plain scrolling passes through.
            Item {
                anchors.fill: parent
                z: 1
                WheelHandler {
                    enabled: !pane.modalOpen
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    acceptedModifiers: Qt.ControlModifier
                    // A touchpad sends many small deltas: a step per notch's worth
                    // (120), and nothing for an event that doesn't move up or down.
                    property real pending: 0
                    onWheel: (event) => {
                        // Every whole notch is a step; the rest waits for the next event.
                        pending += event.angleDelta.y
                        while (Math.abs(pending) >= 120) {
                            const step = pending > 0 ? 1 : -1
                            pane.zoomBy(step)
                            pending -= step * 120
                        }
                    }
                }
            }
        }
        // yazi's status line, under the files.
        FindBar {
            id: findBar
            Layout.fillWidth: true
            pane: pane
            onEdited: (text) => {
                backend.folder.finding = text
                pane.findTo(pane.findFrom(text, pane.findOrigin, backward, true))
            }
            onAccepted: (text) => { if (!text) pane.endFind() }
            onCancelled: {
                const origin = pane.findOrigin
                pane.endFind()
                pane.findTo(origin)
            }
        }
        StatusLine {
            Layout.fillWidth: true
            visible: !findBar.visible
            pane: pane
        }
    }

    // Drawn over the window's top bar. It reaches back over the sidebar for
    // the first pane, so the path starts at the window's edge. Mirrored,
    // the sidebar is on the right.
    PathBar {
        id: pathBar
        x: LayoutMirroring.enabled ? 0 : -pane.barLeft
        width: pane.barLeft + pane.width
        onEditDone: pane.focusView()
    }

    // What letting go of the files dragged over a folder would do: copy
    // or move, which Ctrl and Shift choose between.
    Rectangle {
        objectName: "dropHint"
        visible: !!fileOps.dropHint
        z: 10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        // A long folder name is cut short rather than let out of the pane.
        width: Math.max(0, Math.min(dropHintText.implicitWidth + 28, parent.width - 48))
        height: dropHintText.implicitHeight + 14
        radius: Math.min(height / 2, theme.radius)
        color: theme.background
        border.width: 1
        border.color: theme.accent
        TiroirText {
            id: dropHintText
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 28)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            text: fileOps.dropHint || ""
            color: theme.brightForeground
        }
    }

    // The mouse's back and forward thumb buttons move through history, as in
    // a browser. Only those buttons are taken; every other click passes
    // through to what's underneath.
    MouseArea {
        anchors.fill: parent
        enabled: !pane.modalOpen
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onPressed: mouse => mouse.button === Qt.BackButton ? backend.back() : backend.forward()
    }

    // Dialogs are loaded lazily on first use so cold start and new panes skip
    // creating hidden dialog trees. Closing hands the keyboard back via onAskingChanged.
    Loader {
        anchors.fill: parent
        active: backend.mounter.asking
        visible: active
        source: "MountPrompt.qml"
    }

    Loader {
        id: dialogLoader
        anchors.fill: parent
        visible: !!item
    }

    Loader {
        anchors.fill: parent
        active: !!fileOps.clash.name
        visible: active
        source: "ClashDialog.qml"
    }
}
