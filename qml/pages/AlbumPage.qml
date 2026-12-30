// AlbumPage.qml
import QtQuick 2.0
import Sailfish.Silica 1.0
import QtMultimedia 5.6
import Sailfish.Media 1.0
import "widgets"

Page {
    id: albumPage
    property int albumId: -1
    property var albumData: null
    property bool isHeaderCollapsed: false
    property bool isFav: false
    property bool initialized: false
    // The request for the album failed: stop the spinner. - Claude Generated
    property bool loadFailed: false
    // Tidal album review (empty when there is none) - Claude Generated
    property string reviewText: ""

    function showReview() {
        pageStack.push(Qt.resolvedUrl("TextPage.qml"),
                       { heading: albumData ? albumData.title : qsTr("Review"), sourceText: reviewText })
    }
    Timer {
        id: failTimer
        interval: 4000
        onTriggered: if (albumData === null) albumPage.loadFailed = true
    }
    // The UI's height for this orientation, valid from the first frame -
    // pageStack is not sized yet while the page is being built.
    // - Claude Generated
    readonly property real uiHeight: minPlayerPanel.landscape ? Screen.width : Screen.height

    allowedOrientations: Orientation.All

    function saveAlbumAsPlaylist(name, location) {
        var trackIds = []
        if (albumData) {
            for (var i = 0; i < trackList.model.count; i++)
                trackIds.push(String(trackList.model.get(i).trackid))
            applicationWindow.createPlaylistFrom(name, location, trackIds, 0)
        }
    }

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: miniPlayerPanel.reservedRight
        }

        contentHeight: column.height + Theme.paddingLarge
        height: parent.height

        // Überwache das Scrollen des Flickable
        onContentYChanged: {
            if (contentY > Theme.paddingLarge) {
                isHeaderCollapsed = true
            } else {
                isHeaderCollapsed = false
            }
        }

        PullDownMenu {

        MenuItem {
                text: qsTr("Save as playlist…")
                onClicked: {
                    if (albumData) {
                        var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/PlaylistNameDialog.qml"), {
                            dialogTitle: qsTr("Save as playlist"),
                            initialName: albumData.title,
                            askLocation: true,
                            acceptLabel: qsTr("Save")
                        })
                        dialog.accepted.connect(function() {
                            saveAlbumAsPlaylist(dialog.name, dialog.location)
                        })
                    }
                }
                enabled: albumData !== null
            }

            MenuItem {
                text: qsTr("Copy link")
                enabled: albumData !== null
                onClicked: {
                    if (albumData) {
                        Clipboard.text = "https://tidal.com/album/" + albumData.albumid
                        applicationWindow.showInfoNotification("", qsTr("Link copied"))
                    }
                }
            }

        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                id: header
                title: albumData ? albumData.title : qsTr("Album")
            }

            Item {
                id: albumInfoContainer
                width: parent.width
                // In landscape the width is the long edge - cap against the
                // page height so the header does not eat the screen.
                // - Claude Generated
                height: isHeaderCollapsed
                        ? Theme.itemSizeLarge
                        : Math.min(parent.width * 0.4, albumPage.uiHeight * 0.45)
                clip: true

                Behavior on height {
                    NumberAnimation { duration: 200 }
                }

                // Blurred artwork behind the header - Claude Generated
                BlurBackdrop {
                    anchors.fill: parent
                    source: albumData ? albumData.image : ""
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
                        width: isHeaderCollapsed ? parent.height : parent.height * 0.72
                        height: width
                        source: albumData ? albumData.image : ""
                        elevation: isHeaderCollapsed ? 0 : Theme.paddingSmall
                        reflection: isHeaderCollapsed ? 0 : 0.35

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
                               favManager.setAlbumFavoriteInfo(albumId,!isFav)
                            }
                            z:1 // tobe on top of the image
                        }
                    }

                    Column {
                        width: parent.width - coverImage.width - 2 * parent.spacing - Theme.paddingMedium
                        height: parent.height
                        spacing: Theme.paddingSmall
                        anchors.verticalCenter: parent.verticalCenter

                        BackgroundItem {
                            width: parent.width
                            height: artistRow.height + Theme.paddingMedium * 2

                            Rectangle {
                                anchors.fill: parent
                                color: Theme.rgba(Theme.highlightBackgroundColor, parent.pressed ? 0.3 : 0.1)
                                radius: Theme.paddingSmall
                            }

                            Row {
                                id: artistRow
                                anchors.centerIn: parent
                                spacing: Theme.paddingMedium

                                Image {
                                    id: artistIcon
                                    source: "image://theme/icon-m-media-artists"
                                    width: Theme.iconSizeSmall
                                    height: width
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Label {
                                    id: artistName
                                    text: albumData ? albumData.artist : ""
                                    truncationMode: TruncationMode.Fade
                                    color: parent.parent.pressed ? Theme.highlightColor : Theme.primaryColor
                                    font.pixelSize: Theme.fontSizeLarge
                                }
                            }

                            onClicked: {
                                if (albumData && albumData.artistid) {
                                    pageStack.push(Qt.resolvedUrl("ArtistPage.qml"),
                                                  { artistId: albumData.artistid })
                                }
                            }
                        }

                        Label {
                            width: parent.width
                            text: albumData ? Format.formatDuration(albumData.duration, Format.DurationLong) : ""
                            color: Theme.secondaryHighlightColor
                            font.pixelSize: Theme.fontSizeMedium
                        }

                        Label {
                            width: parent.width
                            text: albumData ? qsTr("Released: %1").arg(albumData.year) : ""
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeSmall
                            opacity: isHeaderCollapsed ? 0.0 : 1.0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }

                        Label {
                            width: parent.width
                            text: albumData ? qsTr("%n tracks", "", albumData.num_tracks) : ""
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeSmall
                            opacity: isHeaderCollapsed ? 0.0 : 1.0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                    }
                }
            }
        Row {
            id: albumControlBar
            spacing: Theme.paddingMedium
            anchors {
                left: parent.left
                right: parent.right
                margins: Theme.horizontalPageMargin
            }

            Button {
                width: (albumControlBar.width - albumControlBar.spacing) / 2
                text: qsTr("Play")
                icon.source: "image://theme/icon-m-play"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: albumData !== null
                onClicked: playlistManager.replaceWithAlbum(albumId)
            }

            Button {
                width: (albumControlBar.width - albumControlBar.spacing) / 2
                text: qsTr("Add to queue")
                icon.source: "image://theme/icon-m-add"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: albumData !== null
                onClicked: playlistManager.appendAlbum(albumId)
            }
        }

        // Optional: Füge einen Separator hinzu
        Separator {
            width: parent.width
            color: Theme.primaryColor
            horizontalAlignment: Qt.AlignHCenter
        }

        // Album review: the first lines; the whole text has its own page.
        // - Claude Generated
        Column {
            id: reviewSection
            width: parent.width
            spacing: Theme.paddingSmall
            visible: albumPage.reviewText.length > 0

            SectionHeader {
                text: qsTr("Review")
            }

            Item {
                id: reviewPreview
                readonly property real maxHeight: Math.ceil(Theme.fontSizeSmall * 1.3) * 3
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                height: Math.min(reviewLabel.height, maxHeight)
                clip: true

                WimpText {
                    id: reviewLabel
                    width: reviewPreview.width
                    sourceText: albumPage.reviewText
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                    onTapped: albumPage.showReview()
                }
            }

            Button {
                x: Theme.horizontalPageMargin
                visible: reviewLabel.height > reviewPreview.maxHeight
                text: qsTr("Read more")
                onClicked: albumPage.showReview()
            }
        }

        TrackList {
                id: trackList
                width: parent.width
                height: Math.max(Theme.itemSizeMedium * 4,
                        albumPage.height - y - minPlayerPanel.reservedBottom)
                type: "album"
                albumId: albumPage.albumId
            }
        }

        VerticalScrollDecorator {}
    }

    // Spinner while the album is still being fetched - Claude Generated
    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: albumData === null && !albumPage.loadFailed
    }

    ViewPlaceholder {
        enabled: albumData === null && albumPage.loadFailed
        text: qsTr("Could not load")
    }

    Component.onCompleted: {
        if (albumId > 0) {
            // The review is not part of the cached album entry. - Claude Generated
            tidalApi.getAlbumReview(albumId)
            albumData = cacheManager.getAlbumInfo(albumId)
            if (albumData) {
                initialized = true
                isFav = favManager.isFavorite(albumId)
                return
            }
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Album nicht im Cache gefunden:", albumId)
            initialized = false
        }
    }

    Connections {
        target: favManager

        onUpdateFavorite: {
            if (id === albumId)
                isFav = status
        }
    }
    
    Connections {

        target: tidalApi
        onAlbumReview: {
            if (String(album) === String(albumId)) {
                albumPage.reviewText = text
            }
        }

        onBackendError: {
            // an error may belong to something else: only a page still empty after a moment has failed
            if (albumData === null) failTimer.restart()
        }

        onCacheAlbum: {
            if (initialized) {
                return
            }
            if (albumId === album_info.albumid) {
                albumPage.loadFailed = false
                albumData = cacheManager.getAlbumInfo(albumId)
                if (albumData) {
                    initialized = true
                    isFav = favManager.isFavorite(albumId)
                } else {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("Album nicht im Cache gefunden:", albumId)
                }
            }
        }
    }
}
