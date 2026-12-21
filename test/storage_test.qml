// Claude Generated
// Test of the local playlist storage: migration of an old table and the link/sync helpers.
// Run: test/run_storage_test.sh   (uses qml6's own LocalStorage, not the phone's)
import QtQuick 2.0
import QtQuick.LocalStorage 2.0
import "../qml/components"

Item {
    id: applicationWindow
    property var settings: ({ debugLevel: 0 })
    property int failures: 0

    // what PlaylistStorage reaches for
    QtObject {
        id: playlistManager
        signal listChanged()
        signal clearList()
        property int size: 0
        property int currentIndex: 0
    }

    function eq(label, got, want) {
        var ok = JSON.stringify(got) === JSON.stringify(want)
        if (!ok) failures++
        console.log((ok ? "ok   " : "FAIL ") + label + (ok ? "" : "  got " + JSON.stringify(got) + "  want " + JSON.stringify(want)))
    }

    function openDb() { return LocalStorage.openDatabaseSync("TidalPlayerDB", "1.0", "Tidal Player Playlist Storage", 1000000) }

    Component.onCompleted: {
        // 1. an old database: the table as it was before the link columns existed
        openDb().transaction(function(tx) {
            tx.executeSql("DROP TABLE IF EXISTS playlists")
            tx.executeSql("CREATE TABLE playlists(name TEXT PRIMARY KEY, tracks TEXT, position INTEGER DEFAULT 0, last_played TIMESTAMP DEFAULT CURRENT_TIMESTAMP)")
            tx.executeSql("INSERT INTO playlists (name, tracks, position) VALUES ('Alt', '[\"1\",\"2\",\"3\"]', 1)")
            tx.executeSql("INSERT INTO playlists (name, tracks, position) VALUES ('_current', '[\"9\"]', 0)")
        })

        var st = Qt.createQmlObject('import QtQuick 2.0; import "../qml/components"; PlaylistStorage {}', applicationWindow, "dyn")
        var list = st.listForUi()
        eq("old playlist survives the migration", [list.length, list[0].name, list[0].tracks, list[0].position], [1, "Alt", ["1","2","3"], 1])
        eq("the queue (_current) is not listed", list.some(function(e) { return e.name === "_current" }), false)
        eq("new columns have defaults", [list[0].tidalId, list[0].autoSync, list[0].syncedAt, list[0].snapshot], ["", false, 0, []])

        // 2. migration runs twice without trouble
        st.initDatabase()
        eq("second initDatabase is harmless", st.listForUi().length, 1)

        // 3. link, and saving again must keep the link
        st.linkPlaylist("Alt", "uuid-1", ["1","2","3"], true)
        var e = st.getEntry("Alt")
        eq("linked", [e.tidalId, e.autoSync, e.snapshot], ["uuid-1", true, ["1","2","3"]])
        eq("found by Tidal id", st.findByTidalId("uuid-1"), "Alt")
        st.savePlaylist("Alt", ["1","2","3","4"], 2)
        e = st.getEntry("Alt")
        eq("saving the queue under the name keeps the link", [e.tidalId, e.autoSync, e.tracks, e.position], ["uuid-1", true, ["1","2","3","4"], 2])
        eq("the snapshot stays at the last agreed state", e.snapshot, ["1","2","3"])

        // 4. editing keeps the position on the same track
        st.setTracks("Alt", ["0","1","2","3","4"])
        e = st.getEntry("Alt")
        eq("position follows the track", [e.tracks, e.position], [["0","1","2","3","4"], 3])
        st.setTracks("Alt", ["0","4"])
        eq("position clamps when its track is gone", st.getEntry("Alt").position, 1)

        // 5. sync result, auto-sync switch, unlink, rename
        st.markSynced("Alt", ["4","7"])
        e = st.getEntry("Alt")
        eq("synced: tracks and snapshot equal", [e.tracks, e.snapshot], [["4","7"], ["4","7"]])
        eq("synced_at is set", e.syncedAt > 0, true)
        st.setAutoSync("Alt", false)
        eq("auto sync off", st.getEntry("Alt").autoSync, false)
        var renamed = [], editedNames = []
        st.playlistRenamed.connect(function(o, n) { renamed.push([o, n]) })
        st.playlistEdited.connect(function(n) { editedNames.push(n) })
        eq("rename", st.renamePlaylist("Alt", "Neu"), true)
        eq("rename is announced as a rename", renamed, [["Alt", "Neu"]])
        eq("rename never announces the old name as edited", editedNames.indexOf("Alt"), -1)
        eq("rename onto an existing name is refused", (st.savePlaylist("Zwei", ["5"], 0), st.renamePlaylist("Neu", "Zwei")), false)
        st.unlinkPlaylist("Neu")
        e = st.getEntry("Neu")
        eq("unlinked", [e.tidalId, e.autoSync, e.snapshot, e.syncedAt], ["", false, [], 0])
        eq("a missing playlist is null", st.getEntry("gibt es nicht"), null)

        openDb().transaction(function(tx) { tx.executeSql("DROP TABLE IF EXISTS playlists") })
        console.log(failures === 0 ? "PASS" : "FAIL (" + failures + ")")
        Qt.exit(failures === 0 ? 0 : 1)
    }
}
