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

    allowedOrientations: Orientation.All

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: miniPlayerPanel.reservedBottom
        }
        contentHeight: mainColumn.height + Theme.paddingLarge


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

                                WimpText {
                                    id: bioText
                                    onTapped: if (sourceText !== "")
                                        pageStack.push(Qt.resolvedUrl("TextPage.qml"),
                                                       { heading: artistName.text, sourceText: sourceText })
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    color: Theme.secondaryColor
                                    font.pixelSize: Theme.fontSizeSmall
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

            Flow {
                id: artistControlBar
                spacing: Theme.paddingMedium
                // three buttons share one line - Claude Generated
                readonly property real buttonWidth: (width - 2 * spacing) / 3
                anchors {
                    left: parent.left
                    right: parent.right
                    margins: Theme.horizontalPageMargin
                }

                Button {
                    id: playButton
                    text: qsTr("Top tracks")
                    width: artistControlBar.buttonWidth
                    preferredWidth: Theme.buttonWidthExtraSmall   // small font
                    icon.source: "image://theme/icon-m-play"
                    icon.sourceSize: Qt.size(Theme.iconSizeExtraSmall, Theme.iconSizeExtraSmall)
                    enabled: topTracks.model.count > 0
                    onClicked: playlistManager.replaceWithArtistTopTracks(artistId)
                }

                Button {
                    id: playRadioButton
                    text: qsTr("Radio")
                    width: artistControlBar.buttonWidth
                    preferredWidth: Theme.buttonWidthExtraSmall   // small font
                    icon.source: "image://theme/icon-m-play"
                    icon.sourceSize: Qt.size(Theme.iconSizeExtraSmall, Theme.iconSizeExtraSmall)
                    onClicked: playlistManager.replaceWithArtistRadio(artistId)
                }

                // New page with the full paged track list - Claude Generated
                Button {
                    id: allTracksButton
                    text: qsTr("All tracks")
                    width: artistControlBar.buttonWidth
                    preferredWidth: Theme.buttonWidthExtraSmall   // small font
                    icon.source: "image://theme/icon-m-media-songs"
                    icon.sourceSize: Qt.size(Theme.iconSizeExtraSmall, Theme.iconSizeExtraSmall)
                    enabled: artistId > 0
                    onClicked: pageStack.push(Qt.resolvedUrl("ArtistTracksPage.qml"),
                                              { artistId: artistId, artistTitle: artistName.text,
                                                // not the placeholder icon
                                                artistImage: String(coverImage.source).indexOf("image://theme/") === 0
                                                             ? "" : String(coverImage.source) })
                }
            }

            // Add separator
            Separator {
                width: parent.width
                color: Theme.primaryColor
                horizontalAlignment: Qt.AlignHCenter
            }

            SectionHeader {
                text: qsTr("Popular tracks")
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
                    bioText.sourceText = artistData.bio
                } else {
                    // A cached entry may predate the bio (or come from search):
                    // ask Tidal for it, onCacheArtist fills it in later.
                    // - Claude Generated
                    tidalApi.requestArtistInfo(artistId)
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
            if (artistId != artist_info.artistid) {
                return
            }
            artistPage.loadFailed = false
            if (!initialized) {
                if (!artist_info.image) {
                    artist_info.image = "image://theme/icon-m-media-artists"
                }
                header.title = artist_info.name
                artistName.text = artist_info.name
                coverImage.source = artist_info.image
                initialized = true
            }
            // The bio arrives as a second cacheArtist after the basics; take
            // it also when the page was already filled from cache.
            // - Claude Generated
            if (artist_info.bio && bioText.sourceText !== artist_info.bio) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Verarbeite Bio...")
                bioText.sourceText = artist_info.bio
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
