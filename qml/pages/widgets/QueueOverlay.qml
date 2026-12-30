// Claude Generated — the play queue as a layer over whatever page is open.
// It lives in the player layer (harbour-tidalplayer.qml), not in the page
// stack, so the browse position underneath is kept. The player docks to the
// bottom / right edge; its reserved space stays free.
import QtQuick 2.0
import Sailfish.Silica 1.0

import "../../components"

Item {
    id: queueOverlay

    property bool shown: false
    // The list is only built once the queue is opened for the first time.
    property bool _everShown: false

    visible: shown && tidalApi.loginTrue
    anchors.fill: parent
    anchors.bottomMargin: miniPlayerPanel.reservedBottom
    anchors.rightMargin: miniPlayerPanel.reservedRight

    function show() {
        if (!tidalApi.loginTrue)
            return
        _everShown = true
        shown = true
        if (listLoader.item)
            listLoader.item.scrollToCurrent()
    }

    function hide() {
        shown = false
    }

    // The queue button cycles: list, cover flow, back to the page underneath.
    function toggle() {
        var page = pageStack.currentPage
        if (page && String(page).indexOf("QueueCoverFlowPage") === 0) {
            pageStack.pop()
        } else if (shown) {
            showCoverFlow()
        } else {
            show()
        }
    }

    function showCoverFlow() {
        hide()
        pageStack.push(Qt.resolvedUrl("../QueueCoverFlowPage.qml"))
    }

    // The player's home button: back to the start page's tabs, on whichever
    // tab was last used. - Claude Generated
    function goHome() {
        hide()
        var main = applicationWindow.mainPage
        if (main && pageStack.currentPage !== main)
            pageStack.pop(main)
    }

    // Any page change leaves the layer behind: that covers pages pushed from
    // the queue's context menu as well as the player's own buttons.
    Connections {
        target: pageStack
        onCurrentPageChanged: queueOverlay.hide()
    }

    Connections {
        target: tidalApi
        onLoginTrueChanged: if (!tidalApi.loginTrue) queueOverlay.hide()
    }

    // No background of its own: Silica has no page colour, pages sit on the
    // ambience. Hiding the page stack gives the layer that same look.
    // - Claude Generated
    Binding {
        target: pageStack
        property: "opacity"
        value: queueOverlay.visible ? 0 : 1
    }

    // Keep touches that miss the list from falling through to the page below.
    MouseArea {
        anchors.fill: parent
    }

    Loader {
        id: listLoader
        anchors {
            fill: parent
        }
        clip: true
        active: queueOverlay._everShown
        asynchronous: true
        source: "../TrackList.qml"
        onLoaded: {
            item.title = qsTr("Queue")
            item.type = "current"
            if (playlistManager.size > 0)
                playlistManager.generateList()
            item.scrollToCurrent()
        }
    }

    // Moved here from the start page: the queue is no longer a tab.
    AppHint {
        key: "/hints/queue_hold"
        tap: true
        text: qsTr("Press and hold a track for more options")
        trigger: queueOverlay.shown && tidalApi.loginTrue && playlistManager.size > 1
                 && applicationWindow.mainPage && applicationWindow.mainPage.hintsDone
    }
}
