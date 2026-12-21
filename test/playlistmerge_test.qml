// Claude Generated
// Unit test of qml/components/playlistmerge.js. Run: test/run_merge_test.sh
import QtQuick 2.0
import "../qml/components/playlistmerge.js" as M

Item {
    property int failures: 0
    function eq(label, got, want) {
        var ok = JSON.stringify(got) === JSON.stringify(want)
        if (!ok) failures++
        console.log((ok ? "ok   " : "FAIL ") + label + (ok ? "" : "  got " + JSON.stringify(got) + "  want " + JSON.stringify(want)))
    }

    Component.onCompleted: {
        var r

        r = M.merge(["1","2","3"], ["1","2","3"], ["1","2","3"])
        eq("nothing changed: in sync", r.inSync, true)

        r = M.merge(["1","2"], ["1","2","3"], ["1","2"])
        eq("added on the device: pushed to Tidal", r.addToRemote, ["3"])
        eq("added on the device: merged list", r.merged, ["1","2","3"])
        eq("added on the device: device unchanged", [r.localAdded, r.localRemoved], [[], []])

        r = M.merge(["1","2"], ["1","2"], ["1","2","4"])
        eq("added on Tidal: pulled to the device", r.localAdded, ["4"])
        eq("added on Tidal: nothing to push", [r.addToRemote, r.removeFromRemote], [[], []])
        eq("added on Tidal: merged list", r.merged, ["1","2","4"])

        r = M.merge(["1","2","3"], ["1","3"], ["1","2","3"])
        eq("removed on the device: removed on Tidal", r.removeFromRemote, ["2"])
        eq("removed on the device: merged list", r.merged, ["1","3"])

        r = M.merge(["1","2","3"], ["1","2","3"], ["1","3"])
        eq("removed on Tidal: removed on the device", r.localRemoved, ["2"])
        eq("removed on Tidal: nothing to push", [r.addToRemote, r.removeFromRemote], [[], []])

        r = M.merge(["1","2","3"], ["1","2","3","5"], ["2","3","4"])
        eq("both sides change: merged list (Tidal order, device additions last)", r.merged, ["2","3","4","5"])
        eq("both sides change: pushed", [r.addToRemote, r.removeFromRemote], [["5"], []])
        eq("both sides change: pulled", [r.localAdded, r.localRemoved], [["4"], ["1"]])

        r = M.merge(["1","2","3"], ["1","3"], ["1","2"])
        // 2 was removed on the device but is still on Tidal: it is removed there too;
        // 3 was removed on Tidal and is still on the device: it is removed there too
        eq("each side removed a different track: both stay removed", r.merged, ["1"])
        eq("each side removed a different track: Tidal still has 2", [r.addToRemote, r.removeFromRemote], [[], ["2"]])
        eq("each side removed a different track: the device still has 3", [r.localAdded, r.localRemoved], [[], ["3"]])

        r = M.merge(["1","2"], ["1","2"], ["2","1"])
        eq("reordered on Tidal: device follows the order", r.localReordered, true)
        eq("reordered on Tidal: merged list", r.merged, ["2","1"])

        r = M.merge([], ["7","8"], [])
        eq("first upload (empty base, empty Tidal): everything is pushed", r.addToRemote, ["7","8"])

        r = M.merge([], [], ["7","8"])
        eq("first download (empty base, empty device): everything is pulled", r.localAdded, ["7","8"])

        r = M.merge(["1","2"], ["1","2","2","3"], ["1","2"])
        eq("a track listed twice counts once", r.addToRemote, ["3"])

        r = M.merge(["1"], [1, 2], ["1"])
        eq("numbers and strings are the same id", r.addToRemote, ["2"])

        r = M.merge(["1","2"], ["2","3"], ["1","2","4"])
        eq("local add of a track Tidal also added: pushed list has no duplicate", r.merged, ["2","4","3"])

        r = M.applyLocalEdits(["1","2","3"], ["1","2","3"], ["1","2","3","4"])
        eq("no edit during the job: the agreed list as it is", [r.tracks, r.edited], [["1","2","3","4"], false])
        r = M.applyLocalEdits(["1","2","3"], ["1","3"], ["1","2","3","4"])
        eq("a removal during the job is kept", [r.tracks, r.edited], [["1","3","4"], true])
        r = M.applyLocalEdits(["1","2"], ["1","2","9"], ["1","2","4"])
        eq("an addition during the job is kept", [r.tracks, r.edited], [["1","2","4","9"], true])
        r = M.applyLocalEdits(["1","2"], ["2","9"], ["1","2","4"])
        eq("removal and addition during the job", [r.tracks, r.edited], [["2","4","9"], true])
        eq("pending local changes counted", M.pendingLocal(["1","2"], ["1","3","4"]), 3)
        eq("no pending changes", M.pendingLocal(["1","2"], ["2","1"]), 0)

        console.log(failures === 0 ? "PASS" : "FAIL (" + failures + ")")
        Qt.exit(failures === 0 ? 0 : 1)
    }
}
