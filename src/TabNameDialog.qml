import QtQuick
import QtQuick.Layouts

// yazi's tab_rename (t r): what the tab is called in the strip. Left empty,
// it takes its folder's name again.
TiroirDialog {
    id: dialog

    property var pane: null

    title: qsTr("Name this tab")
    cardWidth: 420
    visible: false
    onScrimClicked: close()

    function open(which) {
        pane = which
        field.text = which.tabName
        visible = true
        field.forceActiveFocus()
        field.selectAll()
    }
    function close() { visible = false }
    function submit() {
        pane.tabName = field.text.trim()
        close()
    }

    Keys.onEscapePressed: dialog.close()

    PlainField {
        id: field
        objectName: "tabNameField"
        Layout.fillWidth: true
        placeholderText: qsTr("Left empty, the folder's name")
        onAccepted: dialog.submit()
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Rename")
            primary: true
            onClicked: dialog.submit()
        }
    ]
}
