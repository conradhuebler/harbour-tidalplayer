import QtQuick 2.0
import Sailfish.Silica 1.0

import "../widgets"

SilicaListView {
    // Konstanten
    readonly property int typeTrack: 1
    readonly property int typeAlbum: 2
    readonly property int typeArtist: 3
    readonly property int typePlaylist: 4
    readonly property int typeVideo: 5
    readonly property int typeMix: 6

    // Empty by default: no section sets these, and a shelf that is merely
    // still loading used to flash a centred "Placeholder Hint" until its
    // first item arrived. - Claude Generated
    property string placeholderHint : ""
    property string placeholderText : ""

    property string filterText: ""
    property var _allItems: [] // to store all items (unfiltered) for later filtering


    // Logout: empty the shelf. - Claude Generated
    function clearItems() {
        _allItems = []
        model.clear()
    }

    // A playlist the user deleted disappears from the shelf at once.
    function removePlaylistItem(id) {
        var kept = []
        for (var i = 0; i < _allItems.length; ++i) {
            if (!(_allItems[i].type === typePlaylist && _allItems[i].playlistid === id))
                kept.push(_allItems[i])
        }
        if (kept.length === _allItems.length) return
        _allItems = kept
        applyFilter()
    }

    Connections {
        target: tidalApi
        onPlaylistDeleted: removePlaylistItem(playlistId)
    }

    // The extra display fields (subtitle, artistname) stay in _allItems and are
    // looked up per delegate; as ListModel roles they crashed the home-screen
    // cover flow (PathView) on the phone ("pure virtual method called").
    // - Claude Generated
    function modelRow(item) {
        var row = {}
        for (var k in item) {
            if (k !== "subtitle" && k !== "artistname") row[k] = item[k]
        }
        return row
    }

    function extraOf(type, trackid, albumid, playlistid, artistid, mixid) {
        for (var i = 0; i < _allItems.length; ++i) {
            var it = _allItems[i]
            if (it.type !== type) continue
            if ((type === typeTrack && it.trackid === trackid)
                    || (type === typeAlbum && it.albumid === albumid)
                    || (type === typePlaylist && it.playlistid === playlistid)
                    || (type === typeArtist && it.artistid === artistid)
                    || (type === typeMix && it.mixid === mixid))
                return it
        }
        return ({})
    }

    // --- Helper to reset and filter the model ---
    function resetModelFromAllItems() {
        model.clear()
        for (var i = 0; i < _allItems.length; ++i) {
            model.append(modelRow(_allItems[i]))
        }
    }

    function applyFilter() {
        model.clear()
        if (!filterText || filterText.trim() === "") {
            // No filter: restore all items
            for (var i = 0; i < _allItems.length; ++i) {
                model.append(modelRow(_allItems[i]))
            }
        } else {
            var f = filterText.toLowerCase()
            for (var i = 0; i < _allItems.length; ++i) {
                var item = _allItems[i]
                // Filter by title or name
                if ((item.title && item.title.toLowerCase().indexOf(f) !== -1) ||
                    (item.name && item.name.toLowerCase().indexOf(f) !== -1)) {
                    model.append(modelRow(item))
                }
            }
        }
    }

    // --- React to filterText changes ---
    onFilterTextChanged: { 
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Filter text changed to: " + filterText)
        applyFilter()
        //positionViewAtBeginning()
    }

    function addItem(item) {
        if (containsItem(item)) {
            return
        }
        _allItems.push(item)   // before the append: the delegate looks it up
        model.append(modelRow(item))
    }

    function containsItem(item) {
        var idField, emptyValue
        switch (item.type) {
            case typeTrack:    idField = "trackid";    emptyValue = "";  break
            case typeAlbum:    idField = "albumid";    emptyValue = -1;  break
            case typeArtist:   idField = "artistid";   emptyValue = "";  break
            case typePlaylist: idField = "playlistid"; emptyValue = "";  break
            case typeMix:      idField = "mixid";      emptyValue = "";  break
            default: return false
        }
        var id = item[idField]
        if (id === emptyValue || id === undefined || id === null) {
            return false
        }
        for (var i = 0; i < _allItems.length; i++) {
            if (_allItems[i].type === item.type && _allItems[i][idField] === id) {
                return true
            }
        }
        return false
    }

    function addTrack(track_info)
    {
        //console.log(track_info)
        if (track_info === undefined) {
             console.error("track_info is undefined. skip append to model")
             return;
        }
        var item = {
            "title": track_info.title,
            "image": track_info.image,
            "trackid": track_info.trackid,
            "playlistid" : "",
            "artistid": "",
            "albumid": track_info.albumid ? track_info.albumid : -1,
            "mixid": "",
            "subtitle": track_info.artist
                        ? (track_info.album ? qsTr("%1 · %2").arg(track_info.artist).arg(track_info.album)
                                            : track_info.artist)
                        : "",
            "artistname": track_info.artist ? track_info.artist : "",
            "type" : typeTrack
        }
        addItem(item)
    }

    function addAlbum(album_info)
    {
        //console.log(album_info)
        if (album_info === undefined) {
             console.error("album_info is undefined. skip append to model")
             return;
        }
        var item = {
            "title": album_info.title,
            "image": album_info.image,
            "albumid": album_info.albumid,
            "playlistid" : "",
            "artistid": album_info.artistid ? album_info.artistid : "",
            "trackid" : "",
            "mixid": "",
            "subtitle": album_info.artist ? album_info.artist : "",
            "artistname": "",
            "type" : typeAlbum
        }
        addItem(item)
    }

    function addArtist(artist_info)
    {
        //console.log(artist_info)
        if (artist_info === undefined) {
             console.error("artist_info is undefined. skip append to model")
             return;
        }
        var item = {
            "name": artist_info.name,
            "title": artist_info.name,
            "image": artist_info.image,
            "artistid": artist_info.artistid,
            "playlistid":  "",
            "albumid": -1,
            "trackid" : "",
            "mixid" : "",
            "subtitle": qsTr("Artist"),
            "artistname": "",
            "type" : typeArtist
        }
        addItem(item)  
    }

    function addPlaylist(playlist_info)
    {
        if (settings.debugLevel >= 3) {
            console.log("PLAYLIST: addPlaylist data:", JSON.stringify(playlist_info))
        }
        if (playlist_info === undefined) {
             console.error("PLAYLIST: playlist_info is undefined, skipping")
             return;
        }
        if (settings.debugLevel >= 2) {
            console.log("PLAYLIST: addPlaylist", playlist_info.title, playlist_info.playlistid)
        }
        var item = {
            "title": playlist_info.title,
            "image": playlist_info.image,
            "playlistid": playlist_info.playlistid,
            "albumid":-1,
            "artistid":"",
            "trackid" : "",
            "mixid": "",
            "subtitle": qsTr("Playlist"),
            "artistname": "",
            "type" : typePlaylist
        }
        addItem(item)  
    }

    function addMix(mix_info)
    {
        if (mix_info === undefined) {
             console.error("mix_info is undefined. skip append to model")
             return;
        }
        if (settings.debugLevel >= 2) {
            console.log("MIX: addMix", mix_info.title, mix_info.mixid, mix_info.image)
        }
        var item = {
            "title": mix_info.title,
            "mixid": mix_info.mixid,
            "image": mix_info.image,            
            "artistid":"",
            "albumid":-1,
            "playlistid":"",
            "trackid" : "",
            "subtitle": qsTr("Mix"),
            "artistname": "",
            "type" : typeMix
        }
        addItem(item)      
    }


    // Open the detail page for the item at `index`. Shared by the list
    // delegate and the cover flow presentation. - Claude Generated
    function openDetail(index) {
        if (index < 0 || index >= model.count)
            return
        var item = model.get(index)
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 2) {
            console.log("LIST: Opening info page for", item.title)
        }
        switch (item.type) {
            case typeAlbum:
                pageStack.push(Qt.resolvedUrl("../AlbumPage.qml"), {
                    "albumId": item.albumid
                })
                break
            case typeArtist:
                pageStack.push(Qt.resolvedUrl("../ArtistPage.qml"), {
                    "artistId": item.artistid
                })
                break
            case typePlaylist:
                pageStack.push(Qt.resolvedUrl("../SavedPlaylistPage.qml"), {
                    "playlistId": item.playlistid,
                    "playlistTitle": item.title,
                    "playlistImage": item.image ? item.image : ""
                })
                break
            case typeMix:
                pageStack.push(Qt.resolvedUrl("../MixPage.qml"), {
                    "playlistId": item.mixid,
                    "playlistTitle": item.title,
                    "playlistImage": item.image ? item.image : ""
                })
                break
            case typeTrack:
                // A tap on a track plays it, exactly like a row in TrackList;
                // the album stays reachable through the context menu.
                if (item.trackid) playlistManager.playTrack(item.trackid)
                break
        }
    }

    id: root
    width: parent.width
    height: Theme.itemSizeLarge * 3
    orientation: ListView.Horizontal
    clip: true
    spacing: Theme.paddingMedium

    // Height one tile needs: cover, a title of two lines and a subtitle line.
    // - Claude Generated
    readonly property real tileHeight: (Theme.itemSizeLarge * 2 - 2 * Theme.paddingSmall)
                                       + 2 * Theme.paddingSmall + 2 * Theme.paddingMedium
                                       + Math.ceil(Theme.fontSizeSmall * 1.3) * 2
                                       + Math.ceil(Theme.fontSizeExtraSmall * 1.3)
    // Silica's default is Theme.itemSizeMedium * 8, i.e. several extra tiles
    // kept alive on each side of a shelf - times nine shelves. One viewport is
    // enough to flick smoothly. - Claude Generated
    cacheBuffer: Math.round(width)

    model: ListModel {
        id: recentModel
        function getEmpty()  {
            return {
                title: "Title",
                image: "image://theme/icon-m-media-playlists",
                trackid: "",
                mixid: "",
                playlistid: "",
                artistid: "",
                albumid: -1,
                type: 0
            }
        }
    }

    delegate: ListItem {
    id: delegateItem  // ID hinzugefügt für Referenzierung
    property var extra: root.extraOf(model.type, model.trackid, model.albumid, model.playlistid, model.artistid, model.mixid)
    width: Theme.itemSizeLarge * 2
    height: root.height
    contentHeight: height



                Column {
                    anchors {
                        fill: parent
                        margins: Theme.paddingSmall
                    }
                    spacing: Theme.paddingMedium

                    CoverArt {
                        id: coverImage
                        width: parent.width
                        height: width
                        // Decode at the size actually drawn - the tile is a
                        // fixed size, so this never re-decodes. - Claude Generated
                        sourceSize: Math.round(width)
                        source: model.image
                        fallbackIcon: model.type === typeArtist
                                      ? "image://theme/icon-m-media-artists"
                                      : "image://theme/icon-m-media-albums"
                    }

                    Column {
                        width: parent.width
                        spacing: Theme.paddingSmall

                        Label {
                            width: parent.width
                            text: model.title
                            color: parent.parent.pressed ? Theme.highlightColor : Theme.primaryColor
                            font.pixelSize: Theme.fontSizeSmall
                            // Elide, not Fade: Silica implements the fade with a
                            // layer plus a shader effect on every label whose text
                            // overflows - one framebuffer per cover title.
                            // - Claude Generated
                            truncationMode: TruncationMode.Elide
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            horizontalAlignment: Text.AlignHCenter
                            visible: !delegateItem.menuOpen
                        }

                        Label {
                            width: parent.width
                            text: delegateItem.extra.subtitle ? delegateItem.extra.subtitle : ""
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Elide
                            horizontalAlignment: Text.AlignHCenter
                            visible: !delegateItem.menuOpen && text !== ""
                        }
                    }
                }

                menu: Component {
                    ContextMenu {
                        width: delegateItem.width
                        x: (delegateItem.width - width) / 2
                        opacity: 1
                        backgroundColor: Theme.rgba(Theme.secondaryHighlightColor, 1.0)
                        
                        MenuItem {
                            text: qsTr("Play now")
                            onClicked: executeAdvancedPlay("playnow")
                        }

                        MenuItem {
                            text: qsTr("Play next")
                            onClicked: executeAdvancedPlay("playnext")
                        }

                        MenuItem {
                            text: qsTr("Add to queue")
                            onClicked: executeAdvancedPlay("append")
                        }

                        MenuItem {
                            text: qsTr("Replace queue and play")
                            onClicked: executeAdvancedPlay("replace")
                        }

                        MenuItem {
                            text: qsTr("Add to playlist…")
                            visible: model.type === typeTrack
                            onClicked: pageStack.push(Qt.resolvedUrl("../../dialogs/AddToPlaylistPage.qml"),
                                                      { trackIds: [String(model.trackid)], trackTitle: model.title })
                        }

                        MenuItem {
                            text: qsTr("Lyrics")
                            visible: model.type === typeTrack
                            onClicked: pageStack.push(Qt.resolvedUrl("../LyricsPage.qml"),
                                                      { trackId: String(model.trackid), titleText: model.title,
                                                        artistText: delegateItem.extra.artistname ? delegateItem.extra.artistname : "" })
                        }

                        MenuItem {
                            text: qsTr("Album")
                            visible: (model.type === typeTrack || model.type === typeAlbum)
                                     && model.albumid !== undefined && model.albumid > 0
                            onClicked: pageStack.push(Qt.resolvedUrl("../AlbumPage.qml"),
                                                      { "albumId": model.albumid })
                        }

                        MenuItem {
                            text: qsTr("Artist")
                            visible: (model.type === typeTrack || model.type === typeAlbum)
                                     && model.artistid !== undefined && model.artistid !== ""
                            onClicked: pageStack.push(Qt.resolvedUrl("../ArtistPage.qml"),
                                                      { "artistId": model.artistid })
                        }

                        MenuItem {
                            text: model.type === typePlaylist ? qsTr("Playlist") : qsTr("Mix")
                            visible: model.type === typePlaylist || model.type === typeMix
                            onClicked: openDetailPage()
                        }

                        // Helper functions for the menu
                        function executeAdvancedPlay(action) {
                            var contentInfo = getContentInfo()
                            var contentType = getContentType()

                            if (!contentInfo || !contentInfo.id) {
                                console.error("Cannot execute play action - contentInfo missing or has no id")
                                return
                            }

                            if (advancedPlayManager) {
                                advancedPlayManager.executeAction(contentType, contentInfo, action)
                            }
                        }
                        
                        // Same navigation as tapping the item. - Claude Generated
                        function openDetailPage() {
                            root.openDetail(index)
                        }
                        
                        function getContentInfo() {
                            var id
                            
                            // Get the correct ID based on type
                            switch(model.type) {
                                case typeTrack: id = model.trackid; break
                                case typeAlbum: id = model.albumid; break  
                                case typeArtist: id = model.artistid; break
                                case typePlaylist: id = model.playlistid; break
                                case typeMix: id = model.mixid; break
                                default: id = model.trackid || model.albumid || model.artistid || model.playlistid || model.mixid
                            }
                            
                            // Debug output for mix issues
                            if (model.type === typeMix) {
                                if (settings.debugLevel >= 2) {
                                    console.log("MIX: Opening mix - mixid:", model.mixid, "selected id:", id, "title:", model.title)
                                }
                                if (!id || id === '' || id === -1) {
                                    console.error("Mix has invalid mixid:", id)
                                    return null
                                }
                            }
                            
                            return {
                                id: id,
                                title: model.title,
                                name: model.title,
                                image: model.image
                            }
                        }
                        
                        function getContentType() {
                            switch(model.type) {
                                case typeTrack: return "track"
                                case typeAlbum: return "album"
                                case typeArtist: return "artist"
                                case typePlaylist: return "playlist"
                                case typeMix: return "mix"
                                default: return "unknown"
                            }
                        }
                    }
                }

                onClicked: root.openDetail(index)
            }

                // Horizontaler Scroll-Indikator für Playlists
                Rectangle {
                    visible: root.contentWidth > root.width
                    height: 2
                    color: Theme.highlightColor
                    opacity: 0.4
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }

                    Rectangle {
                        height: parent.height
                        color: Theme.highlightColor
                        width: Math.max(parent.width * (root.width / root.contentWidth), Theme.paddingLarge)
                        x: (parent.width - width) * (root.contentX / (root.contentWidth - root.width))
                        visible: root.contentWidth > root.width
                    }
                }

                ViewPlaceholder {
                    enabled: model.count === 0
                             && (placeholderHint !== "" || placeholderText !== "")
                    text: placeholderHint
                    hintText: placeholderText
                }
}
