import QtQuick 2.0
import Sailfish.Silica 1.0
import "widgets"

Page {
    id: page
    allowedOrientations: Orientation.All

    property string playlistId
    property string playlistTitle
    // Artwork for the hero header; empty falls back to a plain PageHeader.
    // - Claude Generated
    property url playlistImage: ""
    property string type                                                                                                                                                                                                                                                                                                                                                                                                                        // or alias ?

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
        }
        contentHeight: flickable.height //trackList.height + Theme.paddingLarge + getBottomOffset()
        height: parent.height + miniPlayerPanel.height + getBottomOffset()

        function getBottomOffset()
        {
            // Everything the player covers; 0 in landscape. - Claude Generated
            return minPlayerPanel.reservedBottom
        }

        PullDownMenu {

            MenuItem {
                text: qsTr("Play all")
                onClicked: {
                    playlistManager.replaceWithMix(playlistId)
                }
            }
        }

        TrackList {
            id: trackList
            width: parent.width
            //height:  parent.height //Theme.itemSizeLarge * 14
            anchors {
                fill: parent
                bottomMargin: flickable.getBottomOffset()
            }
            title: playlistTitle
            type: "mix"
            playlistId: page.playlistId  // Wenn die TrackList einen playlistId Parameter hat
            headerImage: page.playlistImage
            headerSubtitle: qsTr("Mix")
            headerPlayVisible: true
            onHeaderPlayClicked: playlistManager.replaceWithMix(page.playlistId)

        }
    }
}
