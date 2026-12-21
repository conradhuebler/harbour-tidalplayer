// Claude Generated
//
// Three-way merge of a playlist that exists on the device and on Tidal.
//
//   base   = track ids at the last synchronisation (what both sides once agreed on)
//   local  = track ids on the device now
//   remote = track ids on Tidal now
//
// What each side did since `base` is compared, not the two lists with each other:
// a track missing on one side is a removal only if it was in `base`, otherwise
// the other side simply has something new. The merged list keeps Tidal's order
// (it cannot be reordered through the API without risk), appends what is new on
// the device, and drops what either side removed. Tracks are treated as a set:
// a track that is in a playlist twice counts once.
//
// Plain ES5, no dependencies, so it can be tested without a phone.
.pragma library

function uniq(ids) {
    var seen = {}, out = [], i, id
    for (i = 0; i < (ids ? ids.length : 0); i++) {
        id = String(ids[i])
        if (!seen[id]) { seen[id] = true; out.push(id) }
    }
    return out
}

function toSet(ids) {
    var s = {}, i
    for (i = 0; i < ids.length; i++) s[ids[i]] = true
    return s
}

function minus(a, setB) {
    var out = [], i
    for (i = 0; i < a.length; i++) if (!setB[a[i]]) out.push(a[i])
    return out
}

function sameList(a, b) {
    if (a.length !== b.length) return false
    for (var i = 0; i < a.length; i++) if (a[i] !== b[i]) return false
    return true
}

// -> {
//   merged:       final list, for the device and (afterwards) for Tidal
//   addToRemote:  ids to add on Tidal (in the order they are appended)
//   removeFromRemote: ids to remove on Tidal
//   localAdded / localRemoved:  what changes on the device
//   remoteAdded / remoteRemoved: what changes on Tidal (the same two lists, counted)
//   localReordered: device order differs from the merged order
//   inSync: nothing to do on either side
// }
function merge(base, local, remote) {
    base = uniq(base); local = uniq(local); remote = uniq(remote)
    var baseSet = toSet(base), localSet = toSet(local), remoteSet = toSet(remote)

    var removedLocally = minus(base, localSet)            // in base, gone on the device
    var addedLocally = minus(local, baseSet)              // new on the device
    var removedLocallySet = toSet(removedLocally)

    var merged = minus(remote, removedLocallySet)         // Tidal's order, minus device removals
    var mergedSet = toSet(merged)
    var appended = []
    var i
    for (i = 0; i < addedLocally.length; i++) {
        if (!mergedSet[addedLocally[i]]) { merged.push(addedLocally[i]); mergedSet[addedLocally[i]] = true }
        if (!remoteSet[addedLocally[i]]) appended.push(addedLocally[i])
    }
    mergedSet = toSet(merged)

    var removeFromRemote = []
    for (i = 0; i < removedLocally.length; i++)
        if (remoteSet[removedLocally[i]]) removeFromRemote.push(removedLocally[i])

    var localAdded = minus(merged, localSet)
    var localRemoved = minus(local, mergedSet)
    var keptLocal = minus(local, toSet(localRemoved))      // the device's own order, minus removals
    // the order of what the device already has, against the merged order of the same tracks
    var reordered = !sameList(keptLocal, minus(merged, toSet(localAdded)))

    return {
        merged: merged,
        addToRemote: appended,
        removeFromRemote: removeFromRemote,
        localAdded: localAdded,
        localRemoved: localRemoved,
        remoteAdded: appended,
        remoteRemoved: removeFromRemote,
        localReordered: reordered,
        inSync: appended.length === 0 && removeFromRemote.length === 0
                && localAdded.length === 0 && localRemoved.length === 0 && !reordered
    }
}

// The user edited the device playlist while a synchronisation was running. `startTracks` is
// what the job started from, `nowTracks` what the playlist holds now, `agreed` what the job
// concluded. The edits made meanwhile are put on top of the agreed list, so they are neither
// lost nor undone; `edited` tells that another run is needed to send them on.
function applyLocalEdits(startTracks, nowTracks, agreed) {
    startTracks = uniq(startTracks); nowTracks = uniq(nowTracks); agreed = uniq(agreed)
    var removed = minus(startTracks, toSet(nowTracks))
    var added = minus(nowTracks, toSet(startTracks))
    if (removed.length === 0 && added.length === 0) return { tracks: agreed, edited: false }
    var tracks = minus(agreed, toSet(removed))
    var have = toSet(tracks)
    for (var i = 0; i < added.length; i++) if (!have[added[i]]) { tracks.push(added[i]); have[added[i]] = true }
    return { tracks: tracks, edited: true }
}

// How the device list differs from the last agreed state (for "n changes pending").
function pendingLocal(base, local) {
    base = uniq(base); local = uniq(local)
    return minus(local, toSet(base)).length + minus(base, toSet(local)).length
}
