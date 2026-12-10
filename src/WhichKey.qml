import QtQuick
import QtQuick.Layouts

// yazi's which-key: after the first key of a longer chord ("g", "c", ","),
// what can follow it and what each does, until the chord is finished or a
// key that goes nowhere lets go of it. It only shows; the KeyEngine has the
// keys.
Rectangle {
    id: which

    required property var engine
    readonly property var candidates: engine ? engine.candidates : []

    visible: candidates.length > 0
    implicitWidth: Math.min(parent ? parent.width - 48 : 640, content.implicitWidth + 32)
    implicitHeight: content.implicitHeight + 24
    color: theme.background
    border.width: 1
    border.color: Qt.alpha(theme.foreground, 0.16)
    radius: theme.radius

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 12
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 8

        TiroirText {
            objectName: "whichPending"
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            text: which.engine ? which.engine.pending + " …" : ""
            color: theme.accent
            size: 12
            font.weight: Font.DemiBold
        }

        GridLayout {
            // Three columns as yazi has them, fewer in a narrow window.
            columns: Math.max(1, Math.min(3, Math.floor(((which.parent ? which.parent.width : 640) - 80) / Math.round(260 * theme.textScale))))
            columnSpacing: 28
            rowSpacing: 4

            Repeater {
                model: which.candidates
                RowLayout {
                    id: candidate
                    required property var modelData
                    spacing: 10
                    TiroirText {
                        objectName: "whichKeys"
                        Layout.minimumWidth: Math.round(28 * theme.textScale)
                        text: candidate.modelData.keys
                        color: theme.accent
                        font.weight: Font.DemiBold
                    }
                    TiroirText {
                        Layout.maximumWidth: Math.round(240 * theme.textScale)
                        horizontalAlignment: Text.AlignLeft
                        // yazi's own descriptions, or the command when there's none.
                        text: candidate.modelData.desc || candidate.modelData.run
                        color: theme.foreground
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
