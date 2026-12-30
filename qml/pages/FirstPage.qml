import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0

import "widgets"
import "stuff"
import "../components"

Page {
    id: firstPage

    // The effective value will be restricted by ApplicationWindow.allowedOrientations
    allowedOrientations: Orientation.All
    property int currentIndex : 0
    // To enable PullDownMenu, place our content in a SilicaFlickable

    property var searchPage: null
    property bool _focusSearchPending: false

    // Select the Search tab and focus its field, once it is loaded (the
    // cover's search action). - Claude Generated
    function showSearch() {
        swipeView.currentIndex = 1
        _focusSearchPending = true
        if (searchPage) {
            searchPage.focusSearch()
            _focusSearchPending = false
        }
    }

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: miniPlayerPanel.reservedRight
        }


        // PullDownMenu and PushUpMenu must be declared in SilicaFlickable, SilicaListView or SilicaGridView
        PullDownMenu {
            // Rare entries on top, the ones used most at the bottom, next to
            // the thumb. - Claude Generated

            MenuItem {
                text: qsTr("Settings")
                onClicked: {
                    // Fold the player down to its strip rather than closing it:
                    // writing `open` drops the binding that ties the panel to
                    // the login state, and it never came back on its own.
                    // Settings puts the previous state back when it is left.
                    // - Claude Generated
                    var previous = miniPlayerPanel.playerState
                    miniPlayerPanel.playerState = 0
                    pageStack.push(Qt.resolvedUrl("Settings.qml"), { restorePlayerState: previous })
                }
            }

            // Clearing the queue is in the queue layer's own menu; the sleep timer and lyrics are in the player.
            // - Claude Generated
            MenuItem {
                text: qsTr("Playlists")
                // device playlists work without Tidal; the page leaves Tidal out until the login is there
                onClicked: pageStack.push(Qt.resolvedUrl("PlaylistsPage.qml"))
            }

            MenuItem {
                text: qsTr("Refresh")
                visible: tidalApi.loginTrue && swipeView.currentIndex === 0
                onClicked: {
                    if (applicationWindow.personalPage)
                        applicationWindow.personalPage.reloadAll()
                }
            }
        }
        TabHeader {
            id: mainPageHeader
            listView: swipeView
            indicatorOnTop: false

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            iconArray: ["image://theme/icon-m-home", "image://theme/icon-m-search"]
            textArray: [qsTr("Home"), qsTr("Search")]
        }

        SlideshowView {
                  clip: true
                  id: swipeView
                  itemWidth: width
                  itemHeight: height
                  orientation: Qt.Horizontal

                  anchors.top: mainPageHeader.bottom
                  anchors.topMargin: Theme.paddingLarge
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: miniPlayerPanel.reservedBottom
                  property var carouselPages: [
                      "Personal.qml",
                      "Search.qml"
                  ]
                  property int initialPage: 0
                  model: carouselPages.length
                  Component.onCompleted: currentIndex = initialPage

                  delegate: Loader {
                      clip: true   // the home cover flow must not draw into the next tab
                      width: swipeView.itemWidth
                      height: swipeView.height
                      asynchronous: true

                      // PERFORMANCE: Only instantiate the visible page at startup
                      // so the home page is ready sooner; once a page has been
                      // loaded it stays alive to prevent content loss. - Claude Generated
                      property bool everLoaded: false
                      active: everLoaded || PathView.isCurrentItem
                      source: swipeView.carouselPages[index]

                    onLoaded: {
                    everLoaded = true
                    if (index === 1) { // Search
                        firstPage.searchPage = item
                        if (firstPage._focusSearchPending) {
                            item.focusSearch()
                            firstPage._focusSearchPending = false
                        }
                    }
                }
                
                // Debug: Log when pages are loaded/unloaded
                onActiveChanged: {
                    if (active) {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("Lazy loading page index:", index, swipeView.carouselPages[index])
                    } else {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("Lazy unloading page index:", index)
                    }
                }
            }
        }
    }

    // Hints in Sailfish's own style (components/AppHint.qml), a few times each:
    // first the pull-down menu, then the sideways swipe. The queue hint lives
    // in QueueOverlay.qml. - Claude Generated
    readonly property bool hintsDone: homePullHint.done && homeSwipeHint.done
    readonly property bool _hintsOk: status === PageStatus.Active && tidalApi.loginTrue

    AppHint {
        id: homePullHint
        key: "/hints/home_pull"
        direction: TouchInteraction.Down
        interactionMode: TouchInteraction.Pull
        invert: true
        text: qsTr("Pull down for settings, playlists and more")
        trigger: firstPage._hintsOk
    }
    AppHint {
        id: homeSwipeHint
        key: "/hints/home_swipe"
        direction: TouchInteraction.Left
        text: qsTr("Swipe sideways to switch between Home and Search")
        trigger: firstPage._hintsOk && homePullHint.done
    }
}
