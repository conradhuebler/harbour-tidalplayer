// Claude Generated
//
// Python-free replacement for backend/tidal_backend.py. Same signals and the
// same slot names/arguments, so TidalApi.qml and AuthManager.qml run unchanged
// when this object is exposed as the `tidalBackend` context property
// (main.py: --backend rest, or TIDAL_BACKEND=rest).
//
// All network code lives in TidalRest.js (plain ES5, no Python).
import QtQuick 2.0
import "TidalRest.js" as Rest

QtObject {
    id: root

    // ---- signals: identical to TidalBackend ------------------------------
    signal pythonDebugNormal(string message)
    signal pythonDebugInfo(string message)
    signal pythonDebugVerbose(string message)
    signal printConsole(string message)

    signal oauth_login_failed()
    signal oauth_login_success()
    signal oauth_refresh(string access, string refresh, string expiry)
    signal oauth_failed()
    signal get_url(string url)
    signal user_email(string email)
    signal get_token(string type, string access, string refresh, string expiry)

    signal searchFinished()          // end of genericSearch (success or error); Sailfish request queue
    signal loadingStarted()
    signal loadingFinished()
    signal apiError(string message)
    signal error(var info)

    signal cacheTrack(var info)
    signal cacheAlbum(var info)
    signal cacheArtist(var info)
    signal cacheMix(var info)
    signal cachePlaylist(var info)

    signal playlist_load(var info)
    signal playback_info(var info)
    signal playbackFailed(string trackId, string message)   // the stream URL of a track could not be had (unavailable, region, network)

    signal foundTracksBatch(var items)
    signal foundArtistsBatch(var items)
    signal foundAlbumsBatch(var items)
    signal foundPlaylistsBatch(var items)
    signal foundVideosBatch(var items)
    signal foundMixesBatch(var items)

    signal addPersonalPlaylist(var info)
    signal albumTrackAdded(var info)
    signal mixTrackAdded(var info)
    signal playlistTrackAdded(var info)

    signal albumofArtist(var info)
    signal topTrackofArtist(var info)
    signal allTrackofArtist(var info)
    signal artistAllTracksFinished(string artistId, int count)
    signal albumReview(string albumId, string text)
    signal radioTrackofArtist(var info)
    signal similarArtist(var info)
    signal noSimilarArtists()

    signal favAlbums(var info)
    signal favArtist(var info)
    signal favTracks(var info)
    signal updateFavorite(string id, bool status)
    signal favVideos(var info)

    // playlist editing, lyrics, videos (new: the Python backend has none of these)
    signal playlistCreated(var info)
    signal playlistChanged(string playlistId)       // edited, tracks added/removed/moved
    signal playlistTracksAdded(string playlistId, int added, int requested)   // duplicates are skipped by the server
    signal playlistTrackIds(string playlistId, var ids)        // all track ids of a playlist, in order
    signal playlistFailed(string playlistId, string message)   // a playlist request failed (playlistId "" = creating one)
    signal playlistDeleted(string playlistId)
    signal lyricsLoaded(var info)                   // {trackid, text, subtitles, provider, rightToLeft}
    signal noLyrics(string trackId)
    signal lyricsFailed(string trackId, string message)     // the request failed (not the same as: no lyrics)
    signal videoInfoLoaded(var info)
    signal videoUrl(string videoId, string url)
    signal artistVideo(var info)

    signal recentAlbum(var info)
    signal recentArtist(var info)
    signal recentPlaylist(var info)
    signal recentMix(var info)
    signal recentTrack(var info)
    signal foryouAlbum(var info)
    signal foryouArtist(var info)
    signal foryouPlaylist(var info)
    signal foryouMix(var info)
    signal foryouTrack(var info)
    signal customMix(var info, string mixType)
    signal topArtist(var info)

    // ---- client ------------------------------------------------------------
    // Created in the property initialiser (not Component.onCompleted) so a
    // parent's onCompleted can already call slots.
    // Hi-Res as data: URL (needs GStreamer playbin3 + dashdemux2, e.g. Sailfish OS).
    property bool dashDataUrl: false
    // not read inside _makeClient(): that would make the `client` binding depend
    // on it and rebuild the client (and lose the session) when it changes
    onDashDataUrlChanged: if (client) client.dashAsDataUrl = dashDataUrl
    Component.onCompleted: client.dashAsDataUrl = dashDataUrl
    property var client: _makeClient()
    property var _pollFn: null

    // Device-login polling needs a timer; QML's JS has no setTimeout.
    property Timer _pollTimer: Timer {
        repeat: false
        onTriggered: { var f = root._pollFn; root._pollFn = null; if (f) f() }
    }

    function _makeClient() {
        var c = new Rest.Client({
            onEmail: function(address) { root.user_email(address) },
            onToken: function(access, refresh, expiry) {
                root.oauth_refresh(access, refresh, expiry)
            },
            // refresh token rejected during an ordinary request; login() reports its own failures
            onSessionLost: function() {
                if (!root._inLogin) root.oauth_login_failed()
            }
        })
        c._pollTimer = function(fn, ms) {
            root._pollFn = fn
            root._pollTimer.interval = ms
            root._pollTimer.restart()
        }
        return c
    }

    function _message(err) { return err && err.message ? err.message : String(err) }
    function _error(err) { root.error({ message: _message(err) }) }

    // ---- init / config / login -----------------------------------------------
    function initialize(quality) {
        // Hi-Res needs a DASH manifest server; the desktop player takes plain URLs.
        client.setQuality(quality === undefined ? "HIGH" : quality)
    }

    function setconfig(topTracks, albumSearch, trackSearch, artistSearch) {
        client.topTracks = topTracks
    }

    // --- login -------------------------------------------------------------------
    // The server rejecting the credentials logs the user out (oauth_login_failed:
    // the caller clears the tokens). No network or a server error does not: the
    // tokens stay and the login is retried.
    property bool _inLogin: false
    property var _retryArgs: null
    property int _retryCount: 0

    property Timer _loginRetryTimer: Timer {
        interval: 15000
        repeat: false
        onTriggered: {
            var a = root._retryArgs
            if (a) root.login(a[0], a[1], a[2], a[3])
        }
    }

    function _loginDone(err, args) {
        _inLogin = false
        if (!err) {
            _retryArgs = null
            _retryCount = 0
            root.oauth_login_success()
            return
        }
        root.printConsole("Login failed: " + _message(err))
        if (Rest.isRejected(err)) {
            _retryArgs = null
            root.oauth_login_failed()
            return
        }
        if (++_retryCount > 20) {            // about five minutes; keep the tokens anyway
            _retryArgs = null
            root.error({ message: "Tidal is not reachable" })
            return
        }
        _retryArgs = args
        root.error({ message: "No connection to Tidal, trying again" })
        _loginRetryTimer.restart()
    }

    function login(tokenType, accessToken, refreshToken, expiryTime) {
        if (accessToken === tokenType) { root.oauth_login_failed(); return }
        var args = [tokenType, accessToken, refreshToken, expiryTime]
        _inLogin = true
        function resume() {
            client.loginWithToken(client.tokenType, client.accessToken,
                                  client.refreshToken, String(client.expiry), function(err) {
                _loginDone(err, args)
            })
        }
        if (accessToken === refreshToken) {
            // QML hands over only the refresh token: get a fresh access token.
            client.refreshToken = refreshToken
            client.tokenType = tokenType || "Bearer"
            client.refresh(function(err) {
                if (err) _loginDone(err, args)
                else resume()
            })
            return
        }
        client.loginWithToken(tokenType, accessToken, refreshToken, expiryTime, function(err) {
            _loginDone(err, args)
        })
    }

    function checkSession(margin) {
        client.checkSession(margin === undefined ? 600 : margin, function(err) {
            if (!err) return
            if (err.status === 400 || err.status === 401)
                root.oauth_login_failed()          // refresh token rejected
            else
                root.printConsole("Session renewal postponed: " + _message(err))
        })
    }

    function request_oauth() {
        root.loadingStarted()
        client.deviceLogin(function(url) { root.get_url(url) }, function(err) {
            if (err) {
                root.printConsole("OAuth failed: " + _message(err))
                root.oauth_failed()
            } else {
                root.get_token(client.tokenType, client.accessToken, client.refreshToken,
                               String(client.expiry))
            }
            root.loadingFinished()
        })
    }

    function validateSession() { client.checkLogin(function() {}) }

    function clearSession() {
        _loginRetryTimer.stop()
        _retryArgs = null
        client._deviceGen++            // stops a device login that is still polling
        client.accessToken = ""
        client.refreshToken = ""
        client.expiry = 0
        client.sessionId = ""
        client.userId = ""
    }

    // ---- helpers -----------------------------------------------------------------
    // Runs fn(done) between loadingStarted and loadingFinished.
    function _busy(fn) {
        root.loadingStarted()
        fn(function() { root.loadingFinished() })
    }

    function _cacheAndSend(cacheSignal, signal, info) {
        if (cacheSignal) root[cacheSignal](info)
        if (signal) root[signal](info)
    }

    // Feed dispatch: {kind, info} -> cacheX + prefixX signal (recent/foryou).
    function _dispatch(prefix, entry) {
        var map = { album: ["cacheAlbum", "Album"], artist: ["cacheArtist", "Artist"],
                    playlist: ["cachePlaylist", "Playlist"], mix: ["cacheMix", "Mix"],
                    track: [null, "Track"] }
        var m = map[entry.kind]
        if (!m) { root.printConsole("trouble handling " + prefix + " item: " + entry.kind); return }
        _cacheAndSend(m[0], prefix + m[1], entry.info)
    }

    // ---- search ------------------------------------------------------------------
    function genericSearch(text) {
        root.loadingStarted()
        client.search(text, function(err, r) {
            if (err) {
                if (err.status === 401) root.apiError("Authentication expired - please log in again")
                else if (err.status === 403) root.apiError("Access denied - check your subscription")
                else if (err.status === 0) root.apiError("Connection error - check internet connection")
                else root.apiError("Search failed: " + _message(err))
                root.loadingFinished()
                root.searchFinished()
                return
            }
            var i
            for (i = 0; i < r.tracks.length; i++) root.cacheTrack(r.tracks[i])
            for (i = 0; i < r.artists.length; i++) root.cacheArtist(r.artists[i])
            for (i = 0; i < r.albums.length; i++) root.cacheAlbum(r.albums[i])
            if (r.tracks.length) root.foundTracksBatch(r.tracks)
            if (r.artists.length) root.foundArtistsBatch(r.artists)
            if (r.albums.length) root.foundAlbumsBatch(r.albums)
            if (r.playlists.length) root.foundPlaylistsBatch(r.playlists)
            if (r.videos.length) root.foundVideosBatch(r.videos)
            root.loadingFinished()
            root.searchFinished()
        })
    }

    // ---- info getters ------------------------------------------------------------
    function getTrackInfo(id) {
        client.track(id, function(err, info) { if (err) _error(err); else if (info) root.cacheTrack(info) })
    }
    function getAlbumInfo(id) {
        client.album(id, function(err, info) { if (err) _error(err); else if (info) root.cacheAlbum(info) })
    }
    // The artist page needs the basics at once; the biography follows as a
    // second cacheArtist with the same data plus `bio`.
    function getArtistInfo(id) {
        client.artistBasic(id, function(err, info) {
            if (err) { _error(err); return }
            root.cacheArtist(info)
            client.artistBio(id, function(bio) {
                if (!bio) return
                info.bio = bio
                root.cacheArtist(info)
            })
        })
    }
    function getPlaylistInfo(id) {
        client.playlist(id, function(err, info) { if (err) _error(err); else if (info) root.cachePlaylist(info) })
    }
    // 404 = the album has no review; answered with empty text, no error.
    // - Claude Generated
    function getAlbumReview(id) {
        client.albumReview(id, function(err, text) {
            if (err) { _error(err); root.albumReview(String(id), ""); return }
            root.albumReview(String(id), text || "")
        })
    }
    function getMixInfo(id) {
        client.mix(id, function(err, m) { if (err) _error(err); else if (m.info) root.cacheMix(m.info) })
    }

    function getTrackUrl(id) {
        client.track(id, function(err, track) {
            if (err) { _error(err); root.playbackFailed(String(id), _message(err)); return }
            client.trackStream(id, function(err2, s) {
                if (err2) { _error(err2); root.playbackFailed(String(id), _message(err2)); return }
                root.playback_info({ track: track, url: s.url })
            })
        })
    }

    // ---- collection loaders (play ...) ----------------------------------------------
    function _sendPlaylistLoad(source, sourceId, tracks, mode, startTrackId) {
        var ids = [], i
        for (i = 0; i < tracks.length; i++) {
            root.cacheTrack(tracks[i])
            ids.push(tracks[i].trackid)
        }
        root.playlist_load({
            source: source,
            source_id: sourceId !== undefined && sourceId !== null ? String(sourceId) : "",
            mode: mode || "replace",
            track_ids: ids,
            start_track_id: startTrackId !== undefined ? String(startTrackId) : ""
        })
    }

    // fetch(cb) -> cb(err, tracks)
    function _load(source, sourceId, fetch, mode, startTrackId) {
        _busy(function(done) {
            fetch(function(err, tracks) {
                if (err) {
                    _error(err)
                    // the queue code waits for this answer: tell it nothing came (it must not stay "loading")
                    root.playlist_load({ source: source, source_id: sourceId !== undefined && sourceId !== null ? String(sourceId) : "",
                                         mode: mode || "replace", track_ids: [], start_track_id: "", failed: true })
                }
                else _sendPlaylistLoad(source, sourceId, tracks, mode, startTrackId)
                done()
            })
        })
    }

    function playMix(id, mode) {
        _load("mix", id, function(cb) { client.mix(id, function(e, m) { cb(e, m && m.tracks) }) }, mode)
    }
    // Keep playing after the queue: `specJson` is the JSON of the spec of
    // Client.continuation (kinds, seed, exclude, count, shuffle). The answer is an
    // ordinary playlist_load batch, source "continue", source_id = the kind used.
    function playContinuation(specJson, mode) {
        var spec = {}
        try { spec = JSON.parse(specJson) } catch (e) { spec = {} }
        client.continuation(spec, function(err, tracks, kind) {
            if (err && !tracks.length) root.printConsole("Continuation failed: " + _message(err))
            if (!tracks.length) {
                root.playlist_load({ source: "continue", source_id: "", mode: mode || "append",
                                     track_ids: [], start_track_id: "", failed: true })
                return
            }
            _sendPlaylistLoad("continue", kind, tracks, mode || "append", "")
        })
    }
    function playAlbumTracks(id, mode) {
        _load("album", id, function(cb) { client.albumTracks(id, cb) }, mode)
    }
    function playAlbumfromTrack(trackId, mode) {
        _busy(function(done) {
            client.track(trackId, function(err, t) {
                if (err) { _error(err); done(); return }
                client.albumTracks(t.albumid, function(e2, tracks) {
                    if (e2) _error(e2)
                    else _sendPlaylistLoad("album_from_track", t.albumid, tracks, mode, trackId)
                    done()
                })
            })
        })
    }
    function playArtistTracks(id, mode) {
        _load("artist_top", id, function(cb) { client.artistTopTracks(id, cb) }, mode)
    }
    function playArtistAllTracks(id, mode) {
        _load("artist_all", id, function(cb) { client.artistAllTracks(id, cb) }, mode)
    }
    function playArtistRadio(id, mode) {
        _load("artist_radio", id, function(cb) { client.artistRadio(id, cb) }, mode)
    }
    function playPlaylist(id, mode) {
        _load("playlist", id, function(cb) { client.playlistTracks(id, cb) }, mode)
    }

    // ---- incremental feeds -----------------------------------------------------------
    // fetch(cb) -> cb(err, items); each item -> cacheSignal + signal.
    function _feed(fetch, cacheSignal, signal) {
        _busy(function(done) {
            fetch(function(err, items) {
                if (err) _error(err)
                else for (var i = 0; i < items.length; i++) _cacheAndSend(cacheSignal, signal, items[i])
                done()
            })
        })
    }

    function getMixTracks(id) {
        _feed(function(cb) { client.mix(id, function(e, m) { cb(e, m && m.tracks) }) }, "cacheTrack", "mixTrackAdded")
    }
    function getAlbumTracks(id) { _feed(function(cb) { client.albumTracks(id, cb) }, "cacheTrack", "albumTrackAdded") }
    function getPlaylistTracks(id) { _feed(function(cb) { client.playlistTracks(id, cb) }, "cacheTrack", "playlistTrackAdded") }
    function getArtistRadio(id) { _feed(function(cb) { client.artistRadio(id, cb) }, "cacheTrack", "radioTrackofArtist") }
    function getAlbumsofArtist(id) { _feed(function(cb) { client.artistAlbums(id, cb) }, "cacheAlbum", "albumofArtist") }
    function getTopTracksofArtist(id) { _feed(function(cb) { client.artistTopTracks(id, cb) }, "cacheTrack", "topTrackofArtist") }
    function getAllTracksofArtist(id) {
        _busy(function(done) {
            client.artistAllTracks(id, function(err, tracks) {
                if (err) _error(err)
                else for (var i = 0; i < tracks.length; i++) _cacheAndSend("cacheTrack", "allTrackofArtist", tracks[i])
                root.artistAllTracksFinished(String(id), err ? 0 : tracks.length)
                done()
            })
        })
    }

    function getSimiliarArtist(id) {
        _busy(function(done) {
            client.similarArtists(id, function(err, artists) {
                if (err) root.apiError(_message(err))
                else if (!artists.length) root.noSimilarArtists()
                else for (var i = 0; i < artists.length; i++) root.similarArtist(artists[i])
                done()
            })
        })
    }

    // ---- favorites ----------------------------------------------------------------------
    function getPersonalPlaylists() { _feed(function(cb) { client.userPlaylists(cb) }, null, "addPersonalPlaylist") }
    function getFavoriteAlbums() { _feed(function(cb) { client.favorites("albums", cb) }, "cacheAlbum", "favAlbums") }
    function getFavoriteTracks() { _feed(function(cb) { client.favorites("tracks", cb) }, "cacheTrack", "favTracks") }
    function getFavoriteArtists() { _feed(function(cb) { client.favorites("artists", cb) }, "cacheArtist", "favArtist") }

    function getFavoriteVideos() { _feed(function(cb) { client.favorites("videos", cb) }, null, "favVideos") }
    function setVideoFavInfo(id, status) { _setFav("video", id, status) }

    function _setFav(kind, id, status) {
        client.setFavorite(kind, id, status, function(err, ok) {
            if (err) _error(err)
            else if (ok) root.updateFavorite(String(id), status)
        })
    }
    function setAlbumFavInfo(id, status) { _setFav("album", id, status) }
    function setArtistFavInfo(id, status) { _setFav("artist", id, status) }
    function setTrackFavInfo(id, status) { _setFav("track", id, status) }
    function setPlaylistFavInfo(id, status) { _setFav("playlist", id, status) }

    // ---- home feeds -----------------------------------------------------------------------
    // The popular playlists page. The first module of the home feed is the user's
    // "Shortcuts", not what this section is meant to show.
    function getForYouPage() {
        _busy(function(done) {
            client.pageItems("pages/POPULAR_PLAYLISTS/view-all", {}, function(err, entries) {
                if (err) root.apiError(_message(err))
                else for (var i = 0; i < entries.length; i++) _dispatch("foryou", entries[i])
                done()
            })
        })
    }

    function getRecentPage() {
        _busy(function(done) {
            client.pageItems("pages/HISTORY_MIXES/view-all", {}, function(err, entries) {
                if (err) root.apiError(_message(err))
                else for (var i = 0; i < entries.length; i++) _dispatch("recent", entries[i])
                done()
            })
        })
    }

    function _mixPage(path, mixType) {
        client.pageItems(path, {}, function(err, entries) {
            if (err) { root.apiError(_message(err)); return }
            for (var i = 0; i < entries.length; i++) {
                if (entries[i].kind !== "mix") continue
                root.cacheMix(entries[i].info)
                root.customMix(entries[i].info, mixType)
            }
        })
    }
    function getRadioMixes() { _mixPage("pages/SUGGESTED_RADIOS_MIXES/view-all", "radioMix") }
    function getDailyMixes() { _mixPage("pages/DAILY_MIXES/view-all", "dailyMix") }

    function getTopArtists() {
        client.pageItems("pages/YOUR_FAVORITE_ARTISTS/view-all", {}, function(err, entries) {
            if (err) { root.apiError(_message(err)); return }
            for (var i = 0; i < entries.length; i++) {
                if (entries[i].kind !== "artist") continue
                root.cacheArtist(entries[i].info)
                root.topArtist(entries[i].info)
            }
        })
    }

    // ---- playlist editing -------------------------------------------------------------------
    function createPlaylist(title, description) {
        client.createPlaylist(title, description, function(err, info) {
            if (err) { _error(err); root.playlistFailed("", _message(err)); return }
            root.cachePlaylist(info)
            root.playlistCreated(info)
        })
    }
    function _changed(id) {
        return function(err, ok) {
            if (err) { _error(err); root.playlistFailed(String(id), _message(err)) }
            else if (ok !== false) root.playlistChanged(String(id))
        }
    }
    function editPlaylist(id, title, description) { client.editPlaylist(id, title, description, _changed(id)) }
    // trackIds: array of ids; position < 0 appends
    function addTracksToPlaylist(id, trackIds, position) {
        client.addToPlaylist(id, trackIds, false, position === undefined ? -1 : position, function(err, addedIds) {
            if (err) { _error(err); root.playlistFailed(String(id), _message(err)); return }
            root.playlistTracksAdded(String(id), addedIds ? addedIds.length : 0, trackIds.length)
            root.playlistChanged(String(id))
        })
    }
    // Always answers with playlistChanged (also when none of the tracks was in the playlist),
    // so a caller that waits for it does not wait for nothing.
    function removeTracksFromPlaylist(id, trackIds) {
        client.removeTracksFromPlaylist(id, trackIds, function(err) {
            if (err) { _error(err); root.playlistFailed(String(id), _message(err)); return }
            root.playlistChanged(String(id))
        })
    }
    function removeIndicesFromPlaylist(id, indices) { client.removeFromPlaylist(id, indices, _changed(id)) }
    function moveInPlaylist(id, indices, position) { client.moveInPlaylist(id, indices, position, _changed(id)) }
    function setPlaylistPublic(id, isPublic) { client.setPlaylistPublic(id, isPublic, _changed(id)) }
    function deletePlaylist(id) {
        client.deletePlaylist(id, function(err, ok) {
            if (err) { _error(err); root.playlistFailed(String(id), _message(err)) }
            else if (ok) root.playlistDeleted(String(id))
        })
    }

    // All track ids of a playlist (for comparing it with a playlist on the device).
    function getPlaylistTrackIds(id) {
        client.playlistTracks(id, function(err, tracks) {
            if (err) { root.playlistFailed(String(id), _message(err)); return }
            var ids = []
            for (var i = 0; i < tracks.length; i++) ids.push(tracks[i].trackid)
            root.playlistTrackIds(String(id), ids)
        })
    }

    // ---- lyrics ----------------------------------------------------------------------------------
    function getLyrics(trackId) {
        client.lyrics(trackId, function(err, l) {
            if (err) { _error(err); root.lyricsFailed(String(trackId), _message(err)) }
            else if (!l) root.noLyrics(String(trackId))
            else root.lyricsLoaded(l)
        })
    }

    // ---- videos -----------------------------------------------------------------------------------
    function getVideoInfo(id) {
        client.video(id, function(err, v) { if (err) _error(err); else if (v) root.videoInfoLoaded(v) })
    }
    function getVideoUrl(id, quality) {
        client.videoStream(id, quality, function(err, s) {
            if (err) _error(err); else root.videoUrl(String(id), s.url)
        })
    }
    function getArtistVideos(id) { _feed(function(cb) { client.artistVideos(id, cb) }, null, "artistVideo") }
}
