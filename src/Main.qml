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

    // The pane keys, the sidebar and the details go to.
    property var activePane: leftPane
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
        const stops = [sidebar, leftPane]
        const details = []
        if (leftPane.details && leftPane.details.takesKeyboard) {
            stops.push(leftPane.details)
            details.push(leftPane.details)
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

            FolderPane {
                id: leftPane
                barLeft: sidebar.width + 1
                Layout.fillWidth: true
                Layout.fillHeight: true
                focus: true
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
