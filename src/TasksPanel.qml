import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Tiroir 1.0

// yazi's task manager (w), over the files: what runs, what waits and what
// failed. It has the keyboard while it's shown, and its keys are the keymap's
// [tasks] layer, which Main.qml's KeyEngine hands to runCommands.
Rectangle {
    id: overlay

    signal dismissed()
    signal helpAsked()

    color: "transparent"

    readonly property var tasks: Tasks.list
    // The row the keys act on, which stays on its task as others come and go.
    property int cursor: 0
    property int cursorId: 0
    // The task shown in full (Enter), or 0.
    property int inspected: 0

    onTasksChanged: {
        const at = tasks.findIndex(task => task.id === cursorId)
        moveTo(at >= 0 ? at : cursor)
    }
    function moveTo(row) {
        cursor = Math.max(0, Math.min(row, tasks.length - 1))
        cursorId = tasks.length > 0 ? tasks[cursor].id : 0
        list.positionViewAtIndex(cursor, ListView.Contain)
    }
    function runCommands(commands) {
        for (const command of commands)
            runCommand(command)
    }
    function runCommand(command) {
        switch (command.name) {
        case "arrow": {
            const step = command.args[0] || "next"
            const count = tasks.length
            if (count === 0)
                break
            const by = step === "prev" ? -1 : step === "next" ? 1 : parseInt(step) || 0
            moveTo(step === "prev" || step === "next" ? (cursor + by + count) % count : cursor + by)
            break
        }
        case "inspect": inspected = inspected === cursorId ? 0 : cursorId; break
        case "cancel": if (cursorId) Tasks.cancel(cursorId); break
        // What's shown in full folds back first.
        case "close":
            if (tasks.some(task => task.id === inspected))
                inspected = 0
            else
                overlay.dismissed()
            break
        case "help": overlay.helpAsked(); break
        }
    }

    // A click beside the panel closes it; the wheel doesn't reach the files.
    MouseArea {
        anchors.fill: parent
        onClicked: overlay.dismissed()
        onWheel: wheel => wheel.accepted = true
    }

    Rectangle {
        objectName: "tasksPanel"
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, Math.round(640 * theme.textScale))
        height: Math.min(parent.height - 48, column.implicitHeight + 24)
        color: theme.background
        border.width: 1
        border.color: theme.accent
        radius: theme.radius

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            TiroirText {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                horizontalAlignment: Text.AlignLeft
                text: qsTr("Tasks")
                color: theme.accent
                font.weight: Font.DemiBold
            }

            TiroirText {
                objectName: "noTasks"
                Layout.fillWidth: true
                Layout.margins: 8
                visible: overlay.tasks.length === 0
                text: qsTr("Nothing is running")
                color: theme.secondaryForeground
            }

            ListView {
                id: list
                objectName: "tasksList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: contentHeight
                visible: count > 0
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: TiroirScrollBar { }
                // By count, so progress updates a row rather than making it anew.
                model: overlay.tasks.length
                delegate: Rectangle {
                    id: row
                    required property int index
                    readonly property var task: overlay.tasks[index] || ({ id: 0, title: "", state: "", status: "", progress: -1, from: [], to: "", errors: [] })
                    readonly property bool current: index === overlay.cursor
                    readonly property bool shownInFull: task.id === overlay.inspected
                    objectName: "taskRow"
                    width: list.width
                    height: body.implicitHeight + 14
                    radius: Math.min(4, theme.radius)
                    color: current ? Qt.alpha(theme.accent, 0.16) : "transparent"

                    MouseArea {
                        anchors.fill: parent
                        onClicked: overlay.moveTo(row.index)
                        onDoubleClicked: overlay.inspected = row.shownInFull ? 0 : row.task.id
                    }

                    ColumnLayout {
                        id: body
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            TiroirText {
                                objectName: "taskTitle"
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: row.task.title
                                color: row.task.state === "failed" ? theme.red : theme.foreground
                                elide: row.shownInFull ? Text.ElideNone : Text.ElideMiddle
                                wrapMode: row.shownInFull ? Text.Wrap : Text.NoWrap
                            }
                            IconButton {
                                glyph: "close"
                                glyphSize: 14
                                focusPolicy: Qt.NoFocus
                                implicitWidth: Math.round(24 * theme.textScale)
                                implicitHeight: Math.round(24 * theme.textScale)
                                text: row.task.state === "failed" ? qsTr("Dismiss") : qsTr("Cancel")
                                onClicked: Tasks.cancel(row.task.id)
                            }
                        }
                        TiroirText {
                            objectName: "taskStatus"
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            visible: text.length > 0 && !(row.shownInFull && row.task.state === "failed")
                            text: row.task.status
                            color: theme.secondaryForeground
                            size: 12
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            id: track
                            Layout.fillWidth: true
                            visible: row.task.state === "running"
                            implicitHeight: Math.max(3, Math.round(3 * theme.textScale))
                            color: Qt.alpha(theme.foreground, 0.12)
                            clip: true
                            Rectangle {
                                objectName: "taskProgress"
                                visible: row.task.progress >= 0
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                width: Math.round(parent.width * Math.max(0, Math.min(1, row.task.progress)))
                                color: theme.accent
                            }
                            // Sliding while there's no fraction to show.
                            Rectangle {
                                id: sliding
                                visible: row.task.progress < 0
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.round(parent.width * 0.28)
                                color: theme.accent
                                property real phase: 0
                                x: Math.round((parent.width + width) * phase - width)
                                NumberAnimation on phase {
                                    running: track.visible && sliding.visible
                                    from: 0
                                    to: 1
                                    duration: 1400
                                    loops: Animation.Infinite
                                    easing.type: Easing.InOutSine
                                }
                            }
                        }
                        // In full: what it works on, where that goes, and
                        // everything that went wrong.
                        Repeater {
                            model: row.shownInFull ? row.task.from.slice(0, 8) : []
                            TiroirText {
                                required property string modelData
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: modelData
                                color: theme.secondaryForeground
                                size: 12
                                elide: Text.ElideMiddle
                            }
                        }
                        TiroirText {
                            visible: row.shownInFull && row.task.from.length > 8
                            text: qsTr("and %Ln more", "", Math.max(0, row.task.from.length - 8))
                            color: theme.secondaryForeground
                            size: 12
                        }
                        TiroirText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            visible: row.shownInFull && row.task.to.length > 0
                            text: qsTr("To %1").arg(row.task.to)
                            color: theme.foreground
                            size: 12
                            wrapMode: Text.Wrap
                        }
                        TiroirText {
                            objectName: "taskErrors"
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            visible: row.shownInFull && row.task.errors.length > 0
                            text: row.task.errors.join("\n")
                            color: theme.red
                            size: 12
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            // The keys, as yazi's [tasks] layer has them.
            TiroirText {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                horizontalAlignment: Text.AlignLeft
                text: "j k   ·   x " + qsTr("Cancel") + "   ·   ⏎ " + qsTr("Details") + "   ·   w " + qsTr("Close")
                color: theme.secondaryForeground
                size: 11
                elide: Text.ElideRight
            }
        }
    }
}
