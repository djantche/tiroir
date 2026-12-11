import QtQuick
import Tiroir 1.0
import QtQuick.Layouts
import QtQuick.Effects
import "Format.js" as Format

// One item as a row, for the list and column views: a small picture or
// glyph, the name, and in the list the size and date beside it.
Item {
    id: row

    required property int index
    required property string name
    required property string path
    required property bool isDir
    required property string kind
    required property string mime
    required property string extension
    required property var size
    required property var modified
    required property int itemCount
    required property string icon
    required property bool selected
    required property int depth
    required property bool expanded

    property bool current: false
    // Whether the keyboard's cursor is on this row (yazi's hovered one). It's
    // framed, selected or not: among marked rows, which all share a fill, the
    // frame and a deeper fill are what say where the cursor is.
    property bool cursor: false
    // Cut and not yet pasted: drawn in the colour of a disabled menu entry.
    readonly property bool cut: fileOps.cutCount > 0 && fileOps.isCut(path)
    // Copied and waiting to be pasted (yazi's yanked).
    readonly property bool copied: (fileOps.copiedCount || 0) > 0 && fileOps.isCopied(path)
    // In a column to the left: the folder the next column is showing.
    property bool trail: false
    property bool detailed: false
    // yazi's line mode, in its three columns: what the row shows after the
    // name (size, mtime, btime, permissions, owner or none).
    property string linemode: ""
    // Glyphs only, no pictures: the three columns' side columns, as in yazi,
    // where a picture for every file of the folder above would be work for
    // nothing.
    property bool pictures: true
    // What yazi's find looks for: the part of the name that holds it is
    // marked. Set on the folder's own rows only.
    property string finding: ""
    readonly property int foundAt: {
        if (!finding)
            return -1
        return finding !== finding.toLowerCase() ? name.indexOf(finding) : name.toLowerCase().indexOf(finding.toLowerCase())
    }
    // A search inside files: the line it found, after the name.
    property string foundLine: ""
    // Read only for the modes that need more than the folder's listing.
    readonly property var stat: linemode === "permissions" || linemode === "owner" || linemode === "btime"
                                ? backend.statOf(path) : ({})
    property bool chevron: false
    // In the list, a tree: each level indented, and a folder's arrow opens
    // it in place (or closes it).
    property bool tree: false
    // The pane's size step: the row's height and picture grow with it, the
    // name and details don't, as with the grid's tiles.
    property real zoom: 1
    readonly property int picture: Math.round(20 * zoom * theme.textScale)

    signal clicked(int modifiers)
    signal activated()
    signal toggled()

    implicitHeight: Math.round(32 * zoom * theme.textScale)

    readonly property int metaWidth: Math.round(96 * theme.textScale)
    readonly property int leadingInset: row.tree ? 4 + row.depth * (Math.round(row.picture / 2) + 10) : 14
    readonly property int leadingWidth: leadingInset + (row.tree ? Math.round(18 * theme.textScale) + 4 : 0) + row.picture + 12
    readonly property int minWidthForSize: leadingWidth + 120 + (12 + metaWidth) + 14
    readonly property int minWidthForDate: minWidthForSize + (24 + metaWidth)

    // The name always gets room: in a narrow window the date goes first,
    // then the size. (The icon says what kind a file is; there's no column
    // for it.)
    readonly property bool showDate: detailed && width >= Math.max(Math.round(480 * theme.textScale), minWidthForDate)
    readonly property bool showSize: detailed && width >= Math.max(Math.round(380 * theme.textScale), minWidthForSize)

    readonly property string glyph: Format.itemGlyph(row)

    // A folder row takes files dropped on it, lighting up while they hover.
    readonly property bool dropLit: folderDrop.lit
    // Pointer hover only shows during mouse navigation; the keyboard cursor
    // ring only shows during keyboard navigation.
    readonly property bool pointerHovered: hover.hovered && InputMode.pointer
    readonly property bool showCursor: row.cursor && (InputMode.keyboard
                                       || (row.selected && backend.folder.selectedCount > 1))
    ItemDrop {
        id: folderDrop
        folder: row.isDir ? row.path : ""
        onOpened: row.activated()
    }

    Rectangle {
        objectName: "rowHighlight"
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        radius: Math.min(4, theme.radius)
        border.width: row.dropLit || row.showCursor ? 2 : 0
        border.color: theme.accent
        color: row.showCursor && row.current ? Qt.alpha(theme.accent, 0.34)
             : row.current || row.dropLit ? Qt.alpha(theme.accent, 0.18)
             : row.trail ? Qt.alpha(theme.foreground, 0.08)
             : row.pointerHovered ? Qt.alpha(theme.foreground, 0.05)
             : "transparent"
    }

    // yazi's markers, at the row's leading edge: green for copied, red for
    // cut, as its theme draws them.
    Rectangle {
        objectName: "yankMarker"
        visible: row.cut || row.copied
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: parent.height - 10
        radius: Math.min(1.5, theme.radius)
        color: row.cut ? theme.red : theme.green
    }

    RowLayout {
        anchors.fill: parent
        // Each level is indented by half a picture and 10, which keeps an
        // open folder's arrows under its picture at any size.
        anchors.leftMargin: row.leadingInset
        anchors.rightMargin: 14
        spacing: 12

        // The folder's arrow: pointing on (with the reading direction)
        // while it's closed, down while it's open.
        Item {
            visible: row.tree
            Layout.rightMargin: -8
            implicitWidth: Math.round(18 * theme.textScale)
            implicitHeight: row.implicitHeight
            Glyph {
                visible: row.isDir
                anchors.centerIn: parent
                name: row.LayoutMirroring.enabled ? "back" : "forward"
                size: 12
                rotation: row.expanded ? (row.LayoutMirroring.enabled ? -90 : 90) : 0
                color: arrowHover.hovered && InputMode.pointer ? theme.foreground : theme.secondaryForeground
            }
            HoverHandler { id: arrowHover; enabled: row.isDir }
            TapHandler {
                enabled: row.isDir
                // Before the row's own tap, which would select it instead.
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                onTapped: row.toggled()
            }
        }

        Item {
            objectName: "picture"
            opacity: row.cut ? 0.4 : 1
            implicitWidth: row.picture
            implicitHeight: row.picture
            Image {
                id: thumb
                // Laid out at the picture's own shape, centred in the square,
                // so the mask rounds its corners: a video's frame fills the
                // square, a picture or a page (a PDF's) shows whole.
                readonly property bool crop: row.kind === "video"
                readonly property size natural: implicitWidth > 0 ? Qt.size(implicitWidth, implicitHeight) : Qt.size(1, 1)
                readonly property real fit: Math.min(parent.width / natural.width, parent.height / natural.height)
                width: crop ? parent.width : natural.width * fit
                height: crop ? parent.height : natural.height * fit
                anchors.centerIn: parent
                layer.enabled: theme.radius > 0 && status === Image.Ready
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: rowMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1
                }
                asynchronous: true
                fillMode: crop ? Image.PreserveAspectCrop : Image.Stretch
                // A small picture of any file there's one of, as the tiles
                // have; a text's opening lines would be unreadable this
                // small, and folders and plugins' items keep their glyph.
                source: !row.pictures || row.isDir || row.kind === "item" || backend.readsAsText(row.kind, row.mime)
                        ? "" : Format.thumb(row.path, row.mime, 128, row.modified)
                visible: status === Image.Ready
            }
            Rectangle {
                id: rowMask
                anchors.fill: thumb
                radius: Math.min(4, theme.radius)
                visible: false
                layer.enabled: thumb.layer.enabled
            }
            Glyph {
                anchors.centerIn: parent
                visible: !thumb.visible
                name: row.glyph
                size: Math.round(16 * row.zoom)
                color: row.isDir && !row.cut ? theme.accent : theme.secondaryForeground
            }
        }
        // The name and the date are aligned explicitly, so that they're
        // mirrored: left as they are, they'd follow their own script, and a
        // Latin name would sit at the far end of a right-to-left row.
        TiroirText {
            Layout.fillWidth: true
            Layout.minimumWidth: 120
            horizontalAlignment: Text.AlignLeft
            // Plain text, unless find has a part of it to mark: then the
            // name, escaped, with that part bold and underlined (styled text
            // has no background color, and rich text doesn't elide).
            function escaped(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;") }
            textFormat: row.foundAt >= 0 ? Text.StyledText : Text.PlainText
            text: row.foundAt < 0 ? row.name
                  : escaped(row.name.slice(0, row.foundAt))
                    + "<b><u><font color=\"" + (row.current ? theme.brightForeground : theme.accent) + "\">"
                    + escaped(row.name.slice(row.foundAt, row.foundAt + row.finding.length)) + "</font></u></b>"
                    + escaped(row.name.slice(row.foundAt + row.finding.length))
            color: row.cut ? theme.secondaryForeground : row.current ? theme.accent : theme.foreground
            elide: Text.ElideMiddle
        }
        // The size and date columns grow with the text, so the system's text
        // size doesn't push them into the name.
        TiroirText {
            visible: row.showSize
            Layout.preferredWidth: row.metaWidth
            horizontalAlignment: Text.AlignRight
            text: {
                translator.language // Re-read when the language (and so the default locale) changes.
                return row.kind === "item" ? row.extension : row.isDir ? Format.count(row.itemCount) : Format.size(row.size)
            }
            color: theme.secondaryForeground
            size: 12
            elide: Text.ElideRight
        }
        TiroirText {
            visible: row.showDate
            Layout.preferredWidth: row.metaWidth
            Layout.leftMargin: 12
            horizontalAlignment: Text.AlignLeft
            text: Format.when(row.modified, translator.dateLocale)
            color: theme.secondaryForeground
            size: 12
            elide: Text.ElideRight
        }
        TiroirText {
            objectName: "foundLine"
            visible: row.foundLine.length > 0
            Layout.maximumWidth: Math.round(row.width * 0.45)
            Layout.leftMargin: 12
            horizontalAlignment: Text.AlignLeft
            text: row.foundLine
            color: theme.secondaryForeground
            size: 12
            elide: Text.ElideRight
        }
        TiroirText {
            objectName: "linemode"
            visible: text.length > 0
            Layout.leftMargin: 12
            horizontalAlignment: Text.AlignRight
            text: {
                translator.language // Re-read when the language (and so the default locale) changes.
                switch (row.linemode) {
                case "size": return row.kind === "item" ? row.extension : row.isDir ? Format.count(row.itemCount) : Format.size(row.size)
                case "mtime": return Format.when(row.modified, translator.dateLocale)
                case "btime": return row.stat.born ? Format.when(row.stat.born, translator.dateLocale) : ""
                case "permissions": return row.stat.permissions || ""
                case "owner": return row.stat.owner ? row.stat.owner + ":" + row.stat.group : ""
                default: return ""
                }
            }
            color: theme.secondaryForeground
            size: 12
        }
        // Points to where the next column opens.
        Glyph {
            visible: row.chevron && row.isDir
            name: row.LayoutMirroring.enabled ? "back" : "forward"
            size: 12
            color: theme.secondaryForeground
        }
    }

    // The picture that follows the pointer while dragging; taken ahead of
    // time because a drag can't wait for it.
    property url dragImage
    DragPicture {
        id: dragPicture
        onReady: row.dragImage = url
    }

    HoverHandler {
        id: hover
        onHoveredChanged: if (hovered) dragPicture.capture(row)
    }
    // Given another file by the list, a row still under the pointer stays
    // hovered: its picture is retaken, not kept from the file before.
    ListView.onReused: {
        row.dragImage = ""
        if (hover.hovered)
            dragPicture.capture(row)
    }
    readonly property point tapScenePosition: tap.point.scenePosition
    TapHandler {
        id: tap
        onTapped: row.clicked(tap.point.modifiers)
        onDoubleTapped: if (tap.point.modifiers === Qt.NoModifier) row.activated()
    }

    // Like the tiles: dragged, a row is a file for the sidebar or another
    // app. The window carries the drag (see FileDrag).
    DragHandler {
        target: null
        enabled: row.kind !== "item"
        // Dragging a selected item takes the whole selection along. The list
        // is built as the drag starts, not again on every change of selection.
        // The pointer holds the picture by its icon and name, which are at
        // its right end when mirrored.
        onActiveChanged: if (active && row.Window.window && row.Window.window.drags)
            row.Window.window.drags.startItem(row.path, row.selected, row.dragImage,
                Qt.point(LayoutMirroring.enabled ? row.width : 0, 0), backend.folder)
    }
}
