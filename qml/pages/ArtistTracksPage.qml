// Claude Generated
// All tracks of an artist (paged popular-tracks endpoint, capped at 500).
import QtQuick 2.0
import Sailfish.Silica 1.0
import "widgets"

Page {
    id: page
    allowedOrientations: Orientation.All

    property int artistId: -1
    property string artistTitle: ""
    property string artistImage: ""
    property bool loaded: false

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
        }
        contentHeight: flickable.height
        height: parent.height + miniPlayerPanel.height + getBottomOffset()

        function getBottomOffset()
        {
            // Everything the player covers; 0 in landscape. - Claude Generated
            return minPlayerPanel.reservedBottom
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Play all")
                onClicked: playlistManager.replaceWithArtistAllTracks(page.artistId)
            }
        }

        TrackList {
            id: trackList
            width: parent.width
            anchors {
                fill: parent
                bottomMargin: flickable.getBottomOffset()
            }
            visible: page.loaded
            title: page.artistTitle !== "" ? page.artistTitle : qsTr("All tracks")
            type: "artist_all"
            artistId: page.artistId
            headerImage: page.artistImage
            headerFallbackIcon: "image://theme/icon-m-media-artists"
            headerSubtitle: qsTr("All tracks")
            headerPlayVisible: true
            showMenu: false
            onHeaderPlayClicked: playlistManager.replaceWithArtistAllTracks(page.artistId)
        }
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: !page.loaded
    }

    Connections {
        target: tidalApi
        onArtistAllTracksFinished: {
            if (String(artist) === String(page.artistId))
                page.loaded = true
        }
    }
}
