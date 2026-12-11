import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The frame Rename, Confirm and the mount prompt share: a card in the
// middle of the pane, titled, holding the dialog's own fields and buttons.
// The pane isn't dimmed behind it, but a click beside the card (the scrim)
// is still the dialog's to answer; one on the card stays there. Tab and Shift+Tab go round the dialog's own fields and
// buttons, never on to the buttons behind it.
FocusScope {
    id: dialog

    property string title
    property int cardWidth: 520
    property color edge: theme.accent
    property alias spacing: column.spacing
    default property alias content: body.data
    property alias actions: actionsFlow.data
    readonly property real actionsWidth: actionsFlow.width

    signal scrimClicked()

    // Qt's Tab goes on through the whole window, so the dialog takes Tab
    // while it has the keyboard and steps through the chain itself, passing
    // over whatever lies outside it.
    Shortcut { sequence: "Tab"; enabled: dialog.activeFocus; onActivated: dialog.step(true) }
    Shortcut { sequence: "Shift+Backtab"; enabled: dialog.activeFocus; onActivated: dialog.step(false) }
    function step(forward) {
        let next = Window.activeFocusItem
        do {
            next = next.nextItemInFocusChain(forward)
        } while (!holds(next))
        next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
        reveal(next)
    }
    function stepButton(by) {
        const buttons = []
        for (let i = 0; i < actionsFlow.children.length; ++i) {
            const child = actionsFlow.children[i]
            if (child.visible && child.enabled)
                buttons.push(child)
        }
        const at = buttons.findIndex(button => button.activeFocus)
        if (at >= 0)
            buttons[Math.max(0, Math.min(buttons.length - 1, at + by))].forceActiveFocus(Qt.TabFocusReason)
    }
    function reveal(item) {
        if (!item || !inContent(item) || flick.contentHeight <= flick.height)
            return
        const top = item.mapToItem(flick.contentItem, 0, 0).y
        const bottom = top + item.height
        if (top < flick.contentY + 12)
            flick.contentY = Math.max(0, top - 12)
        else if (bottom > flick.contentY + flick.height - 12)
            flick.contentY = Math.min(flick.contentHeight - flick.height, bottom - flick.height + 12)
    }
    function revealFocused() {
        const focused = dialog.Window.activeFocusItem
        if (dialog.visible && dialog.inContent(focused))
            dialog.reveal(focused)
    }
    function scheduleReveal() {
        Qt.callLater(revealFocused)
    }
    function inContent(item) {
        for (let i = item; i; i = i.parent)
            if (i === column)
                return true
        return false
    }
    function holds(item) {
        for (let i = item; i; i = i.parent)
            if (i === dialog)
                return true
        return false
    }

    // Reused dialogs always start at the top, then reveal whichever control
    // took focus if the card scrolls.
    onVisibleChanged: {
        if (visible) {
            flick.contentY = 0
            scheduleReveal()
        }
    }
    // Programmatic focus changes (reset(), Return moving to Cancel, etc.)
    // reveal the newly focused control just as Tab does.
    Connections {
        target: dialog.Window.window
        function onActiveFocusItemChanged() {
            if (dialog.visible)
                dialog.scheduleReveal()
        }
    }

    MouseArea { anchors.fill: parent; onClicked: dialog.scrimClicked() }

    Rectangle {
        id: card
        objectName: "dialogCard"
        anchors.centerIn: parent
        width: Math.min(Math.max(0, parent.width - 64), Math.round(dialog.cardWidth * theme.textScale))
        height: Math.min(Math.max(120, parent.height - 32), Math.ceil(column.implicitHeight) + 56)
        color: theme.background
        border.width: 1
        border.color: dialog.edge
        radius: theme.radius
        MouseArea { anchors.fill: parent }

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 1
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: Math.ceil(column.implicitHeight) + 54
            function clampScroll() {
                const maxY = Math.max(0, contentHeight - height)
                if (contentY > maxY)
                    contentY = maxY
            }
            onContentHeightChanged: {
                clampScroll()
                if (dialog.visible)
                    dialog.scheduleReveal()
            }
            onHeightChanged: {
                clampScroll()
                if (dialog.visible)
                    dialog.scheduleReveal()
            }
            ScrollBar.vertical: TiroirScrollBar { }

            ColumnLayout {
                id: column
                x: 27
                y: 27
                width: Math.max(0, flick.width - 54)
                spacing: 16

                // A title can name a file, and a long name wraps rather than
                // running off the card.
                TiroirText {
                    Layout.fillWidth: true
                    text: dialog.title
                    wrapMode: Text.Wrap
                    color: theme.brightForeground
                    size: 16
                    font.weight: Font.DemiBold
                }

                ColumnLayout {
                    id: body
                    Layout.fillWidth: true
                    spacing: column.spacing
                    visible: children.length > 0
                }

                Flow {
                    id: actionsFlow
                    // The arrows, and vim's h j k l, go from button to
                    // button, as Tab does; a button leaves them to the row.
                    Keys.onPressed: (event) => {
                        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier))
                            return
                        const mirrored = Qt.application.layoutDirection === Qt.RightToLeft
                        const back = [mirrored ? Qt.Key_Right : Qt.Key_Left, Qt.Key_Up, Qt.Key_H, Qt.Key_K]
                        const on = [mirrored ? Qt.Key_Left : Qt.Key_Right, Qt.Key_Down, Qt.Key_L, Qt.Key_J]
                        const step = back.includes(event.key) ? -1 : on.includes(event.key) ? 1 : 0
                        if (step === 0)
                            return
                        dialog.stepButton(step)
                        event.accepted = true
                    }
                    Layout.fillWidth: true
                    visible: children.length > 0
                    // Right-aligned while every visible button fits on one line; wraps onto
                    // a second line in narrow panes rather than spilling past the card edge.
                    readonly property real singleLineWidth: {
                        let total = 0, shown = 0
                        for (let i = 0; i < children.length; ++i) {
                            const child = children[i]
                            if (child.visible && child.implicitWidth > 0) {
                                total += child.implicitWidth
                                shown++
                            }
                        }
                        return shown > 0 ? total + (shown - 1) * spacing : 0
                    }
                    Layout.alignment: Qt.AlignRight
                    Layout.maximumWidth: Math.ceil(singleLineWidth)
                    spacing: 10
                }
            }
        }
    }
}
