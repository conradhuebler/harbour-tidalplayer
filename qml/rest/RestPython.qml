// Claude Generated
//
// Stand-in for PyOtherSide's `Python` item: the same call() / setHandler()
// surface, served by the Python-free REST backend (TidalBackendRest.qml).
// TidalApi.qml talks to either through `pythonTidal`.
//
//   call("tidal.Tidaler.getAlbumTracks", [id])  ->  backend.getAlbumTracks(id)
//   setHandler("cacheTrack", fn)                ->  backend.cacheTrack.connect(fn)
//
// QML cannot declare signals that start upper-case, so Python's `AlbumofArtist`
// is `albumofArtist` on the backend; both spellings are accepted here.
import QtQuick 2.0

Item {
    id: shim

    property alias backend: be

    TidalBackendRest {
        id: be
        dashDataUrl: true      // Hi-Res as data: URL; checked with GStreamer playbin3 on SFOS 5.2
    }

    function _signal(name) {
        return be[name] || be[name.charAt(0).toLowerCase() + name.slice(1)]
    }

    // cb receives undefined: results arrive through the signals, as with the
    // Python backend (its callbacks only ever logged).
    function call(method, args, cb) {
        var name = String(method).replace(/^tidal\.Tidaler\./, "")
        var fn = be[name]
        if (typeof fn !== "function") {
            console.log("RestPython: no backend function", name)
            return
        }
        fn.apply(be, args || [])
        if (cb) cb(undefined)
    }

    function setHandler(name, handler) {
        var sig = _signal(name)
        if (sig && typeof sig.connect === "function")
            sig.connect(handler)
        // names the REST backend does not emit (legacy per-item signals) are ignored
    }
}
