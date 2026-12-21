import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0

import "widgets"
import "stuff"

Page {
    id: firstPage

    // The effective value will be restricted by ApplicationWindow.allowedOrientations
    allowedOrientations: Orientation.All
    property int currentIndex : 0
    // To enable PullDownMenu, place our content in a SilicaFlickable

    function showPlaylist() {
        swipeView.currentIndex = 2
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

            MenuItem {
                text: applicationWindow.remainingMinutes > 0
                      ? qsTr("Sleep timer: %1 left").arg(qsTr("%1 min").arg(applicationWindow.remainingMinutes))
                      : qsTr("Sleep timer…")
                onClicked: pageStack.push(Qt.resolvedUrl("../dialogs/SleepTimerDialog.qml"))
            }

            MenuItem {
                text: qsTr("Clear queue")
                visible: tidalApi.loginTrue && playlistManager.size > 0
                onClicked: Remorse.popupAction(firstPage, qsTr("Clearing queue"), function() {
                    playlistManager.clearPlayList()
                })
            }

            MenuItem {
                text: qsTr("Queue as cover flow")
                visible: tidalApi.loginTrue
                onClicked: pageStack.push(Qt.resolvedUrl("QueueCoverFlowPage.qml"))
            }

            MenuItem {
                text: qsTr("Lyrics")
                visible: tidalApi.loginTrue && playlistManager.size > 0
                onClicked: pageStack.push(Qt.resolvedUrl("LyricsPage.qml"))
            }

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
    //    PushUpMenu {



    //    }

        TabHeader {
            id: mainPageHeader
            listView: swipeView
            indicatorOnTop: false

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            iconArray: ["image://theme/icon-m-home", "image://theme/icon-m-search", "image://theme/icon-m-music"]
            textArray: [qsTr("Home"), qsTr("Search"), qsTr("Queue")]
        }

        SlideshowView {
                  clip: true
                  id: swipeView
                  itemWidth: width
                  itemHeight: height
                  orientation: Qt.Horizontal

                  function getBottomOffset()
                  {
                      // Landscape: the player sits on the right edge, so it
                      // costs no height here. - Claude Generated
                      if (miniPlayerPanel.landscape) return 0
                      if (miniPlayerPanel.open) return ( 1.2 * miniPlayerPanel.height )
                      return miniPlayerPanel.height * 0.4
                  }

                  anchors.top: mainPageHeader.bottom
                  anchors.topMargin: Theme.paddingLarge
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: getBottomOffset()
                  property var carouselPages: [
                      "Personal.qml",
                      "Search.qml",
                      "TrackList.qml"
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
                    if (index === 2) { // TrackList
                        item.title = ""
                        item.type = "current"
                        if (playlistManager.size > 0) {
                            playlistManager.generateList()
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
}
