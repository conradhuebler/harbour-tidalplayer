// SearchResultDelegate.qml
import QtQuick 2.0
import Sailfish.Silica 1.0

ListItem {
    id: delegate
    property var itemData

    // type 1=track, 2=album, 3=artist, 4=playlist - all support the four
    // play actions. Unknown types do not.
    readonly property bool isPlayableType: itemData.type >= 1 && itemData.type <= 4

    contentHeight: Math.max(contentRow.height, Theme.itemSizeMedium) + 2 * Theme.paddingSmall

    Row {
        id: contentRow
        anchors {
            left: parent.left
            right: parent.right
            leftMargin: Theme.horizontalPageMargin
            rightMargin: Theme.horizontalPageMargin
            verticalCenter: parent.verticalCenter
        }
        spacing: Theme.paddingMedium

        Image {
            id: thumbnail
            width: Theme.iconSizeMedium
            height: Theme.iconSizeMedium
            anchors.verticalCenter: parent.verticalCenter
            source: getImageSource(itemData)
            fillMode: Image.PreserveAspectFit
        }

        Column {
            id: textColumn
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - thumbnail.width - durationLabel.width - 2 * parent.spacing

            Label {
                width: parent.width
                text: itemData.name
                color: delegate.highlighted ? Theme.highlightColor : Theme.primaryColor
                truncationMode: TruncationMode.Elide
            }

            Label {
                width: parent.width
                text: getSubText(itemData)
                color: delegate.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                visible: text !== ""
                truncationMode: TruncationMode.Elide
            }
        }

        Label {
            id: durationLabel
            anchors.verticalCenter: parent.verticalCenter
            // Albums and tracks carry a duration; width 0 keeps the column wide otherwise.
            width: text !== "" ? implicitWidth : 0
            horizontalAlignment: Text.AlignRight
            text: (itemData.duration > 0 && (itemData.type === 1 || itemData.type === 2))
                  ? formatDuration(itemData.duration) : ""
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
        }
    }

    // The same actions as everywhere else in the app.
    menu: ContextMenu {
        MenuItem {
            text: qsTr("Play now")
            visible: isPlayableType
            onClicked: dispatchAction("playnow", itemData)
        }
        MenuItem {
            text: qsTr("Play next")
            visible: isPlayableType
            onClicked: dispatchAction("playnext", itemData)
        }
        MenuItem {
            text: qsTr("Add to queue")
            visible: isPlayableType
            onClicked: dispatchAction("append", itemData)
        }
        MenuItem {
            text: qsTr("Replace queue and play")
            visible: isPlayableType
            onClicked: dispatchAction("replace", itemData)
        }

        MenuItem {
            text: qsTr("Add to playlist…")
            visible: itemData.type === 1
            onClicked: pageStack.push(Qt.resolvedUrl("../../dialogs/AddToPlaylistPage.qml"),
                                      { trackIds: [String(itemData.trackid)], trackTitle: itemData.name })
        }

        MenuItem {
            text: qsTr("Lyrics")
            visible: itemData.type === 1
            onClicked: pageStack.push(Qt.resolvedUrl("../LyricsPage.qml"),
                                      { trackId: String(itemData.trackid), titleText: itemData.name,
                                        artistText: itemData.artist })
        }

        MenuItem {
            text: qsTr("Album")
            visible: itemData.type === 1
            onClicked: pageStack.push(Qt.resolvedUrl("../AlbumPage.qml"),
                                      { "albumId": itemData.albumid })
        }

        MenuItem {
            text: qsTr("Artist")
            visible: (itemData.type === 1 || itemData.type === 2) && itemData.artistid !== ""
            onClicked: pageStack.push(Qt.resolvedUrl("../ArtistPage.qml"),
                                      { "artistId": itemData.artistid })
        }
    }

    onClicked: handleItemClick(itemData)

    function getImageSource(item) {
        if (item.image && item.image !== "") return item.image

        switch(item.type) {
            case 1: return "image://theme/icon-m-media-songs"
            case 3: return "image://theme/icon-m-media-artists"
            case 2: return "image://theme/icon-m-media-albums"
            case 4: return "image://theme/icon-m-media-playlists"
            default: return ""
        }
    }

    // Second line of a row: tracks "Artist · Album", albums "Artist",
    // artists "Artist", playlists "Playlist · N tracks".
    function getSubText(item) {
        switch (item.type) {
        case 1:
            if (item.artist && item.album) return qsTr("%1 · %2").arg(item.artist).arg(item.album)
            return item.artist ? item.artist : ""
        case 2:
            return item.artist ? item.artist : qsTr("Album")
        case 3:
            return qsTr("Artist")
        case 4:
            return qsTr("Playlist · %n tracks", "", item.numTracks)
        default:
            return ""
        }
    }

    function formatDuration(duration) {
        return duration > 3599
            ? Format.formatDuration(duration, Formatter.DurationLong)
            : Format.formatDuration(duration, Formatter.DurationShort)
    }

    // Map a search-result item to the (contentType, contentInfo) shape that
    // advancedPlayManager.executeAction expects.
    function dispatchAction(action, item) {
        var contentType, contentInfo
        switch (item.type) {
        case 1: contentType = "track";    contentInfo = {id: item.trackid}; break
        case 2: contentType = "album";    contentInfo = {id: item.albumid}; break
        case 3: contentType = "artist";   contentInfo = {id: item.artistid}; break
        case 4: contentType = "playlist"; contentInfo = {id: item.playlistid}; break
        default: return
        }
        advancedPlayManager.executeAction(contentType, contentInfo, action)
    }

    function handleItemClick(item) {
        switch(item.type) {

            case 1: // Track: a tap plays it, like a row in TrackList
                playlistManager.playTrack(item.trackid)
                break
            case 2: // Album
                pageStack.push(Qt.resolvedUrl("../AlbumPage.qml"),
                {
                    "albumId" :item.albumid
                })

                break
            case 3: // Artist
                pageStack.push(Qt.resolvedUrl("../ArtistPage.qml"),
                {
                    "artistId" :item.artistid
                })
                break
            case 4: // Playlist
                // all but name is undefined
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Playlist", item.playlistid, item.mixid, item.albumid, item.name)
                pageStack.push(Qt.resolvedUrl("../SavedPlaylistPage.qml"),
                {
                    "playlistId" :item.playlistid,
                    "playlistTitle" : item.name,
                    "playlistImage" : item.image ? item.image : ""
                })
                break
        }
    }
}
