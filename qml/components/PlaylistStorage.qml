import QtQuick 2.0
import QtQuick.LocalStorage 2.0

Item {
    id: root
    property string playlistTitle: "_current"
    Timer {
        id: updateTimer
        interval: 1000  // 100ms Verzögerung
        repeat: false
        onTriggered: {
            saveCurrentPlaylistState()
        }
    }
    // Signale für Playlist-Events
    signal playlistSaved(string name, var trackIds)
    signal playlistLoaded(string name, var trackIds, int position)
    signal playlistsChanged()
    signal playlistDeleted(string name)
    signal playlistEdited(string name)     // tracks, link or sync state of one playlist changed
    signal playlistRenamed(string oldName, string newName)

    // Initialisiere Datenbank
    function getDatabase() {
        return LocalStorage.openDatabaseSync(
            "TidalPlayerDB",
            "1.0",
            "Tidal Player Playlist Storage",
            1000000
        );
    }

    // Erstelle Tabellen
    function initDatabase() {
        var db = getDatabase();
        db.transaction(function(tx) {
            // Erweiterte Tabelle mit Position und Timestamp
            tx.executeSql('CREATE TABLE IF NOT EXISTS playlists(
                name TEXT PRIMARY KEY,
                tracks TEXT,
                position INTEGER DEFAULT 0,
                last_played TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )');
            ensureLinkColumns(tx)
        });
    }

    // A playlist on the device can be linked to a Tidal playlist (see PlaylistSync):
    //   tidal_id   uuid of the Tidal playlist, "" = device only
    //   snapshot   track ids both sides agreed on at the last synchronisation (JSON)
    //   auto_sync  1 = synchronise on its own
    //   synced_at  epoch ms of the last synchronisation
    // Added to existing databases without losing the playlists in them.
    function ensureLinkColumns(tx) {
        var info = tx.executeSql('PRAGMA table_info(playlists)')
        var have = {}
        for (var i = 0; i < info.rows.length; i++)
            have[info.rows.item(i).name] = true
        var wanted = [["tidal_id", "TEXT DEFAULT ''"], ["snapshot", "TEXT DEFAULT ''"],
                      ["auto_sync", "INTEGER DEFAULT 0"], ["synced_at", "INTEGER DEFAULT 0"]]
        for (var k = 0; k < wanted.length; k++) {
            if (!have[wanted[k][0]])
                tx.executeSql("ALTER TABLE playlists ADD COLUMN " + wanted[k][0] + " " + wanted[k][1])
        }
    }

    function parseIds(json) {
        if (!json) return []
        try {
            var v = JSON.parse(json)
            return Object.prototype.toString.call(v) === "[object Array]" ? v : []
        } catch (e) {
            return []
        }
    }

    // Speichere Playlist mit Position
    function savePlaylist(name, trackIds, position) {
    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
        console.log("Save database", name, trackIds, position)
        var db = getDatabase();
        var tracksJson = JSON.stringify(trackIds);

        db.transaction(function(tx) {
            // not INSERT OR REPLACE: that would throw away the Tidal link of the row
            tx.executeSql('INSERT OR IGNORE INTO playlists (name, tracks, position) VALUES(?, ?, ?)',
                         [name, tracksJson, position]);
            tx.executeSql('UPDATE playlists SET tracks = ?, position = ?, last_played = CURRENT_TIMESTAMP WHERE name = ?',
                         [tracksJson, position, name]);
        });
        if (name !== "_current")
            playlistEdited(name);

        playlistSaved(name, trackIds);
        playlistsChanged();
    }

    // Lade Playlist mit Position
    function loadPlaylist(name) {
        playlistTitle = name
        var db = getDatabase();
        var result;

        db.transaction(function(tx) {
            result = tx.executeSql('SELECT tracks, position FROM playlists WHERE name = ?', [name]);
            if (result.rows.length > 0) {
                var trackIds = parseIds(result.rows.item(0).tracks);
                var position = result.rows.item(0).position;

                // Aktualisiere last_played
                tx.executeSql('UPDATE playlists SET last_played = CURRENT_TIMESTAMP WHERE name = ?', [name]);

                playlistLoaded(name, trackIds, position);
            }
        });
    }

    // Update Position einer Playlist
    function updatePosition(name, position) {
        var db = getDatabase();

        db.transaction(function(tx) {
            tx.executeSql('UPDATE playlists SET position = ?, last_played = CURRENT_TIMESTAMP WHERE name = ?',
                         [position, name]);
        });
    }

    // Lösche Playlist
    function deletePlaylist(name) {
        var db = getDatabase();

        db.transaction(function(tx) {
            tx.executeSql('DELETE FROM playlists WHERE name = ?', [name]);
        });

        playlistDeleted(name);
        playlistsChanged();
    }

    // Hole alle Playlist-Namen mit Zusatzinformationen
    function getPlaylistInfo() {
        var db = getDatabase();
        var playlists = [];

        db.transaction(function(tx) {
            var result = tx.executeSql('SELECT name, position, tracks, last_played FROM playlists ORDER BY last_played DESC');
            for (var i = 0; i < result.rows.length; i++) {
                var item = result.rows.item(i);
                var tracks = parseIds(item.tracks);
                playlists.push({
                    name: item.name,
                    position: item.position,
                    trackCount: tracks.length,
                    lastPlayed: item.last_played
                });
            }
        });

        return playlists;
    }

    // ---- API for the unified playlist list and the synchronisation - Claude Generated

    function _entryFromRow(item) {
        var tracks = parseIds(item.tracks)
        var snapshot = parseIds(item.snapshot)
        return {
            name: item.name,
            tracks: tracks,
            trackCount: tracks.length,
            position: item.position,
            lastPlayed: item.last_played,
            tidalId: item.tidal_id ? String(item.tidal_id) : "",
            snapshot: snapshot,
            autoSync: item.auto_sync === 1,
            syncedAt: item.synced_at ? Number(item.synced_at) : 0
        }
    }

    // All named playlists (not the queue itself), newest first.
    function listForUi() {
        var out = []
        getDatabase().readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT * FROM playlists WHERE name != '_current' ORDER BY last_played DESC")
            for (var i = 0; i < rs.rows.length; i++)
                out.push(_entryFromRow(rs.rows.item(i)))
        })
        return out
    }

    // One playlist with its track ids and link state, or null.
    function getEntry(name) {
        var out = null
        getDatabase().readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT * FROM playlists WHERE name = ?", [name])
            if (rs.rows.length > 0) out = _entryFromRow(rs.rows.item(0))
        })
        return out
    }

    function findByTidalId(tidalId) {
        var out = ""
        getDatabase().readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT name FROM playlists WHERE tidal_id = ?", [String(tidalId)])
            if (rs.rows.length > 0) out = rs.rows.item(0).name
        })
        return out
    }

    function _update(name, sql, params) {
        getDatabase().transaction(function(tx) { tx.executeSql(sql, params) })
        playlistEdited(name)
        playlistsChanged()
    }

    // Replace the tracks (editing on the device). The position keeps pointing at
    // the same track when that track is still there, otherwise it is clamped.
    function setTracks(name, ids) {
        var entry = getEntry(name)
        if (!entry) return false
        var strIds = []
        for (var i = 0; i < ids.length; i++) strIds.push(String(ids[i]))
        var position = entry.position
        var current = entry.tracks[entry.position]
        if (current !== undefined) {
            var at = strIds.indexOf(String(current))
            position = at >= 0 ? at : Math.min(entry.position, Math.max(0, strIds.length - 1))
        }
        _update(name, "UPDATE playlists SET tracks = ?, position = ? WHERE name = ?",
                [JSON.stringify(strIds), position, name])
        return true
    }

    // Announced as a rename only: telling the world that the old name was "edited" made pages
    // look it up, find nothing and take the playlist for deleted.
    function renamePlaylist(oldName, newName) {
        if (!getEntry(oldName) || getEntry(newName)) return false
        getDatabase().transaction(function(tx) {
            tx.executeSql("UPDATE playlists SET name = ? WHERE name = ?", [newName, oldName])
        })
        if (playlistTitle === oldName) playlistTitle = newName      // the loaded queue keeps its link
        playlistRenamed(oldName, newName)
        playlistEdited(newName)
        playlistsChanged()
        return true
    }

    // The two lists are the same right now: link them.
    function linkPlaylist(name, tidalId, agreedIds, autoSync) {
        var strIds = []
        for (var i = 0; i < agreedIds.length; i++) strIds.push(String(agreedIds[i]))
        _update(name, "UPDATE playlists SET tidal_id = ?, snapshot = ?, auto_sync = ?, synced_at = ? WHERE name = ?",
                [String(tidalId), JSON.stringify(strIds), autoSync ? 1 : 0, Date.now(), name])
    }

    function unlinkPlaylist(name) {
        _update(name, "UPDATE playlists SET tidal_id = '', snapshot = '', auto_sync = 0, synced_at = 0 WHERE name = ?", [name])
    }

    function setAutoSync(name, on) {
        _update(name, "UPDATE playlists SET auto_sync = ? WHERE name = ?", [on ? 1 : 0, name])
    }

    // After a synchronisation: the agreed state becomes `ids`. The device list becomes `ids` too,
    // unless `deviceIds` is given (edits the user made while the job ran, see PlaylistSync).
    function markSynced(name, ids, deviceIds) {
        var strIds = []
        for (var i = 0; i < ids.length; i++) strIds.push(String(ids[i]))
        var entry = getEntry(name)
        var position = entry ? entry.position : 0
        if (entry) {
            var current = entry.tracks[entry.position]
            if (current !== undefined) {
                var at = strIds.indexOf(String(current))
                position = at >= 0 ? at : Math.min(entry.position, Math.max(0, strIds.length - 1))
            }
        }
        var json = JSON.stringify(strIds)
        var tracksJson = json
        if (deviceIds) {
            var dev = []
            for (var d = 0; d < deviceIds.length; d++) dev.push(String(deviceIds[d]))
            tracksJson = JSON.stringify(dev)
            if (entry) {
                var cur = entry.tracks[entry.position]
                var atDev = cur !== undefined ? dev.indexOf(String(cur)) : -1
                position = atDev >= 0 ? atDev : Math.min(position, Math.max(0, dev.length - 1))
            }
        }
        _update(name, "UPDATE playlists SET tracks = ?, snapshot = ?, position = ?, synced_at = ? WHERE name = ?",
                [tracksJson, json, position, Date.now(), name])
    }

    // In PlaylistManager.qml oder wo der PlaylistStorage verwendet wird
    function saveCurrentPlaylistState() {
        var trackIds = []
        if(playlistManager.size === 0)
            return
        for(var i = 0; i < playlistManager.size; i++) {
            var id = playlistManager.requestPlaylistItem(i)
            trackIds.push(id)
        }
        // Speichere als spezielle Playlist "_current"
        playlistStorage.savePlaylist("_current", trackIds, playlistManager.currentIndex)
    }

    function clearCurrentPlaylist() {            //playlistStorage.loadCurrentPlaylistState()

        // Speichere als spezielle Playlist "_current"
        playlistStorage.savePlaylist("_current", "", playlistManager.currentIndex)
    }


    // Beim Laden
    function loadCurrentPlaylistState() {
        // Check if auto-load is enabled
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("loadCurrentPlaylistState called, auto_load_playlist:", applicationWindow.settings.auto_load_playlist, "resume_playback:", applicationWindow.settings.resume_playback)
        if (!applicationWindow.settings.auto_load_playlist) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Auto-load playlist disabled, skipping")
            return
        }

        playlistTitle = "_current"
        var db = getDatabase();
        var currentPlaylist;
        var trackIds;
        var position;
        db.transaction(function(tx) {
            currentPlaylist = tx.executeSql('SELECT tracks, position FROM playlists WHERE name = ?', [playlistTitle]);
            if (currentPlaylist.rows.length > 0) {
                trackIds = parseIds(currentPlaylist.rows.item(0).tracks);
                position = currentPlaylist.rows.item(0).position;

                // Aktualisiere last_played
                tx.executeSql('UPDATE playlists SET last_played = CURRENT_TIMESTAMP WHERE name = ?', [playlistTitle]);
            }
        });

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Loading current playlist, tracks:", trackIds ? trackIds.length : 0, "position:", position)

        if (trackIds === undefined || trackIds.length === 0) return;

        // One step, without clearList(): that signal blanked the saved
        // `_current` row before the restored queue had been saved again, so
        // killing the app in that window lost the queue.
        playlistManager.restoreQueue(trackIds, position)
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Setting currentIndex to:", position, "resume_playback:", applicationWindow.settings.resume_playback)
        if(applicationWindow.settings.resume_playback) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Resuming playback at position:", position)
            //playlistManager.playPosition(position);
        }
    }
    Component.onCompleted: {
        initDatabase();
    }
    // Bei App-Beendigung
    Component.onDestruction: {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Save current playlist")
        saveCurrentPlaylistState()
    }

    // Optional: Bei wichtigen Playlist-Änderungen
    Connections {
        target: playlistManager
        onListChanged: {
            //saveCurrentPlaylistState()
            if(updateTimer.running)
                updateTimer.restart()
            else
                updateTimer.start()
        }
        onCurrentIndexChanged: {
            //saveCurrentPlaylistState()
            // -1 only means "queue emptied" - not a position worth saving
            if (playlistManager.currentIndex >= 0)
                updatePosition(playlistTitle, playlistManager.currentIndex)
        }
        onClearList:
        {
            if(playlistTitle === "_current")
                clearCurrentPlaylist()
        }
    }
}
