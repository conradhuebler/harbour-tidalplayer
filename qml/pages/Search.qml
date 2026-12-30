import QtQuick 2.0
import Sailfish.Silica 1.0
import "widgets"
import "stuff"

Item {
    id: searchPage

    // Called by the cover's search action. - Claude Generated
    function focusSearch() {
        if (tidalApi.loginTrue)
            searchField.forceActiveFocus()
    }

    // Konstanten
    readonly property int typeTrack: 1
    readonly property int typeAlbum: 2
    readonly property int typeArtist: 3
    readonly property int typePlaylist: 4

    // Results arrive in several signals; they are collected here and the
    // visible model is rebuilt (grouped by type, filtered by the switches).
    // - Claude Generated
    property var allResults: []
    property bool searched: false
    property string lastQuery: ""

    // Result filters (the switches live in the list header, which cannot be
    // reached by id from here).
    property bool filterAlbums: true
    property bool filterArtists: true
    property bool filterTracks: true
    property bool filterPlaylists: true
    onFilterAlbumsChanged: { tidalApi.albums = filterAlbums; rebuildTimer.restart() }
    onFilterArtistsChanged: { tidalApi.artists = filterArtists; rebuildTimer.restart() }
    onFilterTracksChanged: { tidalApi.tracks = filterTracks; rebuildTimer.restart() }
    onFilterPlaylistsChanged: rebuildTimer.restart()

    function startSearch(text) {
        allResults = []
        rebuildModel()
        lastQuery = text
        searched = true
        settleTimer.restart()
        tidalApi.genericSearch(text)
    }

    function addResult(item) {
        allResults.push(item)
        rebuildTimer.restart()
    }

    function typeEnabled(type) {
        switch (type) {
        case typeTrack:    return filterTracks
        case typeAlbum:    return filterAlbums
        case typeArtist:   return filterArtists
        case typePlaylist: return filterPlaylists
        default:           return false
        }
    }

    // Sections in a fixed order: tracks, albums, artists, playlists.
    function rebuildModel() {
        listModel.clear()
        var order = [typeTrack, typeAlbum, typeArtist, typePlaylist]
        for (var o = 0; o < order.length; o++) {
            if (!typeEnabled(order[o])) continue
            for (var i = 0; i < allResults.length; i++) {
                if (allResults[i].type === order[o])
                    listModel.append(allResults[i])
            }
        }
    }

    Timer {
        id: rebuildTimer
        interval: 50
        repeat: false
        onTriggered: searchPage.rebuildModel()
    }

    // The "no results" text must not flash up before the answer had a chance to arrive.
    Timer {
        id: settleTimer
        interval: 700
        repeat: false
    }

    SilicaListView {
        id: resultView
        anchors.fill: parent
        clip: true
        cacheBuffer: height * 3        // Search results might be longer, cache more
        model: ListModel { id: listModel }

        header: Column {
            id: header
            width: resultView.width
            spacing: Theme.paddingSmall

            SearchField {
                id: searchField
                width: parent.width
                placeholderText: tidalApi.loginTrue ? qsTr("Search Tidal") : qsTr("Log in to search")
                labelVisible: false
                text: ""
                enabled: tidalApi.loginTrue

                EnterKey.enabled: text.length > 0
                EnterKey.iconSource: "image://theme/icon-m-search"
                EnterKey.onClicked: {
                    searchPage.startSearch(text)
                    focus = false
                }
            }

            Row {
                spacing: Theme.paddingMedium
                anchors {
                    left: parent.left
                    right: parent.right
                    margins: Theme.horizontalPageMargin
                }

                SearchFilterSwitch {
                    id: searchAlbum
                    icon: "image://theme/icon-m-media-albums"
                    checked: searchPage.filterAlbums
                    automaticCheck: false
                    onClicked: searchPage.filterAlbums = !searchPage.filterAlbums
                }

                SearchFilterSwitch {
                    id: searchArtists
                    icon: "image://theme/icon-m-media-artists"
                    checked: searchPage.filterArtists
                    automaticCheck: false
                    onClicked: searchPage.filterArtists = !searchPage.filterArtists
                }

                SearchFilterSwitch {
                    id: searchTracks
                    icon: "image://theme/icon-m-media-songs"
                    checked: searchPage.filterTracks
                    automaticCheck: false
                    onClicked: searchPage.filterTracks = !searchPage.filterTracks
                }

                SearchFilterSwitch {
                    id: searchPlaylists
                    icon: "image://theme/icon-m-media-playlists"
                    checked: searchPage.filterPlaylists
                    automaticCheck: false
                    onClicked: searchPage.filterPlaylists = !searchPage.filterPlaylists
                }
            }
        }

        section.property: "type"
        section.criteria: ViewSection.FullString
        section.delegate: SectionHeader {
            text: {
                switch (parseInt(section, 10)) {
                case 1: return qsTr("Tracks")
                case 2: return qsTr("Albums")
                case 3: return qsTr("Artists")
                case 4: return qsTr("Playlists")
                default: return ""
                }
            }
        }

        delegate: SearchResultDelegate {
            width: resultView.width
            itemData: model
        }

        BusyIndicator {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.itemSizeExtraLarge * 2
            size: BusyIndicatorSize.Large
            running: searchPage.searched && tidalApi.loading && listModel.count === 0
        }

        ViewPlaceholder {
            enabled: searchPage.searched && !tidalApi.loading && !settleTimer.running
                     && listModel.count === 0
            text: qsTr("No results for “%1”").arg(searchPage.lastQuery)
        }

        VerticalScrollDecorator {}
    }

    // Connections
    Connections {
        target: tidalApi

        onSearchResults: {
            searchPage.allResults = []
            addSearchResultsToModel(search_results)
            rebuildTimer.restart()
        }

        onFoundTrack:    searchPage.addResult(createTrackItem(track_info))
        onFoundAlbum:    searchPage.addResult(createAlbumItem(album_info))
        onFoundArtist:   searchPage.addResult(createArtistItem(artist_info))
        onFoundPlaylist: searchPage.addResult(createPlaylistItem(playlist_info))

        // PERFORMANCE: Batch signal handlers for improved search performance
        onFoundTracksBatch: {
            tracks_array.forEach(function(track) {
                searchPage.allResults.push(createTrackItem(track))
            })
            rebuildTimer.restart()
        }

        onFoundAlbumsBatch: {
            albums_array.forEach(function(album) {
                searchPage.allResults.push(createAlbumItem(album))
            })
            rebuildTimer.restart()
        }

        onFoundArtistsBatch: {
            artists_array.forEach(function(artist) {
                searchPage.allResults.push(createArtistItem(artist))
            })
            rebuildTimer.restart()
        }

        onFoundPlaylistsBatch: {
            playlists_array.forEach(function(playlist) {
                searchPage.allResults.push(createPlaylistItem(playlist))
            })
            rebuildTimer.restart()
        }
    }

    // Helpers
    function addSearchResultsToModel(results) {
        results.tracks.forEach(function(track) {
            searchPage.allResults.push(createTrackItem(track))
        })
        results.albums.forEach(function(album) {
            searchPage.allResults.push(createAlbumItem(album))
        })
        results.artists.forEach(function(artist) {
            searchPage.allResults.push(createArtistItem(artist))
        })
        results.playlists.forEach(function(playlist) {
            searchPage.allResults.push(createPlaylistItem(playlist))
        })
    }

    // Every row has the same set of roles (a ListModel fixes them with the first item).
    function createTrackItem(track) {
        return {
            name: track.title,
            artist: track.artist ? track.artist : "",
            album: track.album ? track.album : "",
            trackid: track.trackid,
            albumid: track.albumid,
            artistid: track.artistid ? track.artistid : "",
            playlistid: "",
            type: typeTrack,
            image: track.image ? track.image : "",
            duration: track.duration ? track.duration : 0,
            numTracks: 0
        }
    }

    function createAlbumItem(album) {
        return {
            name: album.title,
            artist: album.artist ? album.artist : "",
            album: "",
            albumid: album.albumid,
            artistid: album.artistid ? album.artistid : "",
            playlistid: "",
            trackid: "",
            type: typeAlbum,
            image: album.image ? album.image : "",
            duration: album.duration ? album.duration : 0,
            numTracks: album.num_tracks ? album.num_tracks : 0
        }
    }

    function createArtistItem(artist) {
        return {
            name: artist.name,
            artist: "",
            album: "",
            artistid: artist.artistid,
            albumid: 0,
            playlistid: "",
            trackid: "",
            type: typeArtist,
            image: artist.image ? artist.image : "",
            duration: 0,
            numTracks: 0
        }
    }

    function createPlaylistItem(playlist) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Found playlist", playlist.title, playlist.playlistid)
        return {
            name: playlist.title,
            artist: "",
            album: "",
            playlistid: playlist.playlistid,
            artistid: "",
            albumid: 0,
            trackid: "",
            type: typePlaylist,
            image: playlist.image ? playlist.image : "",
            duration: playlist.duration ? playlist.duration : 0,
            numTracks: playlist.num_tracks ? playlist.num_tracks : 0
        }
    }
}
