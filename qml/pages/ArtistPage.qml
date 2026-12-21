import QtQuick 2.0
import Sailfish.Silica 1.0
import QtMultimedia 5.6
import Sailfish.Media 1.0
import "widgets"

Page {
    id: artistPage
    property int artistId: -1
    property var artistData: null
    property bool isHeaderCollapsed: false
    property bool isFav: false
    property bool initialized: false
    // The request for the artist failed: stop the spinner. - Claude Generated
    property bool loadFailed: false
    Timer {
        id: failTimer
        interval: 4000
        onTriggered: if (!initialized) artistPage.loadFailed = true
    }
    // The UI's height for this orientation, valid from the first frame -
    // pageStack is not sized yet while the page is being built.
    // - Claude Generated
    readonly property real uiHeight: minPlayerPanel.landscape ? Screen.width : Screen.height

    function processWimpLinks(text) {
        if (!text) return ""
        var parts = text.split("[wimpLink")
        var result = parts[0]
        for (var i = 1; i < parts.length; i++) {
            var part = parts[i]
            try {
                if (part.indexOf('artistId="') >= 0) {
                    var idMatch = part.match(/artistId="(\d+)"/)
                    var textMatch = part.match(/](.*?)\[/)
                    if (idMatch && textMatch) {
                        result += '<a href="artist:' + idMatch[1] + '" style="color: ' + Theme.highlightColor + '">' + textMatch[1] + '</a>'
                        result += part.split("[/wimpLink]")[1] || ""
                    }
                } else if (part.indexOf('albumId="') >= 0) {
                    var idMatch = part.match(/albumId="(\d+)"/)
                    var textMatch = part.match(/](.*?)\[/)
                    if (idMatch && textMatch) {
                        result += '<a href="album:' + idMatch[1] + '" style="color: ' + Theme.highlightColor + '">' + textMatch[1] + '</a>'
                        result += part.split("[/wimpLink]")[1] || ""
                    }
                } else {
                    result += "[wimpLink" + part
                }
            } catch (e) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Fehler beim Verarbeiten eines Links:", e)
                result += "[wimpLink" + part
            }
        }
        return result
    }

    allowedOrientations: Orientation.All

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
        }
        contentHeight: mainColumn.height + Theme.paddingLarge + getBottomOffset()
        height: parent.height + miniPlayerPanel.height + getBottomOffset()

        function getBottomOffset()
        {
            // Landscape: the player sits on the right edge, so it
            // costs no height here. - Claude Generated
            if (minPlayerPanel.landscape) return 0
            if (minPlayerPanel.open) return ( 1.2 * minPlayerPanel.height )
            return minPlayerPanel.height * 0.4
        }


        PullDownMenu {

        MenuItem {
            text: qsTr("Copy link")
            enabled: artistData !== null
            onClicked: {
                if (artistData) {
                    Clipboard.text = "https://tidal.com/artist/" + artistData.artistid
                    applicationWindow.showInfoNotification("", qsTr("Link copied"))
                }
            }
        }

        }

        Column {
            id: mainColumn
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                id: header
                title: qsTr("Artist")
            }

            Item {
                id: artistInfoContainer
                width: parent.width
                // In landscape the width is the long edge - cap against the
                // page height so the header does not eat the screen.
                // - Claude Generated
                height: Math.min(width * 0.4, artistPage.uiHeight * 0.45)
                clip: true

                Behavior on height {
                    NumberAnimation { duration: 200 }
                }

                // Blurred artwork behind the header - Claude Generated
                BlurBackdrop {
                    anchors.fill: parent
                    source: coverImage.source
                    dim: 0.45
                }

                Row {
                    width: parent.width
                    height: parent.height
                    spacing: Theme.paddingMedium
                    x: Theme.paddingMedium

                    CoverArt {
                        id: coverImage
                        // Leave room below the artwork for its reflection.
                        // - Claude Generated
                        width: parent.height * 0.72
                        height: width
                        fallbackIcon: "image://theme/icon-m-media-artists"
                        elevation: Theme.paddingSmall
                        reflection: 0.35

                        IconButton {
                            id: favButton
                            width: Theme.iconSizeMedium
                            height: Theme.iconSizeMedium
                            anchors {
                                top: coverImage.top
                                right: coverImage.right
                                margins: Theme.paddingSmall
                            }
                            icon.source: "image://theme/icon-s-favorite"
                            icon.sourceSize: Qt.size(Theme.iconSizeMedium, Theme.iconSizeMedium)
                            highlighted: isFav
                            onClicked: {
                               favManager.setArtistFavoriteInfo(artistId,!isFav)
                            }
                            z:1 // tobe on top of the image
                        }
                    }

                    Column {
                        width: parent.width - coverImage.width - parent.spacing - Theme.paddingLarge * 2
                        height: parent.height
                        spacing: Theme.paddingSmall
                        y: (parent.height - height) / 2

                        Label {
                            id: artistName
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            color: Theme.highlightColor
                            font.pixelSize: Theme.fontSizeLarge
                        }

                        Item {
                            width: parent.width
                            height: parent.height - artistName.height - parent.spacing
                            clip: true

                            Flickable {
                                id: bioFlickable
                                anchors.fill: parent
                                contentHeight: bioText.height
                                clip: true

                                Label {
                                    id: bioText
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    textFormat: Text.RichText
                                    color: Theme.secondaryColor
                                    font.pixelSize: Theme.fontSizeSmall

                                    onLinkActivated: {
                                        var parts = link.split(":")
                                        if (parts.length === 2) {
                                            if (parts[0] === "artist") {
                                                pageStack.push(Qt.resolvedUrl("ArtistPage.qml"),
                                                             { artistId: parseInt(parts[1]) })
                                            } else if (parts[0] === "album") {
                                                pageStack.push(Qt.resolvedUrl("AlbumPage.qml"),
                                                             { albumId: parseInt(parts[1]) })
                                            }
                                        }
                                    }
                                }
                            }

                            VerticalScrollDecorator {
                                flickable: bioFlickable
                            }
                        }
                    }
                }
            }

            SectionHeader {
                text: qsTr("Albums")
            }

            SilicaListView {
                id: albumsView
                width: parent.width
                // cover + room for a title of up to three lines. - Claude Generated
                readonly property real coverSize: Theme.itemSizeLarge * 2 - 2 * Theme.paddingSmall
                readonly property real nameHeight: Math.ceil(Theme.fontSizeSmall * 1.3) * 3
                height: coverSize + Theme.paddingMedium + nameHeight + 3 * Theme.paddingSmall
                orientation: ListView.Horizontal
                clip: true
                spacing: Theme.paddingMedium

                model: ListModel {}

                delegate: BackgroundItem {
                    width: Theme.itemSizeLarge * 2
                    height: albumsView.height

                    Column {
                        width: parent.width
                        height: parent.height
                        spacing: Theme.paddingMedium
                        x: Theme.paddingSmall
                        y: Theme.paddingSmall

                        CoverArt {
                            width: parent.width - 2 * Theme.paddingSmall
                            height: width
                            source: model.cover
                        }

                        Label {
                            width: parent.width
                            text: model.title
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeSmall
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                        }
                    }

                    onClicked: pageStack.push(Qt.resolvedUrl("AlbumPage.qml"),
                                            { albumId: model.albumId })
                }
            }

            SectionHeader {
                text: qsTr("Popular tracks")
            }

            Flow {
                id: artistControlBar
                spacing: Theme.paddingMedium
                anchors {
                    left: parent.left
                    right: parent.right
                    margins: Theme.horizontalPageMargin
                }

                Button {
                    id: playButton
                    text: qsTr("Top tracks")
                    width: (artistControlBar.width - artistControlBar.spacing) / 2
                    icon.source: "image://theme/icon-m-play"
                    icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                    enabled: topTracks.model.count > 0
                    onClicked: playlistManager.replaceWithArtistTopTracks(artistId)
                }

                Button {
                    id: playRadioButton
                    text: qsTr("Radio")
                    width: (artistControlBar.width - artistControlBar.spacing) / 2
                    icon.source: "image://theme/icon-m-play"
                    icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                    onClicked: playlistManager.replaceWithArtistRadio(artistId)
                }
            }

            // Add separator
            Separator {
                width: parent.width
                color: Theme.primaryColor
                horizontalAlignment: Qt.AlignHCenter
            }

            TrackList {
                id: topTracks
                width: parent.width
                height: Theme.itemSizeLarge * 6
                type: "tracklist"
            }

            SectionHeader {
                id: similarArtistsSection
                text: qsTr("Similar artists")
            }

            SilicaListView {
                id: simartistView
                width: parent.width
                // cover + room for a name of up to three lines. - Claude Generated
                readonly property real coverSize: Theme.itemSizeLarge * 2 - 2 * Theme.paddingSmall
                readonly property real nameHeight: Math.ceil(Theme.fontSizeSmall * 1.3) * 3
                height: coverSize + Theme.paddingMedium + nameHeight + 3 * Theme.paddingSmall
                orientation: ListView.Horizontal
                clip: true
                spacing: Theme.paddingMedium

                model: ListModel {}

                delegate: BackgroundItem {
                    width: Theme.itemSizeLarge * 2
                    height: simartistView.height

                    Column {
                        width: parent.width
                        height: parent.height
                        spacing: Theme.paddingMedium
                        x: Theme.paddingSmall
                        y: Theme.paddingSmall

                        CoverArt {
                            width: parent.width - 2 * Theme.paddingSmall
                            height: width
                            source: model.cover
                        }

                        Label {
                            width: parent.width
                            text: model.name
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeSmall
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                        }
                    }

                    onClicked: pageStack.push(Qt.resolvedUrl("ArtistPage.qml"),
                                            { artistId: model.artistid })
                }
            }
        }

        VerticalScrollDecorator {}

        onContentYChanged: {
            if (contentY > Theme.paddingLarge) {
                isHeaderCollapsed = true
            } else {
                isHeaderCollapsed = false
            }
        }
    }

    Component.onCompleted: {
        if (artistId > 0) {

            isFav = favManager.isFavorite(artistId)

            tidalApi.getAlbumsofArtist(artistId)
            tidalApi.getTopTracksofArtist(artistId)
            tidalApi.getSimiliarArtist(artistId)
            //todo: tidalApi.getArtistRadio(artistId)

            artistData = cacheManager.getArtistInfo(artistId)
            if (artistData) {
                if (!artistData.image) {
                    artistData.image = "image://theme/icon-m-media-artists"
                }
                header.title = artistData.name
                artistName.text = artistData.name
                coverImage.source = artistData.image
                if (artistData.bio) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("Verarbeite Bio...")
                    var processedBio = processWimpLinks(artistData.bio)
                    bioText.text = processedBio
                }
                initialized = true
                return
            }
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Artist nicht im Cache gefunden:", artistId)
        }
    }

    // Spinner while the artist is still being fetched - Claude Generated
    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: !initialized && !artistPage.loadFailed
    }

    ViewPlaceholder {
        enabled: !initialized && artistPage.loadFailed
        text: qsTr("Could not load")
    }

    Connections {
        target: favManager

        onUpdateFavorite: {
            if (id === artistId)
                isFav = status
        }
    }

    Connections {
        target: tidalApi

        onBackendError: {
            // an error may belong to something else: only a page still empty after a moment has failed
            if (!initialized) failTimer.restart()
        }

        onCacheArtist: {
            if (initialized) {
                return
            }
            if (artistId == artist_info.artistid) {
                artistPage.loadFailed = false
                if (!artist_info.image) {
                    artist_info.image = "image://theme/icon-m-media-artists"
                }
                header.title = artist_info.name
                artistName.text = artist_info.name
                coverImage.source = artist_info.image
                if (artist_info.bio) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("Verarbeite Bio...")
                    var processedBio = processWimpLinks(artist_info.bio)
                    bioText.text = processedBio
                }
                initialized = true
            }
        }

        onTrackAdded: {
            topTracks
            .addTrack(title, artist, album, id, duration)
        }

        onAlbumofArtist: {
            albumsView.model.append({
                title: album_info.title,
                cover: album_info.image,
                albumId: album_info.albumid
            })
        }

        onSimilarArtist: {
            if (artist_info === undefined) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("artist_info is undefined. skip append to model")
                return
            }
            simartistView.model.append({
                name: artist_info.name,
                cover: artist_info.image,
                artistid: artist_info.artistid
            })
        }

        onNoSimilarArtists: {
            similarArtistsSection.visible = false
            simartistView.visible = false
        }
    }
}
