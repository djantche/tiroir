import QtQuick
import QtQuick.Layouts

// Asks before something that can't be undone (emptying the trash, deleting
// for good). Enter or yazi's y confirms; n, Escape or a click outside
// cancels. Asked about erasing a whole drive, Enter cancels instead and y
// does nothing, and the button that erases it is red: that one only goes
// ahead when it's chosen.
TiroirDialog {
    id: dialog

    property string message
    property string action
    property var onConfirm: null
    property bool erasing: false

    cardWidth: 480
    edge: theme.red
    visible: false
    onScrimClicked: close()

    function ask(heading, body, button, confirm, erases) {
        title = heading
        message = body
        action = button
        onConfirm = confirm
        erasing = erases === true
        visible = true
        if (erasing)
            cancelButton.forceActiveFocus()
        else
            confirmButton.forceActiveFocus()
    }
    function close() { visible = false; onConfirm = null }
    function accept() {
        const run = onConfirm
        close()
        if (run)
            run()
    }

    Keys.onEscapePressed: dialog.close()
    // yazi's [confirm] keys.
    Keys.onPressed: (event) => {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier))
            return
        if (event.key === Qt.Key_N)
            dialog.close()
        else if (event.key === Qt.Key_Y && !dialog.erasing)
            dialog.accept()
        else
            return
        event.accepted = true
    }

    // Aligned explicitly, so that it's mirrored: a message that starts with
    // a file name would otherwise follow the name's script.
    TiroirText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        text: dialog.message
        color: theme.foreground
        wrapMode: Text.Wrap
    }
    actions: [
        PlainButton {
            id: cancelButton
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            id: confirmButton
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.action
            primary: !dialog.erasing
            destructive: dialog.erasing
            onClicked: dialog.accept()
        }
    ]
}
