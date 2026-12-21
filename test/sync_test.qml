// Claude Generated
// Test of PlaylistSync against an in-memory stand-in for Tidal and the real
// PlaylistStorage (qml6's LocalStorage). Run: test/run_sync_test.sh
import QtQuick 2.0
import QtQuick.LocalStorage 2.0
import "../qml/components"

Item {
    id: applicationWindow
    property var settings: ({ debugLevel: 0 })
    property int failures: 0
    property int halfBefore: 0

    QtObject {
        id: playlistManager
        signal listChanged()
        signal clearList()
        property int size: 0
        property int currentIndex: 0
    }

    // ---- a minimal Tidal: playlists in memory, answers like the real backend (asynchronously) ----
    Item {
        id: tidalApi
        property bool loginTrue: true
        signal playlistTrackIds(string playlistId, var ids)
        signal playlistTracksAdded(string playlistId, int added, int requested)
        signal playlistChanged(string playlistId)
        signal playlistCreated(var playlist_info)
        signal playlistFailed(string playlistId, string message)

        property var remote: ({})        // uuid -> [ids]
        property int counter: 0
        property int addCalls: 0
        property string failNext: ""     // "ids" | "add" | "create" | "remove": the next such request fails
        property bool emptyIds: false    // answer getPlaylistTrackIds with []
        property bool badIds: false      // answer getPlaylistTrackIds with something unusable
        property bool notFound: false    // answer with a 404 for a playlist that is gone
        property string createTitleOverride: ""   // creates a playlist under another title (a late answer of another job)
        property int delayMs: 1
        property var unavailable: ({})   // ids the server skips when adding

        property var pending: []
        Timer { id: pump; interval: tidalApi.delayMs; onTriggered: { var f = tidalApi.pending.shift(); if (f) f(); if (tidalApi.pending.length) pump.start() } }
        function later(f) { var p = pending; p.push(f); pending = p; if (!pump.running) pump.start() }

        function createPlaylist(title, description) {
            later(function() {
                if (failNext === "create") { failNext = ""; playlistFailed("", "create failed"); return }
                var id = "uuid-" + (++counter)
                remote[id] = []
                playlistCreated({ playlistid: id, title: createTitleOverride !== "" ? createTitleOverride : title, own: true })
            })
        }
        function addTracksToPlaylist(id, ids) {
            addCalls++
            later(function() {
                if (failNext === "add") { failNext = ""; playlistFailed(id, "add failed"); return }
                var list = remote[id], added = 0
                for (var i = 0; i < ids.length; i++) {
                    var s = String(ids[i])
                    if (unavailable[s] || list.indexOf(s) >= 0) continue
                    list.push(s); added++
                }
                playlistTracksAdded(id, added, ids.length)
                playlistChanged(id)
            })
        }
        function removeTracksFromPlaylist(id, ids) {
            later(function() {
                if (failNext === "remove") { failNext = ""; playlistFailed(id, "remove failed"); return }
                var set = {}
                for (var i = 0; i < ids.length; i++) set[String(ids[i])] = true
                remote[id] = remote[id].filter(function(x) { return !set[x] })
                playlistChanged(id)
            })
        }
        function getPlaylistTrackIds(id) {
            later(function() {
                if (failNext === "ids") { failNext = ""; playlistFailed(id, "ids failed"); return }
                if (notFound || remote[id] === undefined) { playlistFailed(id, "HTTP 404: Playlist not found"); return }
                playlistTrackIds(id, badIds ? undefined : (emptyIds ? [] : remote[id].slice()))
            })
        }
    }

    PlaylistStorage { id: playlistStorage }
    PlaylistSync { id: playlistSync; autoDelay: 60 }

    property var last: ({})
    property bool confirmAnswer: true
    property var confirmAsked: null
    Connections {
        target: playlistSync
        onConfirmRequested: {
            applicationWindow.confirmAsked = { name: name, device: removeOnDevice, tidal: removeOnTidal }
            confirmReply.start()
        }
    }
    Timer { id: confirmReply; interval: 5; onTriggered: playlistSync.confirm(applicationWindow.confirmAnswer) }
    Timer {
        id: editTimer
        property string target: ""
        interval: 15            // lands while the first request of the sync (40 ms) is out
        onTriggered: {
            var e = playlistStorage.getEntry(target)
            playlistStorage.setTracks(target, e.tracks.filter(function(x) { return x !== "3" }))
        }
    }
    property int finishedCount: 0
    property int failedCount: 0
    Connections {
        target: playlistSync
        onFinished: { applicationWindow.last = { ok: true, name: name, s: summary }; applicationWindow.finishedCount++ ; stepDone() }
        onFailed: { applicationWindow.last = { ok: false, name: name, message: message, important: important }; applicationWindow.failedCount++; stepDone() }
    }

    function eq(label, got, want) {
        var ok = JSON.stringify(got) === JSON.stringify(want)
        if (!ok) failures++
        console.log((ok ? "ok   " : "FAIL ") + label + (ok ? "" : "  got " + JSON.stringify(got) + "  want " + JSON.stringify(want)))
    }
    function seq(n, from) { var a = []; for (var i = 0; i < n; i++) a.push(String(from + i)); return a }

    Timer {
        id: idleTimer
        property var callback: null
        interval: 30
        repeat: true
        onTriggered: {
            if (playlistSync.busy || playlistSync.queue.length > 0) return
            stop()
            var f = callback
            callback = null
            f()
        }
    }
    function whenIdle(fn) { idleTimer.callback = fn; idleTimer.start() }

    property int stepIndex: 0
    property var steps: []
    property var waitFor: null
    function stepDone() { if (waitFor) { var f = waitFor; waitFor = null; f() } }
    function after(trigger, check) {          // run trigger, then check() once a job has finished or failed
        waitFor = function() { check(); runNext() }
        trigger()
    }
    function runNext() {
        if (stepIndex >= steps.length) { finish(); return }
        steps[stepIndex++]()
    }
    function finish() {
        playlistStorage.getDatabase().transaction(function(tx) { tx.executeSql("DROP TABLE IF EXISTS playlists") })
        console.log(failures === 0 ? "PASS" : "FAIL (" + failures + ")")
        Qt.exit(failures === 0 ? 0 : 1)
    }

    Component.onCompleted: {
        playlistStorage.getDatabase().transaction(function(tx) { tx.executeSql("DROP TABLE IF EXISTS playlists") })
        playlistStorage.initDatabase()
        var T = tidalApi

        steps = [
            function() {   // upload
                playlistStorage.savePlaylist("Mix", ["1","2","3"], 1)
                after(function() { playlistSync.upload("Mix", false) }, function() {
                    var e = playlistStorage.getEntry("Mix")
                    eq("upload: finished", last.ok, true)
                    eq("upload: Tidal holds the tracks", T.remote[e.tidalId], ["1","2","3"])
                    eq("upload: linked, snapshot = tracks", [e.tidalId !== "", e.snapshot, e.tracks], [true, ["1","2","3"], ["1","2","3"]])
                    eq("upload: auto sync is off", e.autoSync, false)
                })
            },
            function() {   // nothing changed
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("sync without changes: already in sync", [last.ok, last.s.already], [true, true])
                })
            },
            function() {   // both sides change
                var e = playlistStorage.getEntry("Mix")
                T.remote[e.tidalId].push("4")                          // Tidal: +4
                playlistStorage.setTracks("Mix", ["1","3","5"])        // device: -2 +5
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("both sides: finished", last.ok, true)
                    eq("both sides: Tidal result", T.remote[e.tidalId], ["1","3","4","5"])
                    eq("both sides: device result", playlistStorage.getEntry("Mix").tracks, ["1","3","4","5"])
                    eq("both sides: summary", [last.s.pushedAdded, last.s.pushedRemoved, last.s.pulledAdded, last.s.pulledRemoved], [1, 1, 1, 0])
                    eq("both sides: snapshot equals tracks", playlistStorage.getEntry("Mix").snapshot, ["1","3","4","5"])
                })
            },
            function() {   // more than one chunk
                var e = playlistStorage.getEntry("Mix")
                T.addCalls = 0
                playlistStorage.setTracks("Mix", ["1","3","4","5"].concat(seq(250, 1000)))
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("250 new tracks: all arrive on Tidal", T.remote[e.tidalId].length, 254)
                    eq("250 new tracks: sent in chunks of 100", T.addCalls, 3)
                    eq("250 new tracks: order kept", T.remote[e.tidalId].slice(4, 7), ["1000","1001","1002"])
                })
            },
            function() {   // a track Tidal does not have
                var e = playlistStorage.getEntry("Mix")
                T.unavailable = { "777": true }
                playlistStorage.setTracks("Mix", playlistStorage.getEntry("Mix").tracks.concat(["777", "778"]))
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("unavailable track: reported as skipped", last.s.skipped, 1)
                    eq("unavailable track: the device list follows Tidal", playlistStorage.getEntry("Mix").tracks.indexOf("777"), -1)
                    eq("unavailable track: the available one arrived", playlistStorage.getEntry("Mix").tracks.indexOf("778") >= 0, true)
                    T.unavailable = ({})
                })
            },
            function() {   // empty answer for a playlist that had tracks
                T.emptyIds = true
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("empty answer: failed, nothing changed", [last.ok, playlistStorage.getEntry("Mix").tracks.length > 100], [false, true])
                    T.emptyIds = false
                })
            },
            function() {   // request fails in the middle: the playlist is left as it was, the next job still runs
                playlistStorage.setTracks("Mix", playlistStorage.getEntry("Mix").tracks.concat(["900"]))
                T.failNext = "add"
                var before = playlistStorage.getEntry("Mix").snapshot.length
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("failed add: failed", last.ok, false)
                    eq("failed add: snapshot untouched, change still pending", [playlistStorage.getEntry("Mix").snapshot.length, playlistSync.pendingChanges(playlistStorage.getEntry("Mix"))], [before, 1])
                    eq("failed add: queue is free again", playlistSync.busy, false)
                })
            },
            function() {   // retry succeeds
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("retry: finished, pending is gone", [last.ok, playlistSync.pendingChanges(playlistStorage.getEntry("Mix"))], [true, 0])
                })
            },
            function() {   // automatic run refuses mass removal, manual one does it
                var e = playlistStorage.getEntry("Mix")
                playlistStorage.setTracks("Mix", ["1","3"])
                playlistStorage.setAutoSync("Mix", true)
                waitFor = null
                // the storage edit above also scheduled an automatic sync: wait for it
                var wasFailed = failedCount
                waitFor = function() {
                    eq("automatic run: refuses to remove most of the playlist, and says so", [last.ok, last.name, last.important], [false, "Mix", true])
                    eq("automatic run: Tidal untouched", T.remote[e.tidalId].length > 100, true)
                    after(function() { playlistSync.sync("Mix") }, function() {
                        eq("manual run: does it", [last.ok, T.remote[e.tidalId]], [true, ["1","3"]])
                    })
                }
                playlistStorage.setTracks("Mix", ["1","3"])    // triggers the automatic run
            },
            function() {   // automatic sync after a device edit
                var e = playlistStorage.getEntry("Mix")
                waitFor = function() {
                    eq("auto sync: ran by itself after the edit", [last.ok, last.s.auto], [true, true])
                    eq("auto sync: Tidal has the new track", T.remote[e.tidalId], ["1","3","42"])
                    runNext()
                }
                playlistStorage.setTracks("Mix", ["1","3","42"])
            },
            function() {   // download, name clash, link
                T.remote["uuid-x"] = ["7","8","9"]
                after(function() { playlistSync.download("uuid-x", "Mix", true, false) }, function() {
                    eq("download: second playlist gets a free name", [last.ok, last.s.localName], [true, "Mix (2)"])
                    var e = playlistStorage.getEntry("Mix (2)")
                    eq("download: linked and equal", [e.tidalId, e.tracks, e.snapshot], ["uuid-x", ["7","8","9"], ["7","8","9"]])
                })
            },
            function() {   // download again is refused
                after(function() { playlistSync.download("uuid-x", "Mix", true, false) }, function() {
                    eq("download twice: refused", last.ok, false)
                })
            },
            function() {   // plain copy, not linked
                T.remote["uuid-y"] = ["5"]
                after(function() { playlistSync.download("uuid-y", "Kopie", false, false) }, function() {
                    var e = playlistStorage.getEntry("Kopie")
                    eq("copy: not linked", [e.tidalId, e.tracks], ["", ["5"]])
                })
            },
            function() {   // create on Tidal only
                after(function() { playlistSync.createRemote("Nur Tidal", ["1","2"]) }, function() {
                    eq("create on Tidal: tracks there, nothing on the device", [T.remote[last.s.tidalId], playlistStorage.getEntry("Nur Tidal")], [["1","2"], null])
                })
            },
            function() {   // two jobs in a row run one after the other
                playlistStorage.savePlaylist("A", ["1"], 0)
                playlistStorage.savePlaylist("B", ["2"], 0)
                var done = 0
                waitFor = null
                var counter = finishedCount
                playlistSync.upload("A", false)
                waitFor = function() {
                    waitFor = function() {
                        eq("two uploads queued: both finished in order", [finishedCount - counter, last.name], [2, "B"])
                        runNext()
                    }
                }
                playlistSync.upload("B", false)
            },
            function() {   // upload a playlist to work on
                playlistStorage.savePlaylist("Live", ["1","2","3","4"], 0)
                after(function() { playlistSync.upload("Live", false) }, function() {
                    eq("Live: uploaded", [last.ok, playlistStorage.getEntry("Live").tidalId !== ""], [true, true])
                })
            },
            function() {   // an edit made while the sync of the same playlist runs must survive
                var tid = playlistStorage.getEntry("Live").tidalId
                T.delayMs = 40
                T.remote[tid].push("9")                       // something to do for the sync
                editTimer.target = "Live"
                editTimer.start()                             // while it runs: remove 3
                waitFor = function() {
                    var e = playlistStorage.getEntry("Live")
                    eq("edit during a sync: the removal is not undone", e.tracks.indexOf("3"), -1)
                    // the follow-up run that sends the removal on
                    waitFor = function() {
                        T.delayMs = 1
                        eq("edit during a sync: it reaches Tidal with the follow-up run", T.remote[tid].indexOf("3"), -1)
                        eq("edit during a sync: nothing else lost", T.remote[tid].slice().sort(), ["1","2","4","9"])
                        runNext()
                    }
                }
                playlistSync.sync("Live")
            },
            function() {   // a handler that throws must not leave the runner stuck
                T.badIds = true
                after(function() { playlistSync.sync("Live") }, function() {
                    eq("unusable answer: failed, not stuck", [last.ok, playlistSync.busy], [false, false])
                    T.badIds = false
                })
            },
            function() {   // upload that fails halfway: linked right away
                playlistStorage.savePlaylist("Half", ["1","2"], 0)
                halfBefore = Object.keys(T.remote).length
                T.failNext = "add"
                after(function() { playlistSync.upload("Half", false) }, function() {
                    var e = playlistStorage.getEntry("Half")
                    eq("half upload: failed but linked to the playlist it made", [last.ok, e.tidalId !== "", e.snapshot], [false, true, []])
                    eq("half upload: exactly one playlist was made", Object.keys(T.remote).length, halfBefore + 1)
                })
            },
            function() {   // a second upload is refused instead of making another playlist
                after(function() { playlistSync.upload("Half", false) }, function() {
                    eq("half upload, again: refused, nothing new on Tidal", [last.ok, Object.keys(T.remote).length], [false, halfBefore + 1])
                })
            },
            function() {   // a sync finishes the half upload
                after(function() { playlistSync.sync("Half") }, function() {
                    eq("half upload: a sync finishes it", [last.ok, T.remote[playlistStorage.getEntry("Half").tidalId]], [true, ["1","2"]])
                })
            },
            function() {   // a late answer of another job must not be taken
                playlistStorage.savePlaylist("Late", ["5"], 0)
                T.createTitleOverride = "Somebody else's playlist"
                playlistSync.waitTimeout = 300
                after(function() { playlistSync.upload("Late", false) }, function() {
                    eq("late answer: not taken, the job times out instead", [last.ok, playlistStorage.getEntry("Late").tidalId], [false, ""])
                    T.createTitleOverride = ""
                    playlistSync.waitTimeout = 30000
                })
            },
            function() {   // a playlist that is gone from Tidal says so
                T.notFound = true
                after(function() { playlistSync.sync("Live") }, function() {
                    eq("gone from Tidal: the message tells what to do", [last.ok, last.important, last.message.indexOf("no longer exists") >= 0], [false, true, true])
                    T.notFound = false
                })
            },
            function() {   // "synchronize all" keeps the safety guard: first bring Mix in sync with a large list
                var e = playlistStorage.getEntry("Mix")
                playlistStorage.setAutoSync("Mix", false)
                playlistStorage.setTracks("Mix", T.remote[e.tidalId].concat(seq(20, 3000)))
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("Mix: in sync with 20 more tracks", [last.ok, playlistStorage.getEntry("Mix").tracks.length > 20], [true, true])
                })
            },
            function() {
                playlistStorage.setTracks("Mix", ["1"])            // removes nearly everything
                // every linked playlist runs; look at the result for "Mix"
                var check = function() {
                    if (last.name !== "Mix") { waitFor = check; return }
                    eq("synchronize all: refuses the mass removal, and says so", [last.ok, last.name, last.important], [false, "Mix", true])
                    runNext()
                }
                waitFor = check
                playlistSync.syncAll(false)
            },
            function() {   // by hand, a mass removal asks first: "no" changes nothing
                whenIdle(function() {
                    var e = playlistStorage.getEntry("Mix")
                    var tidalBefore = T.remote[e.tidalId].length
                    confirmAsked = null
                    confirmAnswer = false
                    after(function() { playlistSync.sync("Mix") }, function() {
                        eq("manual mass removal: asked first", confirmAsked !== null && confirmAsked.name === "Mix" && confirmAsked.tidal > 5, true)
                        eq("manual mass removal, answer no: cancelled quietly, nothing changed", [last.ok, last.important, T.remote[e.tidalId].length], [false, false, tidalBefore])
                    })
                })
            },
            function() {   // ... and "yes" does it
                var e = playlistStorage.getEntry("Mix")
                confirmAnswer = true
                after(function() { playlistSync.sync("Mix") }, function() {
                    eq("manual mass removal, answer yes: done", [last.ok, T.remote[e.tidalId]], [true, ["1"]])
                })
            },
            function() {   // failed create leaves nothing linked (first let the queue of the earlier step drain)
                whenIdle(function() {
                    playlistStorage.savePlaylist("C", ["1"], 0)
                    T.failNext = "create"
                    after(function() { playlistSync.upload("C", false) }, function() {
                        eq("failed upload: not linked", [last.ok, playlistStorage.getEntry("C").tidalId], [false, ""])
                    })
                })
            }
        ]
        runNext()
    }
}
