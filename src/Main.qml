import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtCore
import Tiroir 1.0

// The window: one bar across the top, under it the sidebar and the folder
// pane. The pane's path sits in the bar above its files.
ApplicationWindow {
    id: win
    // A file chooser's window is a dialog, the size of GTK's.
    width: chooser ? 875 : 1280
    height: chooser ? 600 : 800
    minimumWidth: 720
    minimumHeight: 460
    visible: true
    // The backend's title (Home, Trash) is translated in C++, which
    // retranslating QML doesn't redo, so the language is read here too.
    title: {
        translator.language
        if (chooser && chooser.title.length > 0)
            return chooser.title
        return activePane && activePane.paneBackend.title.length > 0 ? activePane.paneBackend.title : "Tiroir"
    }
    color: theme.background

    // Rows and tiles start their drags through this.
    readonly property alias drags: drags
    FileDrag { id: drags }

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.foreground: theme.foreground
    Material.background: theme.background
    Material.roundedScale: theme.radius

    // Right-to-left languages mirror the window, its menus and tooltips
    // included: they live in the window's overlay, outside its other items.
    // The Translator sets the application's layout direction.
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    // Hyprland sizes a new window only once it's on screen: the first frames
    // are drawn at the size asked for above (or the compositor's first
    // guess), then the real size arrives and everything moves. The contents
    // stay hidden until that size is in, or until it's clear none is coming,
    // so they first appear where they'll stay. Until then they take no
    // clicks or keys either, so nothing acts on files no one can see yet.
    property bool settled: false
    onSettledChanged: activePane.focusView()
    property bool drawn: false
    onFrameSwapped: if (!drawn) { drawn = true; settleTimer.start() }
    onWidthChanged: if (drawn) settled = true
    onHeightChanged: if (drawn) settled = true
    Timer { id: settleTimer; interval: 150; onTriggered: win.settled = true }

    property bool helpVisible: false
    // The shortcuts take the keyboard while they're shown, and give it back
    // to the files.
    onHelpVisibleChanged: {
        if (helpVisible) {
            if (help.item)
                help.item.forceActiveFocus()
        } else {
            returnKeyboard()
        }
    }
    // yazi's task manager (w), which has the keyboard while it's shown too.
    property bool tasksVisible: false
    onTasksVisibleChanged: returnKeyboard()
    // To what's on top: the task manager, or else the files.
    function returnKeyboard() {
        if (tasksVisible && taskManager.item)
            taskManager.item.forceActiveFocus()
        else
            activePane.focusView()
    }
    // yazi's three columns on a first launch; after that, whichever view
    // was used last.
    property string viewMode: "trio"
    property real zoom: 1

    // The pane keys, the sidebar and the details go to: the tab shown.
    property var activePane: firstTab.item as FolderPane
    // yazi's tabs, in order: each a pane with its own folder, history,
    // selection, view and file work. The first is the window's own, on the
    // window's backend; the others are made by `windows`.
    property var tabs: firstTab.item ? [firstTab.item as FolderPane] : []
    readonly property int tabIndex: tabs.indexOf(activePane)
    readonly property int maxTabs: 9
    function showTab(pane) {
        if (!pane || pane === activePane)
            return
        // The preview follows the tab it was opened from.
        if (activePane && activePane.paneBackend.previewing)
            activePane.paneBackend.togglePreview("")
        activePane = pane
        // A tab waiting on an answer gives the keyboard back to its dialog.
        if (pane.asking)
            pane.forceActiveFocus()
        else
            pane.focusView()
    }
    // yazi's tab_create: a tab beside this one, on `path`, or, without one,
    // on this folder with the cursor on the same item.
    function newTab(path) {
        const from = activePane
        if (chooser) {
            from.say("code", qsTr("A file dialog has no tabs."))
            return
        }
        if (tabs.length >= maxTabs) {
            from.say("code", qsTr("No more than %1 tabs at once.").arg(maxTabs))
            return
        }
        // Each tab has its own view from here on.
        from.keepView()
        const pane = windows.newTab(win, paneArea)
        if (!pane)
            return
        pane.anchors.fill = paneArea
        pane.barLeft = Qt.binding(() => sidebar.width + 1)
        pane.visible = Qt.binding(() => win.activePane === pane)
        pane.viewMode = from.viewMode
        pane.linemodeChosen = from.linemodeChosen
        pane.paneBackend.folder.showHidden = from.paneBackend.folder.showHidden
        const next = tabs.slice()
        next.splice(tabIndex + 1, 0, pane)
        tabs = next
        const at = from.current.path
        const here = from.paneBackend.path
        showTab(pane)
        if (path)
            pane.paneBackend.navigate(path)
        else if (at && here.startsWith("/") && from.current.kind !== "item")
            pane.paneBackend.showItem(at)
        else
            pane.paneBackend.navigate(here)
    }
    // Closes a tab (the one shown, unless told); the last one closes the
    // window. Work under way in it goes on.
    function closeTab(pane) {
        const gone = pane || activePane
        if (tabs.length < 2) {
            close()
            return
        }
        const i = tabs.indexOf(gone)
        const rest = tabs.filter(p => p !== gone)
        if (gone === activePane)
            showTab(rest[Math.min(i, rest.length - 1)])
        tabs = rest
        if (gone === firstTab.item)
            firstTab.active = false
        else
            windows.closeTab(win, gone)
    }
    // yazi's tab_switch: the tab numbered from 0, or `by` tabs round.
    function switchTab(step, relative) {
        const n = tabs.length
        const i = relative ? ((tabIndex + step) % n + n) % n : step
        if (i >= 0 && i < n)
            showTab(tabs[i])
    }
    // yazi's tab_swap: this tab trades places with the one `by` away,
    // stopping at the ends.
    function swapTab(by) {
        const i = tabIndex
        const to = Math.max(0, Math.min(tabs.length - 1, i + by))
        if (to === i)
            return
        const next = tabs.slice()
        next[i] = tabs[to]
        next[to] = tabs[i]
        tabs = next
    }
    // Exposed separately from `typing` so FolderPane can read chooser state
    // without a circular binding back through `activePane.typing`.
    readonly property bool chooserTyping: !!chooserBar.item && chooserBar.item.typing
    readonly property bool chooserAsking: !!chooserBar.item && chooserBar.item.asking
    // Whether keys are going into a text field. The pane can go before the
    // window does when it closes, leaving activePane null.
    readonly property bool typing: (!!activePane && activePane.typing) || chooserTyping

    // The process works in the folder the window used last shows, for
    // Omarchy's terminal key to open there.
    onActiveChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()
    onActivePaneChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()

    // Remembers the view between launches (~/.config/tiroir/tiroir.conf).
    // Saved as `view`, not Folio's `viewMode`, so a tiroir.conf from before
    // the three columns existed starts with them too.
    Settings {
        property alias view: win.viewMode
        property alias zoom: win.zoom
    }

    // yazi's keys (see KeyEngine): while the files have the keyboard, a key
    // the keymap binds runs its commands ahead of every Shortcut here. The
    // arrows, Home, End and the page keys, which aren't vim's, stay with
    // Folio's views, whose grid moves in two directions.
    KeyEngine {
        id: keyEngine
        window: win
        // The task manager reads the keymap's [tasks] layer, all of it; a
        // dialog that comes up over it takes the keys.
        layer: win.tasksVisible ? "tasks" : "mgr"
        enabled: !!win.activePane && !win.helpVisible
                 && (win.tasksVisible ? !win.activePane.asking : win.activePane.keys)
        passThrough: win.tasksVisible ? [] : ["<Up>", "<Down>", "<Left>", "<Right>", "<Home>", "<End>",
                                              "<PageUp>", "<PageDown>", "<S-PageUp>", "<S-PageDown>"]
        onTriggered: commands => {
            if (win.tasksVisible && taskManager.item)
                taskManager.item.runCommands(commands)
            else if (win.activePane)
                win.activePane.runCommands(commands)
        }
    }
    readonly property alias keyEngine: keyEngine

    Shortcut { sequences: ["?", "F1"]; enabled: !win.typing || win.helpVisible; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Escape"; enabled: win.helpVisible; onActivated: win.helpVisible = false }
    // F6 moves the keyboard: sidebar, the pane and its details column
    // (while there's an app to pick there), and around. Shift+F6 goes back.
    // Tab does the same everywhere but over the files, where it's yazi's
    // preview (spot).
    Shortcut { sequences: ["F6", "Tab"]; enabled: !win.typing; onActivated: win.moveKeyboard(1) }
    // vim's way between panes: Ctrl+H to the sidebar on the left, Ctrl+L
    // back to the files on the right (the other way round when mirrored,
    // where the sidebar is on the right).
    Shortcut {
        sequence: "Ctrl+H"
        enabled: !win.typing && !win.tasksVisible
        onActivated: Qt.application.layoutDirection === Qt.RightToLeft ? win.activePane.focusView() : sidebar.focusSidebar()
    }
    Shortcut {
        sequence: "Ctrl+L"
        enabled: !win.typing && !win.tasksVisible
        onActivated: Qt.application.layoutDirection === Qt.RightToLeft ? sidebar.focusSidebar() : win.activePane.focusView()
    }
    Shortcut { sequences: ["Shift+F6", "Shift+Backtab"]; enabled: !win.typing; onActivated: win.moveKeyboard(-1) }
    function moveKeyboard(step) {
        // A file chooser's bar is the last stop: its name, or its answer.
        const bar = chooserBar.item
        // The pane, then its details.
        const stops = [sidebar, activePane]
        const details = []
        if (activePane.details && activePane.details.takesKeyboard) {
            stops.push(activePane.details)
            details.push(activePane.details)
        }
        if (bar)
            stops.push(bar)
        const here = sidebar.activeFocus ? sidebar : details.find(d => d.hasKeyboard)
                     ?? (bar && bar.hasKeyboard ? bar : activePane)
        const next = stops[(stops.indexOf(here) + step + stops.length) % stops.length]
        if (next === sidebar)
            sidebar.focusSidebar()
        else if (details.includes(next))
            next.focusKeyboard()
        else if (next === bar)
            bar.focusKeyboard()
        else
            next.focusView()
    }

    Item {
        anchors.fill: parent
        enabled: win.settled
        opacity: win.settled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
        // A file chooser cancels on Escape that nothing inside wanted.
        Keys.enabled: !!chooser
        Keys.onEscapePressed: chooser.cancel()

        // The bar across the top; the panes' path bars draw over it.
        readonly property int barHeight: Math.round(60 * theme.textScale)
        Rectangle {
            width: parent.width
            height: parent.barHeight
            color: theme.background
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.12) }
        }

        RowLayout {
            anchors.fill: parent
            anchors.bottomMargin: chooserBar.item ? chooserBar.item.barHeight : 0
            spacing: 0

            Sidebar {
                id: sidebar
                pane: win.activePane
                Layout.topMargin: parent.parent.barHeight
                Layout.preferredWidth: Math.round(190 * theme.textScale)
                Layout.fillHeight: true
            }
            Rectangle { Layout.topMargin: parent.parent.barHeight; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }

            // The tabs' panes, one on top of the other; only the one shown
            // is visible.
            Item {
                id: paneArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                // The first tab, in a Loader so that it can be closed too.
                Loader {
                    id: firstTab
                    anchors.fill: parent
                    focus: true
                    sourceComponent: FolderPane {
                        id: first
                        barLeft: sidebar.width + 1
                        visible: win.activePane === first
                        focus: true
                    }
                }
            }
        }

        WhichKey {
            objectName: "whichKey"
            engine: keyEngine
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24 + (chooserBar.item ? chooserBar.item.barHeight : 0)
            width: implicitWidth
            height: implicitHeight
        }

        Loader {
            id: chooserBar
            anchors.fill: parent
            active: !!chooser
            sourceComponent: ChooserBar { pane: win.activePane }
        }

        Loader {
            id: taskManager
            anchors.fill: parent
            active: win.tasksVisible
            visible: active
            source: "TasksPanel.qml"
            onLoaded: item.forceActiveFocus()
        }
        Connections {
            target: taskManager.item
            function onDismissed() { win.tasksVisible = false }
            function onHelpAsked() { win.helpVisible = true }
        }

        Loader {
            id: help
            anchors.fill: parent
            active: win.helpVisible
            visible: active
            source: "HelpOverlay.qml"
            onLoaded: item.forceActiveFocus()
        }
        Connections {
            target: help.item
            function onDismissed() { win.helpVisible = false }
        }
    }
}
