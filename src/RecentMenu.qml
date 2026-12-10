import QtQuick

// Actions for the Recents view in the sidebar.
TiroirMenu {
    id: recentMenu

    signal clearRequested()

    function show(near, at) {
        openAt(near, at)
        currentIndex = 0
    }

    TiroirMenuItem {
        text: qsTr("Clear Recents")
        onTriggered: recentMenu.clearRequested()
    }
}
