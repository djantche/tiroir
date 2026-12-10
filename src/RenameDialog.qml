import QtQuick
import QtQuick.Layouts

// Renaming (F2, r), naming a new folder (Ctrl+Shift+N) and yazi's create
// (a): the name with everything but its extension selected (or the whole
// suggested name for a new folder), so typing replaces it right away, or
// for yazi's keys the cursor where its --cursor puts it. Create makes a
// file, or a folder when the name ends with "/". Enter renames or creates,
// Escape leaves disk and undo history untouched; a clash with an existing
// name is said here, never overwritten.
TiroirDialog {
    id: dialog

    property var item: null
    property string folder: ""
    property string problem: ""
    readonly property bool creating: folder.length > 0
    // yazi's create: a file or, ending with "/" (or always, with --dir), a folder.
    property bool anyKind: false
    property bool dirOnly: false

    title: anyKind ? qsTr("Create") : creating ? qsTr("New Folder") : qsTr("Rename")
    visible: item !== null || creating
    onScrimClicked: close()

    function open(target) { openAt(target, "") }
    // yazi's rename --cursor: "start", "end" or "before_ext" puts the cursor
    // there with nothing selected.
    function openAt(target, cursor) {
        problem = ""
        folder = ""
        anyKind = false
        item = target
        // From the path: in search results the name is the path from where
        // the search started ("sub/x.txt").
        const name = target.path.slice(target.path.lastIndexOf("/") + 1)
        field.text = name
        const dot = fileOps.extensionStart(name, target.isDir)
        field.forceActiveFocus()
        if (cursor === "start")
            field.cursorPosition = 0
        else if (cursor === "end")
            field.cursorPosition = name.length
        else if (cursor === "before_ext")
            field.cursorPosition = dot > 0 ? dot : name.length
        else
            field.select(0, dot > 0 ? dot : name.length)
    }
    function openCreate(where, dir) {
        problem = ""
        item = null
        folder = where
        anyKind = true
        dirOnly = dir === true
        field.text = ""
        field.forceActiveFocus()
    }
    function openNewFolder(where) {
        problem = ""
        item = null
        anyKind = false
        folder = where
        field.text = fileOps.suggestNewFolderName(where)
        field.forceActiveFocus()
        field.selectAll()
    }
    function close() {
        item = null
        folder = ""
        problem = ""
    }
    function submit() {
        const name = field.text.trim()
        const asFolder = !anyKind || dirOnly || name.endsWith("/")
        problem = !creating ? fileOps.rename(item.path, field.text)
                : asFolder ? fileOps.createFolder(folder, name.endsWith("/") ? name.slice(0, -1) : name)
                : fileOps.createFile(folder, name)
        if (problem.length > 0)
            return
        close()
    }

    // On the dialog, not the field, so Escape still cancels after Tab has
    // moved the keyboard to a button.
    Keys.onEscapePressed: dialog.close()

    PlainField {
        id: field
        Layout.fillWidth: true
        placeholderText: dialog.anyKind && !dialog.dirOnly ? qsTr("A name, ending with / for a folder") : ""
        onAccepted: dialog.submit()
    }
    // Aligned explicitly, so that it's mirrored: a problem that starts with
    // a file name would otherwise follow the name's script.
    TiroirText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        visible: dialog.problem.length > 0
        text: dialog.problem
        color: theme.red
        wrapMode: Text.Wrap
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.anyKind ? qsTr("Create") : dialog.creating ? qsTr("New Folder") : qsTr("Rename")
            primary: true
            onClicked: dialog.submit()
        }
    ]
}
