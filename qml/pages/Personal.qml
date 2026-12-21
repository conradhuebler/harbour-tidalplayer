import QtQuick 2.0
import Sailfish.Silica 1.0
import QtQuick.LocalStorage 2.0
import "widgets"

import "personalLists"

Item {
    id: personalPage
    anchors.fill: parent

    // Geometry of one section, known before it is built: SectionHeader
    // (Theme.itemSizeSmall) + the Column's spacing + the shelf. Keep the
    // shelf formula in sync with HomeSection.shelfHeight. - Claude Generated
    readonly property real availableHeight: minPlayerPanel.landscape ? Screen.width : Screen.height
    readonly property real shelfHeight: Math.min(Theme.itemSizeLarge * 3,
                                                 Math.round(availableHeight * 0.42))
    readonly property real sectionHeight: Theme.itemSizeSmall + Theme.paddingMedium + shelfHeight

    // Persistent section cache (LocalStorage) for instant display on startup
    property var db

    function initDatabase() {
        db = LocalStorage.openDatabaseSync("PersonalCache", "1.0",
                                           "Personal page section cache", 200000)
        db.transaction(function(tx) {
            tx.executeSql('CREATE TABLE IF NOT EXISTS personal_cache (' +
                          'section TEXT NOT NULL, ' +
                          'position INTEGER NOT NULL, ' +
                          'type TEXT, ' +
                          'data TEXT, ' +
                          'PRIMARY KEY (section, position))')
        })
    }

    // Section file lookup for the Repeater in mainColumn - Claude Generated
    function sectionSourceFor(id) {
        switch (id) {
            case "recent":           return "sections/RecentSection.qml"
            case "foryou":           return "sections/ForYouSection.qml"
            case "topartist":        return "sections/TopArtistsSection.qml"
            case "topalbum":         return "sections/TopAlbumsSection.qml"
            case "toptrack":         return "sections/TopTracksSection.qml"
            case "personalPlaylist": return "sections/PersonalPlaylistsSection.qml"
            case "dailyMixes":       return "sections/CustomMixesSection.qml"
            case "radioMixes":       return "sections/RadioMixesSection.qml"
            case "favArtists":       return "sections/FavoriteArtistsSection.qml"
            default: return ""
        }
    }

    // Called by individual section components on Component.onCompleted to
    // populate themselves from the persistent cache. - Claude Generated
    function loadSectionItems(cacheKey, list) {
        if (!db || !list) return
        applicationWindow.milestone("firstSection")
        var loadStart = Date.now()
        var loadedRows = 0
        try {
            db.readTransaction(function(tx) {
                var rs = tx.executeSql(
                    "SELECT type, data FROM personal_cache WHERE section=? ORDER BY position",
                    [cacheKey])
                for (var j = 0; j < rs.rows.length; j++) {
                    var row = rs.rows.item(j)
                    applyCachedItem(list, row.type, JSON.parse(row.data))
                    loadedRows++
                }
            })
        } catch (error) {
            console.error("Personal: Error loading cached data for", cacheKey, ":", error)
        }
        if (applicationWindow.settings.debugLevel >= 2)
            console.log("Personal: section", cacheKey, "from cache:", loadedRows, "items in", Date.now() - loadStart, "ms")
    }

    // Trigger the Tidal API call that backs a given section. Called by the
    // HomescreenLayout switch on activation, so a newly enabled section is
    // populated live instead of waiting for the next app restart. - Claude Generated
    function loadSectionData(sectionId) {
        switch (sectionId) {
            case "recent":           tidalApi.getRecentPage();      break
            case "foryou":           tidalApi.getForYouPage();      break
            case "topartist":        tidalApi.getFavoriteArtists(); break
            case "topalbum":         tidalApi.getFavoriteAlbums();  break
            case "toptrack":         tidalApi.getFavoriteTracks();  break
            case "personalPlaylist": tidalApi.getPersonalPlaylists(); break
            case "dailyMixes":       tidalApi.getDailyMixes();      break
            case "radioMixes":       tidalApi.getRadioMixes();      break
            case "favArtists":       tidalApi.getTopArtists();      break
        }
    }

    function applyCachedItem(list, type, data) {
        if (type === "album") list.addAlbum(data)
        else if (type === "mix") list.addMix(data)
        else if (type === "artist") list.addArtist(data)
        else if (type === "playlist") list.addPlaylist(data)
        else if (type === "track") list.addTrack(data)
    }

    // A deleted playlist must not come back from the persistent cache at the next start,
    // a new one should appear in the shelf. - Claude Generated
    function forgetCachedPlaylist(id) {
        if (!db) return
        try {
            db.transaction(function(tx) {
                tx.executeSql("DELETE FROM personal_cache WHERE type='playlist' AND data LIKE ?",
                              ['%"playlistid":"' + id + '"%'])
            })
        } catch (error) {
            console.error("Personal: Error forgetting playlist", id, error)
        }
    }

    Connections {
        target: tidalApi
        onPlaylistDeleted: forgetCachedPlaylist(playlistId)
        onPlaylistCreated: tidalApi.getPersonalPlaylists()
    }

    // Pending writes buffer for debounced disk writes
    property var pendingCacheWrites: ({})

    // Debounce timer - coalesce many cacheItem() calls into one Settings write
    Timer {
        id: cacheFlushTimer
        interval: 500
        repeat: false
        onTriggered: flushCache()
    }

    function cacheItem(listId, type, data) {
        if (!pendingCacheWrites[listId]) pendingCacheWrites[listId] = []
        pendingCacheWrites[listId].push({type: type, data: data})
        cacheFlushTimer.restart()
    }

    // Last flush per section. Items of one refresh cycle can reach us in more
    // than one flush; flushes close together belong to the same cycle and are
    // merged, the first flush of a new cycle replaces the stored rows (the old
    // code appended forever and kept the tail). - Claude Generated
    property var lastFlushAt: ({})
    readonly property int cycleGapMs: 20000
    readonly property int maxCachedRows: 20

    function flushCache() {
        if (!db) return
        var flushStart = Date.now()

        var sectionIds = Object.keys(pendingCacheWrites)
        if (sectionIds.length === 0) return

        try {
            db.transaction(function(tx) {
                for (var i = 0; i < sectionIds.length; i++) {
                    var section = sectionIds[i]
                    var current = []
                    var seen = {}
                    var sameCycle = lastFlushAt[section] !== undefined
                                    && (flushStart - lastFlushAt[section]) < cycleGapMs
                    if (sameCycle) {
                        var rs = tx.executeSql(
                            "SELECT type, data FROM personal_cache WHERE section=? ORDER BY position",
                            [section])
                        for (var j = 0; j < rs.rows.length; j++) {
                            var row = rs.rows.item(j)
                            seen[row.type + ":" + row.data] = true
                            current.push({type: row.type, data: JSON.parse(row.data)})
                        }
                    }
                    var pending = pendingCacheWrites[section]
                    for (var k = 0; k < pending.length && current.length < maxCachedRows; k++) {
                        var key = pending[k].type + ":" + JSON.stringify(pending[k].data)
                        if (seen[key]) continue
                        seen[key] = true
                        current.push(pending[k])
                    }
                    tx.executeSql("DELETE FROM personal_cache WHERE section=?", [section])
                    for (var m = 0; m < current.length; m++) {
                        tx.executeSql(
                            "INSERT INTO personal_cache (section, position, type, data) VALUES (?, ?, ?, ?)",
                            [section, m, current[m].type, JSON.stringify(current[m].data)])
                    }
                    lastFlushAt[section] = flushStart
                }
            })
        } catch (error) {
            console.error("Personal: Error flushing cache:", error)
        }
        if (applicationWindow.settings.debugLevel >= 2)
            console.log("Personal: flushed", sectionIds.length, "sections to the cache in", Date.now() - flushStart, "ms")
        pendingCacheWrites = ({})
    }

    // Emitted by clearCache() so the shelves drop what they still show.
    signal cacheCleared()

    // Logout / reset: forget every cached home-screen row, in the database and
    // in the shelves. - Claude Generated
    function clearCache() {
        cacheFlushTimer.stop()
        pendingCacheWrites = ({})
        lastFlushAt = ({})
        if (db) {
            try {
                db.transaction(function(tx) {
                    tx.executeSql("DELETE FROM personal_cache")
                })
            } catch (error) {
                console.error("Personal: Error clearing cache:", error)
            }
        }
        cacheCleared()
    }

    // Ask the backend for every enabled section again (pull-down "Refresh"
    // and right after a login). - Claude Generated
    function reloadAll() {
        phaseOneTimer.interval   = 0
        phaseTwoTimer.interval   = 0
        phaseThreeTimer.interval = 0
        phaseOneTimer.restart()
        phaseTwoTimer.restart()
        phaseThreeTimer.restart()
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: mainColumn.height

        Column {
            id: mainColumn
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: qsTr("Home")
            }

            // Configurable section order driven by homescreenSectionOrder - Claude Generated
            // active is a reactive property binding so that toggling a section's
            // visibility in HomescreenLayout instantiates / destroys the loader
            // without a page reload. Disabled sections are never built, skipping
            // their cache read, Connections and HorizontalList render at startup.
            Repeater {
                model: applicationWindow.settings.homescreenSectionOrder

                // The Loader sits in a slot that already has the section's
                // height. Without it, every section that finishes loading
                // pushes the ones below it down - covers that were on screen
                // get shoved out of view again. - Claude Generated
                delegate: Item {
                    width: mainColumn.width
                    visible: sectionLoader.active
                    height: !sectionLoader.active
                            ? 0
                            : (sectionLoader.item ? sectionLoader.item.height
                                                  : personalPage.sectionHeight)

                    Loader {
                        id: sectionLoader
                        width: parent.width
                        asynchronous: true
                        active: {
                            switch (modelData) {
                                case "recent":           return applicationWindow.settings.recentList
                                case "foryou":           return applicationWindow.settings.yourList
                                case "topartist":        return applicationWindow.settings.topartistList
                                case "topalbum":         return applicationWindow.settings.topalbumsList
                                case "toptrack":         return applicationWindow.settings.toptrackList
                                case "personalPlaylist": return applicationWindow.settings.personalPlaylistList
                                case "dailyMixes":       return applicationWindow.settings.dailyMixesList
                                case "radioMixes":       return applicationWindow.settings.radioMixesList
                                case "favArtists":       return applicationWindow.settings.topArtistsList
                                default: return false
                            }
                        }
                        source: active ? personalPage.sectionSourceFor(modelData) : ""
                    }
                }
            }
        }

        VerticalScrollDecorator {}

        ViewPlaceholder {
            enabled: !tidalApi.loginTrue
                     && (!applicationWindow.settings.refresh_token
                         || applicationWindow.settings.refresh_token === "")
            text: qsTr("Not logged in")
            hintText: qsTr("Pull down and open Settings to log in to Tidal")
        }
    }

    Connections {
        target: tidalApi

        onLoginSuccess: {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("Personal: Login successful - selective phase loading")
            }

            // The requests are asynchronous (no single worker to keep free), so
            // the sections load at once instead of one after the other. - Claude Generated
            personalPage.reloadAll()
        }
    }

    // PERFORMANCE: Phase 1 - recent + foryou
    Timer {
        id: phaseOneTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (applicationWindow.settings.recentList) tidalApi.getRecentPage()
            if (applicationWindow.settings.yourList)   tidalApi.getForYouPage()
        }
    }

    // PERFORMANCE: Timer for delayed loading (Phase 2)
    Timer {
        id: phaseTwoTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("Personal: Loading favorites (Phase 2)")
            }
            if (applicationWindow.settings.topalbumsList) tidalApi.getFavoriteAlbums()
            if (applicationWindow.settings.toptrackList)  tidalApi.getFavoriteTracks()
            if (applicationWindow.settings.topartistList) tidalApi.getFavoriteArtists()
        }
    }

    // PERFORMANCE: Timer for delayed loading (Phase 3)
    Timer {
        id: phaseThreeTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("Personal: Loading secondary content (Phase 3)")
            }

            if (applicationWindow.settings.personalPlaylistList) {
                tidalApi.getPersonalPlaylists()
            }
            if (applicationWindow.settings.dailyMixesList) {
                tidalApi.getDailyMixes()
            }
            if (applicationWindow.settings.radioMixesList) {
                tidalApi.getRadioMixes()
            }
            if (applicationWindow.settings.topArtistsList) {
                tidalApi.getTopArtists()
            }
        }
    }

    Component.onCompleted: {
        applicationWindow.milestone("personal")
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("Personal: Component completed - loading cache")
        }

        // Expose this page so section components can reach the cache API
        applicationWindow.personalPage = personalPage

        // Open DB; individual sections pull their own cached rows in their
        // Component.onCompleted via loadSectionItems().
        initDatabase()
    }

    // Flush any pending cache writes before destruction to avoid losing the last batch
    Component.onDestruction: {
        if (cacheFlushTimer.running) {
            cacheFlushTimer.stop()
            flushCache()
        }
    }
}
