import QtQuick
import QtQuick.Layouts

// yazi's find (/ and ?), as vim's: a line at the foot of the files, in the
// status line's place, where what's typed moves the cursor to the next name
// that holds it, as it's typed. Enter keeps it for n and N; Escape puts the
// cursor back where it was.
Rectangle {
    id: bar

    required property var pane
    property bool backward: false
    readonly property alias text: field.text
    readonly property bool typing: field.activeFocus

    signal edited(string text)
    signal accepted(string text)
    signal cancelled()

    function open(previous) {
        backward = previous
        field.text = ""
        visible = true
        field.forceActiveFocus()
    }
    function close() {
        visible = false
        pane.focusView()
    }

    visible: false
    implicitHeight: Math.round(26 * theme.textScale)
    color: Qt.alpha(theme.accent, 0.10)

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 6

        TiroirText {
            text: bar.backward ? "?" : "/"
            color: theme.accent
            size: 13
            font.bold: true
        }
        TextInput {
            id: field
            objectName: "findField"
            Layout.fillWidth: true
            font.family: theme.fontFamily
            font.pixelSize: Math.round(13 * theme.textScale)
            color: theme.brightForeground
            selectionColor: theme.accent
            selectedTextColor: theme.accentForeground
            clip: true
            onTextEdited: bar.edited(text)
            Keys.onReturnPressed: { bar.accepted(text); bar.close() }
            Keys.onEnterPressed: { bar.accepted(text); bar.close() }
            Keys.onEscapePressed: { bar.cancelled(); bar.close() }
        }
        TiroirText {
            objectName: "findCount"
            visible: field.text.length > 0
            text: bar.pane.findCount > 0 ? qsTr("%Ln matches", "", bar.pane.findCount) : qsTr("No matches")
            color: bar.pane.findCount > 0 ? theme.secondaryForeground : theme.red
            size: 12
        }
    }
}
