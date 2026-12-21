// Claude Generated
// Offline test of Client.continuation (keep playing after the queue). Run: test/run_continue_test.sh
import QtQuick 2.0
import "../qml/rest/TidalRest.js" as Rest
import "../qml/components/continueweights.js" as CW

Item {
    property int failures: 0
    function eq(label, got, want) {
        var ok = JSON.stringify(got) === JSON.stringify(want)
        if (!ok) failures++
        console.log((ok ? "ok   " : "FAIL ") + label + (ok ? "" : "  got " + JSON.stringify(got) + "  want " + JSON.stringify(want)))
    }
    function tr(ids) { var o = []; for (var i = 0; i < ids.length; i++) o.push({ trackid: String(ids[i]) }); return o }
    function ids(tracks) { var o = []; for (var i = 0; i < tracks.length; i++) o.push(tracks[i].trackid); return o }
    function fixed(v) { return function() { return v } }

    function make() {
        var c = new Rest.Client({ http: function() {} })
        c.calls = []
        c.trackRadio = function(id, cb) { c.calls.push("radio:" + id); cb(null, tr([1, 2, 3, 4])) }
        c.similarArtists = function(id, cb) { c.calls.push("similar:" + id); cb(null, [{ artistid: "a9" }, { artistid: "a8" }]) }
        c.artistTopTracks = function(id, cb) { c.calls.push("top:" + id); cb(null, tr([10, 11])) }
        c.artistAlbums = function(id, cb) { c.calls.push("albums:" + id); cb(null, [{ albumid: 5 }, { albumid: 6 }]) }
        c.albumTracks = function(id, cb) { c.calls.push("album:" + id); cb(null, tr([20, 21, 22])) }
        c.pageItems = function(p, x, cb) { c.calls.push("page"); cb(null, [{ kind: "mix", info: { mixid: "m1" } }, { kind: "artist", info: {} }]) }
        c.mix = function(id, cb) { c.calls.push("mix:" + id); cb(null, { tracks: tr([30, 31]) }) }
        c.userPlaylists = function(cb) { c.calls.push("userPlaylists"); cb(null, [{ playlistid: "p0", num_tracks: 0 }, { playlistid: "p1", num_tracks: 4 }]) }
        c.playlistTracks = function(id, cb) { c.calls.push("pl:" + id); cb(null, tr([40, 41])) }
        c.homeItems = function(cb) { c.calls.push("home"); cb(null, [{ kind: "track", info: {} }, { kind: "album", info: { albumid: 7 } }]) }
        return c
    }
    function run(c, spec, rnd) {
        var out = null
        c.continuation(spec, function(err, tracks, kind) { out = { err: err, ids: ids(tracks), kind: kind } }, rnd || fixed(0))
        return out
    }
    property var seed: ({ trackid: "1", artistid: "a1", albumid: 5 })

    Component.onCompleted: {
        var c, r
        c = make(); r = run(c, { kinds: ["radio"], seed: seed })
        eq("radio: track radio of the last track", [r.ids, r.kind], [["1", "2", "3", "4"], "radio"])

        c = make(); r = run(c, { kinds: ["radio"], seed: seed, exclude: { "1": true, "3": true } })
        eq("radio: excluded tracks do not come back", r.ids, ["2", "4"])

        c = make(); r = run(c, { kinds: ["radio"], seed: seed, count: 2 })
        eq("count limits the result", r.ids, ["1", "2"])

        c = make(); r = run(c, { kinds: ["similar"], seed: seed })
        eq("similar: top tracks of a similar artist", [r.ids, c.calls], [["10", "11"], ["similar:a1", "top:a9"]])

        c = make(); r = run(c, { kinds: ["albums"], seed: seed })
        eq("albums: another album of the artist, not the current one", [r.ids, c.calls[1]], [["20", "21", "22"], "album:6"])

        c = make(); r = run(c, { kinds: ["stations"], seed: seed })
        eq("stations: tracks of a radio mix", [r.ids, c.calls], [["30", "31"], ["page", "mix:m1"]])

        c = make(); r = run(c, { kinds: ["playlists"], seed: seed })
        eq("playlists: an own playlist that has tracks", [r.ids, c.calls[1]], [["40", "41"], "pl:p1"])

        c = make(); r = run(c, { kinds: ["suggestions"], seed: seed })
        eq("suggestions: an album/playlist/mix from the home feed", r.ids, ["20", "21", "22"])

        c = make(); c.trackRadio = function(id, cb) { cb(null, tr([1])) }
        r = run(c, { kinds: ["radio", "stations"], seed: seed, exclude: { "1": true } }, fixed(0.99))
        eq("a source without new tracks is skipped for the next one", [r.ids, r.kind], [["30", "31"], "stations"])

        c = make(); r = run(c, { kinds: ["similar", "albums"], seed: { trackid: "1" } })
        eq("no artist known: those sources give nothing, no error", [r.err, r.ids], [null, []])

        c = make(); c.trackRadio = function(id, cb) { cb({ status: 500, message: "boom" }) }
        r = run(c, { kinds: ["radio"], seed: seed })
        eq("an error with no other source is reported", [r.err && r.err.status, r.ids], [500, []])

        c = make(); r = run(c, { kinds: ["nonsense"], seed: seed })
        eq("unknown kinds are ignored", [r.ids, r.kind], [[], ""])

        c = make(); r = run(c, { kinds: ["radio"], seed: seed, shuffle: true }, fixed(0))
        eq("shuffle keeps the same tracks", r.ids.slice().sort(), ["1", "2", "3", "4"])

        c = make()
        c.trackRadio = function(id, cb) { cb(null, tr([1, 1, 2])) }
        r = run(c, { kinds: ["radio"], seed: seed })
        eq("duplicates inside one answer are dropped", r.ids, ["1", "2"])

        // shares
        c = make(); r = run(c, { kinds: ["radio", "albums", "stations"], weights: { radio: 10, albums: 70, stations: 20 }, seed: seed }, fixed(0.5))
        eq("weights: the heaviest source comes first when the draw falls into its share", r.kind, "albums")
        c = make(); r = run(c, { kinds: ["radio", "albums", "stations"], weights: { radio: 10, albums: 70, stations: 20 }, seed: seed }, fixed(0.05))
        eq("weights: a draw at the start picks the first listed", r.kind, "radio")
        c = make(); r = run(c, { kinds: ["radio", "albums"], weights: { radio: 0, albums: 100 }, seed: seed }, fixed(0))
        eq("weights: a source with share 0 is never used", r.kind, "albums")
        c = make(); r = run(c, { kinds: ["radio"], weights: { radio: 0 }, seed: seed })
        eq("weights: all zero gives nothing", [r.ids, r.kind], [[], ""])
        var counts = { radio: 0, albums: 0 }, k, n = 600, seq = 0
        function lcg() { seq = (seq * 1103515245 + 12345) % 2147483648; return seq / 2147483648 }
        for (k = 0; k < n; k++) { c = make(); r = run(c, { kinds: ["radio", "albums"], weights: { radio: 25, albums: 75 }, seed: seed }, lcg); counts[r.kind]++ }
        eq("weights: 25/75 over " + n + " draws comes out near that", counts.albums > 0.68 * n && counts.albums < 0.82 * n, true)

        // continueweights.js
        eq("parse: default is 50/50", CW.parse(""), { radio: 50, similar: 50, albums: 0, stations: 0, playlists: 0, suggestions: 0 })
        eq("parse: round trip", CW.serialize(CW.parse("radio:40,similar:30,albums:30")), "radio:40,similar:30,albums:30,stations:0,playlists:0,suggestions:0")
        eq("parse: values are brought to 100", CW.parse("radio:1,similar:1,albums:1"), { radio: 34, similar: 33, albums: 33, stations: 0, playlists: 0, suggestions: 0 })
        eq("parse: junk is ignored", CW.parse("bogus:5,radio:x,albums:100").albums, 100)
        var w = CW.parse("radio:40,similar:30,albums:30")
        var w2 = CW.setShare(w, "radio", 70)
        eq("setShare: the others share the rest in proportion", [w2.radio, w2.similar, w2.albums, w2.radio + w2.similar + w2.albums + w2.stations + w2.playlists + w2.suggestions], [70, 15, 15, 100])
        w2 = CW.setShare(CW.parse("radio:100"), "similar", 40)
        eq("setShare: others at 0 share it equally", [w2.similar, w2.radio], [40, 60])
        w2 = CW.setShare(CW.parse("radio:100"), "radio", 100)
        eq("setShare: 100 leaves the others at 0", w2.similar + w2.albums + w2.stations + w2.playlists + w2.suggestions, 0)
        w2 = CW.setShare(w, "stations", 0)
        eq("setShare: 0 on a source that had 0 changes nothing", w2.radio + w2.similar + w2.albums, 100)
        eq("evenly: sums to 100", (function() { var e = CW.evenly(), s = 0; for (var q in e) s += e[q]; return s })(), 100)
        eq("active: biggest first", CW.active(CW.parse("radio:20,similar:50,albums:30")), ["similar", "albums", "radio"])

        console.log(failures === 0 ? "PASS" : "FAIL (" + failures + ")")
        Qt.quit()
    }
}
