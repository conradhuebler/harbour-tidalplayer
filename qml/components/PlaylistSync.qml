// Claude Generated
//
// Keeps a playlist on the device and a playlist on Tidal in step.
//
//   upload(name, auto)             device playlist -> new Tidal playlist, linked
//   download(tidalId, title, link) Tidal playlist -> new device playlist (linked or not)
//   sync(name)                     linked playlist: three-way merge (see playlistmerge.js)
//   createRemote(title, ids)       new Tidal playlist with these tracks, nothing kept on the device
//   syncAll(autoOnly)              every linked playlist, or only those with auto-sync
//
// One job runs at a time; each step waits for the answer of the backend (a
// signal on tidalApi) and gives up after 30 s. Playlists with auto-sync are
// synchronised after login, every ten minutes, and a few seconds after either
// side changed.
//
// Safety: Tidal answering with an empty list for a playlist that was not empty
// is treated as a failed request, never as "everything was removed". Automatic
// runs also refuse to remove more than half of a playlist.
import QtQuick 2.0
import "playlistmerge.js" as Merge

Item {
    id: root

    property bool busy: current !== null
    property var current: null            // {kind, name, ...} of the running job
    property var queue: []                // waiting jobs
    property string statusText: ""        // for pages that want to show progress

    signal finished(string name, var summary)
    // A manual run would remove many tracks on one side: the user is asked first (answer with confirm()).
    signal confirmRequested(string name, int removeOnDevice, int removeOnTidal)
    // important: worth telling the user. A failed automatic run (no network, ...) is not,
    // unless it stopped because it would have deleted most of a playlist.
    signal failed(string name, string message, bool important)

    readonly property int chunkSize: 100
    property int autoDelay: 4000          // quiet period before an automatic sync (ms)
    property int waitTimeout: 30000       // how long a step waits for Tidal before the job fails (ms)

    // ---- public API ----------------------------------------------------------------

    function upload(name, autoSync)   { _enqueue({ kind: "upload", name: name, auto: !!autoSync }) }
    function download(tidalId, title, link, autoSync) {
        _enqueue({ kind: "download", name: title, tidalId: String(tidalId), link: !!link, auto: !!autoSync })
    }
    function sync(name)               { _enqueue({ kind: "sync", name: name, auto: false }) }
    function createRemote(title, ids) { _enqueue({ kind: "create", name: title, ids: ids }) }
    // quiet run, as the automatic ones: nothing is announced unless it fails in a way that matters
    function syncQuiet(name)          { _enqueue({ kind: "sync", name: name, auto: true }) }
    // the answer to confirmRequested
    function confirm(ok)              { _arrived("confirm", "", ok) }

    // Runs of "all" keep the safety guard that automatic runs have: nobody confirms them one by one.
    function syncAll(autoOnly) {
        var list = playlistStorage.listForUi()
        for (var i = 0; i < list.length; i++) {
            if (list[i].tidalId === "") continue
            if (autoOnly && !list[i].autoSync) continue
            _enqueue({ kind: "sync", name: list[i].name, auto: !!autoOnly, guard: true })
        }
    }

    // changes on the device not yet on Tidal, for "n changes pending" labels
    function pendingChanges(entry) {
        return entry.tidalId === "" ? 0 : Merge.pendingLocal(entry.snapshot, entry.tracks)
    }

    // ---- job runner ----------------------------------------------------------------

    function _enqueue(job) {
        // the same sync twice in the queue is pointless
        if (job.kind === "sync") {
            if (current && current.kind === "sync" && current.name === job.name) return
            for (var i = 0; i < queue.length; i++)
                if (queue[i].kind === "sync" && queue[i].name === job.name) return
        }
        var q = queue.slice()
        q.push(job)
        queue = q
        _next()
    }

    function _next() {
        if (current !== null || queue.length === 0) return
        if (!tidalApi.loginTrue) {              // nothing can run before the login
            var held = queue
            queue = []
            for (var i = 0; i < held.length; i++) failed(held[i].name, qsTr("Log in to Tidal first"), !held[i].auto)
            return
        }
        var q = queue.slice()
        current = q.shift()
        queue = q
        statusText = current.name
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("PlaylistSync: start", current.kind, current.name)
        if (current.kind === "upload") _uploadStart()
        else if (current.kind === "create") _createStart()
        else if (current.kind === "download") _downloadStart()
        else _syncStart()
    }

    function _done(summary) {
        waiting = null
        waitTimer.stop()
        var job = current
        current = null
        statusText = ""
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("PlaylistSync: done", job.kind, job.name, JSON.stringify(summary))
        summary.kind = job.kind
        summary.auto = job.auto
        finished(job.name, summary)
        if (summary.followUp)          // the user edited the playlist while this ran: send that on
            _enqueue({ kind: "sync", name: job.name, auto: job.auto })
        else
            _next()
    }

    function _fail(message, important) {
        waiting = null
        waitTimer.stop()
        var job = current
        current = null
        statusText = ""
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("PlaylistSync: failed", job ? job.kind + " " + job.name : "", message)
        if (job) failed(job.name, message, important !== undefined ? important : !job.auto)
        _next()
    }

    // ---- waiting for the backend ---------------------------------------------------------

    // {kind: "ids"|"added"|"changed"|"created", id: playlist id ("" for created), handler: function(data)}
    property var waiting: null

    // `title` is for "created": the answer must be for the playlist this job asked for.
    function _await(kind, id, handler, title) {
        waiting = { kind: kind, id: id, handler: handler, title: title }
        waitTimer.restart()
    }

    function _arrived(kind, id, data) {
        if (!waiting || waiting.kind !== kind || waiting.id !== id) return
        // a late answer to the request of a job that has already failed
        if (kind === "created" && waiting.title !== undefined && data && data.title !== waiting.title) return
        var w = waiting
        waiting = null
        waitTimer.stop()
        try {
            w.handler(data)
        } catch (e) {
            // an answer the job cannot use must not leave the runner waiting for nothing
            root._fail(qsTr("Unexpected answer from Tidal"))
        }
    }

    Timer {
        id: waitTimer
        interval: root.waitTimeout
        onTriggered: root._fail(qsTr("No answer from Tidal. Your changes stay on this device and are sent next time."))
    }

    Connections {
        target: tidalApi

        onPlaylistTrackIds: root._arrived("ids", playlistId, ids)
        onPlaylistTracksAdded: root._arrived("added", playlistId, { added: added, requested: requested })
        onPlaylistChanged: {
            root._arrived("changed", playlistId, null)
            root._tidalSideChanged(playlistId)
        }
        onPlaylistCreated: root._arrived("created", "", playlist_info)
        onPlaylistFailed: {
            if (root.waiting && (root.waiting.id === playlistId
                    || (root.waiting.kind === "created" && playlistId === ""))) {
                if (root.current && root.current.kind === "sync" && (message.indexOf("404") >= 0))
                    root._fail(qsTr("This playlist no longer exists on Tidal. Stop synchronizing in the playlist settings."), true)
                else
                    root._fail(message)
            }
        }

        onLoginTrueChanged: {
            if (tidalApi.loginTrue) loginSyncTimer.start()
        }
    }

    // ---- upload ----------------------------------------------------------------------------

    function _chunks(ids) {
        var out = []
        for (var i = 0; i < ids.length; i += chunkSize) out.push(ids.slice(i, i + chunkSize))
        return out
    }

    // adds `ids` to the Tidal playlist chunk by chunk; calls done(addedTotal)
    function _addAll(tidalId, ids, done) {
        var chunks = _chunks(ids)
        var addedTotal = 0
        function step(i) {
            if (i >= chunks.length) { done(addedTotal); return }
            root._await("added", tidalId, function(r) {
                addedTotal += r.added
                step(i + 1)
            })
            tidalApi.addTracksToPlaylist(tidalId, chunks[i])
        }
        step(0)
    }

    function _uploadStart() {
        var job = current
        var entry = playlistStorage.getEntry(job.name)
        if (!entry) { _fail(qsTr("Playlist not found")); return }
        if (entry.tidalId !== "") { _fail(qsTr("Already linked to a Tidal playlist")); return }
        _await("created", "", function(info) {
            var tidalId = info.playlistid
            // Linked at once, with nothing agreed yet: should a chunk fail, the playlist that now exists
            // on Tidal is not forgotten and a second upload does not make another one. A later
            // synchronisation fills it.
            playlistStorage.linkPlaylist(job.name, tidalId, [], job.auto)
            root._addAll(tidalId, entry.tracks, function(addedTotal) {
                // what Tidal really holds (unavailable tracks are skipped by the server)
                root._await("ids", tidalId, function(ids) {
                    var after = Merge.applyLocalEdits(entry.tracks, playlistStorage.getEntry(job.name).tracks, ids)
                    playlistStorage.markSynced(job.name, ids, after.tracks)
                    root._done({ total: ids.length, pushedAdded: addedTotal, followUp: after.edited,
                                 skipped: entry.tracks.length - ids.length, tidalId: tidalId })
                })
                tidalApi.getPlaylistTrackIds(tidalId)
            })
        }, job.name)
        tidalApi.createPlaylist(job.name, "")
    }

    // ---- create on Tidal only ------------------------------------------------------------------

    function _createStart() {
        var job = current
        _await("created", "", function(info) {
            var tidalId = info.playlistid
            root._addAll(tidalId, job.ids, function(addedTotal) {
                root._done({ total: addedTotal, pushedAdded: addedTotal,
                             skipped: job.ids.length - addedTotal, tidalId: tidalId })
            })
        }, job.name)
        tidalApi.createPlaylist(job.name, "")
    }

    // ---- download ----------------------------------------------------------------------------

    function _freeName(wanted) {
        var name = wanted === "" ? qsTr("Playlist") : wanted
        if (!playlistStorage.getEntry(name)) return name
        for (var n = 2; n < 100; n++)
            if (!playlistStorage.getEntry(name + " (" + n + ")")) return name + " (" + n + ")"
        return name + " (" + Date.now() + ")"
    }

    function _downloadStart() {
        var job = current
        var existing = playlistStorage.findByTidalId(job.tidalId)
        if (existing !== "") { _fail(qsTr("“%1” is already on this device").arg(existing)); return }
        _await("ids", job.tidalId, function(ids) {
            var name = root._freeName(job.name)
            playlistStorage.savePlaylist(name, ids, 0)
            if (job.link) {
                playlistStorage.linkPlaylist(name, job.tidalId, ids, job.auto)
                playlistStorage.markSynced(name, ids)
            }
            root._done({ total: ids.length, pulledAdded: ids.length, localName: name, linked: job.link })
        })
        tidalApi.getPlaylistTrackIds(job.tidalId)
    }

    // ---- synchronise a linked playlist -------------------------------------------------------

    function _syncStart() {
        var job = current
        var entry = playlistStorage.getEntry(job.name)
        if (!entry) { _fail(qsTr("Playlist not found")); return }
        if (entry.tidalId === "") { _fail(qsTr("Not linked to a Tidal playlist")); return }
        var tidalId = entry.tidalId

        _await("ids", tidalId, function(remote) {
            // an empty answer for a playlist that had tracks is a failed request, not a deletion
            if (remote.length === 0 && entry.snapshot.length > 0) {
                root._fail(qsTr("Tidal returned an empty list. Nothing was changed. If you emptied the playlist on Tidal on purpose, stop synchronizing in the playlist settings."), true)
                return
            }
            var m = Merge.merge(entry.snapshot, entry.tracks, remote)

            if (m.inSync) {
                playlistStorage.markSynced(job.name, m.merged)
                root._done({ total: m.merged.length, already: true,
                             pushedAdded: 0, pushedRemoved: 0, pulledAdded: 0, pulledRemoved: 0 })
                return
            }

            // An automatic run does not delete most of a playlist on either side: that is
            // more likely a damaged list than a decision. The user can still do it by hand.
            var bigLoss = Math.max(m.localRemoved.length, m.removeFromRemote.length)
            if ((job.auto || job.guard) && bigLoss > 5 && bigLoss * 2 > Math.max(entry.snapshot.length, 1)) {
                root._fail(qsTr("Automatic synchronization of “%1” stopped: it would remove %2 of %3 tracks. Open the playlist and choose Synchronize now to review.")
                           .arg(job.name).arg(bigLoss).arg(entry.snapshot.length), true)
                return
            }

            // A run started by hand that would remove most of a playlist asks first.
            var needsConfirm = bigLoss > 5 && bigLoss * 2 > Math.max(entry.snapshot.length, 1)

            var summary = { pushedAdded: m.addToRemote.length, pushedRemoved: m.removeFromRemote.length,
                            pulledAdded: m.localAdded.length, pulledRemoved: m.localRemoved.length,
                            reordered: m.localReordered }

            function finishUp(touchedRemote) {
                function conclude(finalIds) {
                    // edits the user made while this ran stay (and go out with the next run)
                    var now = playlistStorage.getEntry(job.name)
                    var after = now ? Merge.applyLocalEdits(entry.tracks, now.tracks, finalIds)
                                    : { tracks: finalIds, edited: false }
                    playlistStorage.markSynced(job.name, finalIds, after.edited ? after.tracks : undefined)
                    summary.total = finalIds.length
                    summary.followUp = after.edited
                    root._done(summary)
                }
                if (!touchedRemote) { conclude(m.merged); return }
                // what Tidal really holds now is the truth (it may have skipped tracks)
                root._await("ids", tidalId, conclude)
                tidalApi.getPlaylistTrackIds(tidalId)
            }

            function addStep() {
                if (m.addToRemote.length === 0) { finishUp(m.removeFromRemote.length > 0); return }
                root._addAll(tidalId, m.addToRemote, function(addedTotal) {
                    summary.pushedAdded = addedTotal
                    summary.skipped = m.addToRemote.length - addedTotal
                    finishUp(true)
                })
            }

            function run() {
                if (m.removeFromRemote.length > 0) {
                    root._await("changed", tidalId, addStep)
                    tidalApi.removeTracksFromPlaylist(tidalId, m.removeFromRemote)
                } else {
                    addStep()
                }
            }

            if (needsConfirm) {
                root._await("confirm", "", function(ok) {
                    if (!ok) { root._fail(qsTr("Cancelled"), false); return }
                    run()
                })
                waitTimer.stop()             // the user takes the time they need
                root.confirmRequested(job.name, m.localRemoved.length, m.removeFromRemote.length)
            } else {
                run()
            }
        })
        tidalApi.getPlaylistTrackIds(tidalId)
    }

    // ---- automatic triggers ---------------------------------------------------------------

    property var autoPending: ({})        // names waiting for the quiet period

    function requestAuto(name) {
        var entry = playlistStorage.getEntry(name)
        if (!entry || entry.tidalId === "" || !entry.autoSync) return
        var p = autoPending
        p[name] = true
        autoPending = p
        autoTimer.restart()
    }

    Timer {
        id: autoTimer
        interval: root.autoDelay
        onTriggered: {
            var names = Object.keys(root.autoPending)
            root.autoPending = ({})
            for (var i = 0; i < names.length; i++)
                root._enqueue({ kind: "sync", name: names[i], auto: true })
        }
    }

    // the user (or a sync) changed the device side
    Connections {
        target: playlistStorage
        onPlaylistEdited: {
            // our own job writes the playlist too: that is not a reason to start another one
            if (root.current && root.current.name === name) return
            root.requestAuto(name)
        }
    }

    // something changed the playlist on the Tidal side through this app
    function _tidalSideChanged(tidalId) {
        if (busy) return
        var name = playlistStorage.findByTidalId(tidalId)
        if (name !== "") requestAuto(name)
    }

    Timer {
        id: loginSyncTimer
        interval: 6000                 // let the home screen load first
        onTriggered: root.syncAll(true)
    }

    // changes made on other devices only show up by asking
    Timer {
        interval: 10 * 60 * 1000
        repeat: true
        running: tidalApi.loginTrue
        onTriggered: root.syncAll(true)
    }
}
