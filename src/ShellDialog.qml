import QtQuick
import QtQuick.Layouts
import Tiroir 1.0

// yazi's shell (; and :): the command, with the files it will be given
// filled in below it as sh will read it, so that what's run is seen before it
// is. Nothing runs without Enter or the Run button, whether the command was
// typed here or came from a key of the user's own.
TiroirDialog {
    id: dialog

    // What the % of a command stand for (see ShellCommand), the tab in use.
    property var tabs: []
    property int tab: 0
    property var yanked: []
    property string cwd: ""
    // yazi's --block: in a terminal, for what needs a keyboard and a screen.
    property bool terminal: false
    // yazi's --orphan: let go of at once, as no task.
    property bool orphan: false
    readonly property string expanded: ShellCommand.splat(field.text, tabs, tab, yanked)

    title: terminal ? qsTr("Run a command in a terminal") : qsTr("Run a command")
    cardWidth: 640
    visible: false
    onScrimClicked: close()

    function open(settings) {
        tabs = settings.tabs
        tab = settings.tab
        yanked = settings.yanked
        cwd = settings.cwd
        terminal = settings.block
        orphan = settings.orphan
        field.text = settings.run
        visible = true
        field.forceActiveFocus()
        const cursor = settings.cursor
        if (cursor !== undefined && cursor >= 0 && cursor <= field.text.length)
            field.cursorPosition = cursor
        else
            field.cursorPosition = field.text.length
    }
    function close() { visible = false }
    function submit() {
        if (field.text.trim().length === 0)
            return
        fileOps.runCommand(expanded, cwd, terminal, orphan)
        close()
    }

    // On the dialog, so Escape still cancels once Tab has moved the
    // keyboard to a button.
    Keys.onEscapePressed: dialog.close()

    PlainField {
        id: field
        objectName: "shellField"
        Layout.fillWidth: true
        placeholderText: qsTr("A command, with %s for the selected files")
        onAccepted: dialog.submit()
    }
    // Aligned explicitly, so that it's mirrored: a command is read left to
    // right whatever the language.
    TiroirText {
        objectName: "shellExpanded"
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        visible: dialog.expanded !== field.text
        text: qsTr("Runs: %1").arg(dialog.expanded)
        textFormat: Text.PlainText
        color: theme.secondaryForeground
        wrapMode: Text.WrapAnywhere
        maximumLineCount: 6
        elide: Text.ElideRight
        size: 12
    }
    TiroirText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        text: qsTr("In %1").arg(dialog.cwd)
        textFormat: Text.PlainText
        color: theme.secondaryForeground
        elide: Text.ElideMiddle
        size: 12
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Run")
            primary: true
            onClicked: dialog.submit()
        }
    ]
}
