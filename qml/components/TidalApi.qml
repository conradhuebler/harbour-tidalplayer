import QtQuick 2.0
import "../rest"

Item {
    id: root

    // Wichtige Login/Auth Signale
    signal authUrl(string url)
    signal oAuthSuccess(string type, string token, string rtoken, string date)
    signal oAuthRefresh(string token)

    signal loginSuccess()
    signal loginFailed()

    // Search Signale
    signal trackSearchFinished()
    signal artistSearchFinished()
    signal albumSearchFinished()
    signal searchFinished()

    // Item Signale
    signal trackAdded(int id, string title, string album, string artist, string image, int duration)
    signal albumAdded(int id, string title, string artist, string image, int duration)
    signal artistAdded(int id, string name, string image)

    signal playlistSearchAdded(int id, string name, string image, int duration, string uid)
    //signal personalPlaylistAdded(string id, string title, string image, int num_tracks, string description, int duration)
    signal personalPlaylistAdded(var playlist_info)
    signal playlistAdded(string id, string title, string image, int num_tracks, string description, int duration)

    // Info Change Signale
    signal trackChanged(int id, string title, string album, string artist, string image, int duration)
    signal albumChanged(int id, string title, string artist, string image)
    signal artistChanged(int id, string name, string img)
    signal currentTrackInfo(string title, int track_num, string album, string artist, int duration, string album_image, string artist_image)

    /* new signals come here*/
    signal searchResults(var search_results)
    signal playurl(string url)
    signal currentPlayback(var trackinfo)
    signal cacheTrack(var track_info)
    signal cacheAlbum(var album_info)
    signal cacheArtist(var artist_info)
    signal cacheMix(var mix_info)
    signal cachePlaylist(var playlist_info)
    signal albumofArtist(var album_info)
    signal topTracksofArtist(var track_info)
    signal allTracksofArtist(var track_info)
    signal artistAllTracksFinished(string artist, int count)
    signal albumReview(string album, string text)
    signal radioTrackofArtist(var track_info)
    signal similarArtist(var artist_info)

    // signals for search
    signal foundTrack(var track_info)
    signal foundPlaylist(var playlist_info)
    signal foundAlbum(var album_info)
    signal foundArtist(var artist_info)
    signal foundVideo(var video_info)
    
    // PERFORMANCE: Batch signals for improved search performance
    signal foundTracksBatch(var tracks_array)
    signal foundPlaylistsBatch(var playlists_array)
    signal foundAlbumsBatch(var albums_array)
    signal foundArtistsBatch(var artists_array)

    // signal for favorites
    signal favTracks(var track_info)
    signal favAlbums(var album_info)
    signal favArtists(var artist_info)

    // recent stuff
    signal recentAlbum(var album_info)
    signal recentArtist(var artist_info)
    signal recentPlaylist(var playlist_info)
    signal recentMix(var mix_info)
    signal recentTrack(var track_info)

    // for you 
    signal foryouAlbum(var album_info)
    signal foryouArtist(var artist_info)
    signal foryouPlaylist(var playlist_info)
    signal foryouMix(var mix_info)

    // dailyMix, radioMix
    signal customMix(var mix_info, var mixType) // mixType: dailyMix, radioMix, customMix

    // sorted items like
    signal topArtist(var artist_info) // artists sorted by my popularity

    signal noSimilarArtists()

    signal playlistTrackAdded(var track_info)

    // Playlist editing and lyrics - Claude Generated
    signal playlistCreated(var playlist_info)
    signal playlistChanged(string playlistId)
    signal playlistDeleted(string playlistId)
    signal playlistTracksAdded(string playlistId, int added, int requested)
    signal playlistTrackIds(string playlistId, var ids)
    signal playlistFailed(string playlistId, string message)
    signal lyricsLoaded(var lyrics_info)     // {trackid, text, subtitles (LRC), provider, rightToLeft}
    signal noLyrics(string trackId)
    signal lyricsFailed(string trackId, string message)
    // The stream URL of a track could not be had (unavailable, region, network). The player
    // should say so and move on instead of waiting for a URL that never comes.
    signal playbackFailed(string trackId, string message)
    // Any backend error, for pages that wait for an answer (spinners must stop).
    signal backendError(string message)
    signal albumTrackAdded(var track_info)
    signal mixTrackAdded(var track_info)
    
    // Claude Generated: Preload and crossfade signals
    signal preloadUrlReady(string trackId, string url)
    signal crossfadeUrlReady(string trackId, string url)
    

    // Properties für die Suche
    property string artistsResults
    property string albumsResults
    property string tracksResults

    property bool albums: true
    property bool artists: true
    
    // PERFORMANCE: Async-First API properties
    // Busy state: every backend operation that reports loadingStarted/loadingFinished
    // counts. A plain boolean flickered, because the first loadingFinished of many
    // overlapping requests switched the spinner off while the others still ran.
    property int loadCount: 0
    property bool loading: loadCount > 0
    property bool criticalError: false  // Flag for critical backend errors that prevent login
    property bool backendInitialized: false  // Flag for successful backend initialization
    property var pendingRequests: ({})  // Track pending requests by ID
    property int requestCounter: 0      // Generate unique request IDs
    
    // Critical Error Dialog - persistent and blocks other popups
    function showCriticalError(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("CRITICAL ERROR:", title, "-", message)
        
        // Use the new persistent dialog function
        applicationWindow.showCriticalErrorDialog(title, message)
        
        // Also log to console for debugging
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("CRITICAL: Backend is non-functional, login will fail")
        }
    }
    
    // Request queue for batching
    property var requestQueue: []
    property bool processingQueue: false
    
    // PERFORMANCE: Request Deduplication
    property var activeRequests: ({})      // Track active requests by signature
    property var requestCache: ({})        // Cache recent request results
    property int cacheTimeout: 30000       // 30 seconds cache timeout
    property bool tracks: true
    property bool playlists: true

    property bool loginTrue: false
    
    // PERFORMANCE: Request processing timer
    // A loadingStarted whose loadingFinished never comes (failed request) must not
    // keep the spinner on forever. - Claude Generated
    Timer {
        id: loadWatchdog
        interval: 30000
        onTriggered: root.loadCount = 0
    }

    Timer {
        id: requestProcessingTimer
        interval: 10  // 10ms between requests to prevent blocking
        repeat: false
        running: false
        onTriggered: {
            if (requestQueue.length > 0) {
                var request = requestQueue.shift()
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Processing async request:", request.method)
                pythonTidal.call(request.method, request.params)

                // Only a search reports its end (searchFinished). The info getters
                // answer through the cache signals, so they are done once sent;
                // leaving them pending blocked the queue and the dedup map for good.
                if (request.method !== "tidal.Tidaler.genericSearch")
                    completeRequest(request.id, undefined)

                // Continue processing if more requests, otherwise be idle: a
                // later queueRequest() has to be able to start the timer again.
                if (requestQueue.length > 0) {
                    start()
                } else {
                    processingQueue = false
                }
            } else {
                processingQueue = false
            }
        }
    }
  //  property bool loading: false

    property string playlist_image: ""

    property string current_track_title : ""
    property string current_track_artist : ""
    property string current_track_album : ""
    property string current_track_image : ""

    property string quality: ""


    property int playlist_duration: 0
    property int playlist_track_id: 0

    // The Tidal backend is qml/rest (REST client, no Python). `pythonTidal` keeps
    // the name the call sites below were written for; it offers call() and
    // setHandler() like PyOtherSide's Python item did. - Claude Generated
    property var pythonTidal: restBridge

    RestPython {
        id: restBridge
        Component.onCompleted: {
            if (applicationWindow.settings.debugLevel >= 1)
                console.log("TIDAL: REST backend ready")
            root.registerHandlers(restBridge)
            root.backendInitialized = true
        }
    }

    // Connects the backend signals to the QML signal surface (`py` is the bridge).
    function registerHandlers(py) {
            // Login Handler
            py.setHandler('get_url', function(newvalue) {
                tidalApi.authUrl(newvalue)
            })
            py.setHandler('oauth_success', function() {
                tidalApi.loginSuccess()
            })
            py.setHandler('oauth_login_success', function() {
                tidalApi.loginSuccess()
            })
            // we have both here
            //
            py.setHandler('oauth_failed', function() {
                tidalApi.loginFailed()
            })

            py.setHandler('oauth_login_failed', function() {
                tidalApi.loginFailed()
            })
            // lets remove soon one

            // The token answer names the account; kept for the settings page
            // and the address history. - Claude Generated
            py.setHandler('user_email', function(email) {
                if (!email || applicationWindow.settings.mail === email) return
                applicationWindow.settings.mail = email
                authManager.updateSettings()
            })

            py.setHandler('get_token', function(type, token, rtoken, date) {
                if (settings.debugLevel >= 3) {
                    console.log("AUTH: Got new token from session - type:", type, "token length:", token.length, "rtoken length:", rtoken.length, "expiry:", date)
                } else if (settings.debugLevel >= 1) {
                    console.log("AUTH: Got new token from session")
                }
                tidalApi.oAuthSuccess(type, token, rtoken, date)
            })

            py.setHandler('oauth_refresh', function(token, rtoken, expiry) {
                if (settings.debugLevel >= 3) {
                    console.log("AUTH: Got refreshed token - token length:", token.length, "rtoken length:", rtoken.length, "expiry:", expiry)
                } else if (settings.debugLevel >= 1) {
                    console.log("AUTH: Got refreshed token from session")
                }
                tidalApi.oAuthRefresh(token)
                // Update AuthManager with all token info
                authManager.refreshTokens(token, rtoken, expiry)
                
                // Note: Session reinitialization after token refresh may not be necessary
                // The existing session should continue working with the refreshed tokens
            })

            // Enhanced Debug Handlers - synchronized with Python debug levels
            py.setHandler('printConsole', function(string) {
                if (settings.debugLevel >= 2) {
                    console.log("TIDAL: " + string)
                }
            })
            
            // Python debug level handlers
            py.setHandler('pythonDebugNormal', function(message) {
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log(message)
                }
            })
            
            py.setHandler('pythonDebugInfo', function(message) {
                if (applicationWindow.settings.debugLevel >= 2) {
                    console.log(message)
                }
            })
            
            py.setHandler('pythonDebugVerbose', function(message) {
                if (applicationWindow.settings.debugLevel >= 3) {
                    console.log(message)
                }
            })


            py.setHandler('cacheTrack', function(track_info) {
                tidalApi.cacheTrack(track_info)
            })
            py.setHandler('cacheArtist', function(artist_info) {
                tidalApi.cacheArtist(artist_info)
            })
            py.setHandler('cacheAlbum', function(album_info) {
                tidalApi.cacheAlbum(album_info)
            })
            py.setHandler('cachePlaylist', function(playlist_info) {
                tidalApi.cachePlaylist(playlist_info)
            })
            py.setHandler('cacheMix', function(mix_info) {
                tidalApi.cacheMix(mix_info)
            })            

            py.setHandler('TopTrackofArtist', function(track_info) {
                tidalApi.topTracksofArtist(track_info)
            })

            py.setHandler('allTrackofArtist', function(track_info) {
                tidalApi.allTracksofArtist(track_info)
            })

            py.setHandler('artistAllTracksFinished', function(artist, count) {
                tidalApi.artistAllTracksFinished(artist, count)
            })

            py.setHandler('albumReview', function(album, text) {
                tidalApi.albumReview(album, text)
            })

            py.setHandler('RadioTrackofArtist', function(track_info) {
                tidalApi.radioTrackofArtist(track_info)
            })            

            py.setHandler('AlbumofArtist', function(album_info) {
                tidalApi.albumofArtist(album_info)
            })

            py.setHandler('SimilarArtist', function(artist_info) {
                //cacheManager.saveArtistToCache(artist_info)
                tidalApi.cacheArtist(artist_info)
                tidalApi.similarArtist(artist_info)
            })

            py.setHandler('noSimilarArtists', function() {
                tidalApi.noSimilarArtists()
            })

            py.setHandler('foundTrack', function(track_info) {
                tidalApi.foundTrack(track_info)
            })

            py.setHandler('foundAlbum', function(album_info) {
                tidalApi.foundAlbum(album_info)
            })

            py.setHandler('foundArtist', function(artist_info) {
                tidalApi.foundArtist(artist_info)
            })


            py.setHandler('foundPlaylist', function(playlist_info) {
                tidalApi.foundPlaylist(playlist_info)
            })


            py.setHandler('foundVideo', function(video_info) {
                tidalApi.foundVideo(video_info)
            })

            // PERFORMANCE: Batch signal handlers - emit batch signals directly
            py.setHandler('foundTracksBatch', function(tracks_array) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Received tracks batch:", tracks_array.length, "tracks")
                tidalApi.foundTracksBatch(tracks_array)
            })

            // Python always sends this at the end of genericSearch (also on empty results/errors)
            py.setHandler('searchFinished', function() {
                completeSearchRequest("searchFinished", null)
            })

            py.setHandler('foundArtistsBatch', function(artists_array) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Received artists batch:", artists_array.length, "artists")
                tidalApi.foundArtistsBatch(artists_array)
            })

            py.setHandler('foundAlbumsBatch', function(albums_array) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Received albums batch:", albums_array.length, "albums")
                tidalApi.foundAlbumsBatch(albums_array)
            })

            py.setHandler('foundPlaylistsBatch', function(playlists_array) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Received playlists batch:", playlists_array.length, "playlists")
                tidalApi.foundPlaylistsBatch(playlists_array)
            })

            py.setHandler('foundVideosBatch', function(videos_array) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Received videos batch:", videos_array.length, "videos")
                for (var i = 0; i < videos_array.length; i++) {
                    tidalApi.foundVideo(videos_array[i])
                }
            })

            py.setHandler('foundMixesBatch', function(mixes_array) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Received mixes batch:", mixes_array.length, "mixes")
                for (var i = 0; i < mixes_array.length; i++) {
                    tidalApi.foundMix(mixes_array[i])
                }
            })


            py.setHandler('FavAlbums', function(album_info) {
                tidalApi.favAlbums(album_info)
            })

            py.setHandler('FavTracks', function(track_info) {
                tidalApi.favTracks(track_info)
            })

            py.setHandler('FavArtist', function(artist_info) {
                tidalApi.favArtists(artist_info)
            })

            py.setHandler('foundPlaylist', function(playlist_info) {
                tidalApi.foundPlaylist(playlist_info)
            })

            // Search Handler
            py.setHandler('addTrack', function(id, title, album, artist, image, duration) {
                tidalApi.trackAdded(id, title, album, artist, image, duration)
            })
            py.setHandler('addArtist', function(id, name, image) {
                tidalApi.artistAdded(id, name, image)
            })
            py.setHandler('addAlbum', function(id, title, artist, image, duration) {
                tidalApi.albumAdded(id, title, artist, image, duration)
            })
            py.setHandler('addPlaylist', function(id, name, image, duration, uid) {
                tidalApi.playlistSearchAdded(id, name, image, duration, uid)
            })


            // Search Finished Handler
            py.setHandler('trackSearchFinished', function() {
                tidalApi.trackSearchFinished()
            })
            py.setHandler('artistsSearchFinished', function() {
                tidalApi.artistSearchFinished()
            })
            py.setHandler('albumsSearchFinished', function() {
                tidalApi.albumSearchFinished()
            })

            // Legacy fillStarted/fillFinished/addTracktoPL handlers removed -
            // collection loaders now use the unified 'playlist_load' batch signal.

            // Info Handler
            py.setHandler('trackInfo', function(id, title, album, artist, image, duration) {
                tidalApi.trackChanged(id, title, album, artist, image, duration)
            })
            py.setHandler('albumInfo', function(id, title, artist, image) {
                tidalApi.albumChanged(id, title, artist, image)
            })
            py.setHandler('artistInfo', function(id, name, img) {
                tidalApi.artistChanged(id, name, img)
            })

            // Playlist Handler
            //py.setHandler('addPersonalPlaylist', function(id, name, image, num_tracks, description, duration) {
            //    tidalApi.personalPlaylistAdded(id, name, image, num_tracks, description, duration)
            //})

            py.setHandler('playlistCreated', function(info) { root.playlistCreated(info) })
            py.setHandler('playlistChanged', function(id) { root.playlistChanged(id) })
            py.setHandler('playlistDeleted', function(id) { root.playlistDeleted(id) })
            py.setHandler('playlistTracksAdded', function(id, added, requested) {
                root.playlistTracksAdded(id, added, requested)
            })
            py.setHandler('playlistTrackIds', function(id, ids) { root.playlistTrackIds(id, ids) })
            py.setHandler('playlistFailed', function(id, message) { root.playlistFailed(id, message) })
            py.setHandler('lyricsLoaded', function(info) { root.lyricsLoaded(info) })
            py.setHandler('noLyrics', function(id) { root.noLyrics(id) })
            py.setHandler('lyricsFailed', function(id, message) { root.lyricsFailed(id, message) })
            py.setHandler('playbackFailed', function(id, message) {
                // a failed preload/crossfade request must not leave its flag set
                if (root.pendingPreloadId === String(id)) root.pendingPreloadId = ""
                if (root.pendingCrossfadeId === String(id)) root.pendingCrossfadeId = ""
                root.playbackFailed(id, message)
            })

            py.setHandler('addPersonalPlaylist', function(playlist_info) {
                tidalApi.personalPlaylistAdded(playlist_info)
            })

            py.setHandler('setPlaylist', function(id, title, image, num_tracks, description, duration) {
                tidalApi.playlistAdded(id, title, image, num_tracks, description, duration)
            })
            py.setHandler('currentTrackInfo', function(title, track_num, album, artist, duration, album_image, artist_image) {
                tidalApi.currentTrackInfo(title, track_num, album, artist, duration, album_image, artist_image)
            })

             // URL Handler
            py.setHandler('playUrl', function(url) {
                mediaPlayer.source = url
                mediaPlayer.play()
            })

            /* new handler will be placed here */

            py.setHandler('search_results', function(search_result) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log(search_result)
                searchResults(search_result)
            })

            py.setHandler('playback_info', function(info) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("TidalApi: playback_info received - preload:", root.pendingPreloadId, "crossfade:", root.pendingCrossfadeId)
                if (applicationWindow.settings.debugLevel >= 1) {
                        if (info.url) {
                        var urlStr = String(info.url)
                        var hasToken = urlStr.indexOf('token') !== -1
                        var safeUrl = hasToken ? urlStr.split('?')[0] + "?token=***" : urlStr
                        console.log("TIDAL: URL received:", safeUrl.substring(0, 100) + "...")
                    } else {
                        console.log("TIDAL: URL received: NO URL")
                    }
                    console.log("TidalApi: Track info:", info.track ? JSON.stringify(info.track).substring(0, 200) + "..." : "NO TRACK")
                    
                    // Additional debug for 403 investigation
                    if (info.url) {
                        var urlStr = String(info.url)
                        var urlParts = urlStr.split('?')
                        console.log("TidalApi: Base URL:", urlParts[0])
                        if (urlParts.length > 1) {
                            var queryStr = String(urlParts[1])
                            console.log("TidalApi: Has query params:", queryStr.length > 0 ? "YES" : "NO")
                            // Check for token-like parameters
                            var hasToken = queryStr.indexOf('token') !== -1 || queryStr.indexOf('Token') !== -1 || queryStr.indexOf('TOKEN') !== -1
                            console.log("TidalApi: Has token param:", hasToken ? "YES" : "NO")
                            if (applicationWindow.settings.debugLevel >= 2) {
                                console.log("TidalApi: Query params length:", queryStr.length)
                            }
                        }
                    }
                    
                    if (info.track) {
                        console.log("TidalApi: Track ID:", info.track.id || info.track.trackid || "UNKNOWN")
                        console.log("TidalApi: Track title:", info.track.title || "UNKNOWN")
                    }
                }
                
                // Get track ID (could be either .id or .trackid)
                var trackId = info.track.id || info.track.trackid
                
                // Check if this is a preload request
                if (root.pendingPreloadId && trackId && trackId.toString() === root.pendingPreloadId.toString()) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("TidalApi: Processing preload response for track", trackId)

                    // Emit preload signal instead of normal playback
                    preloadUrlReady(trackId.toString(), info.url)
                    root.pendingPreloadId = "" // Clear the flag
                    return
                }
                
                // Check if this is a crossfade request
                if (root.pendingCrossfadeId && trackId && trackId.toString() === root.pendingCrossfadeId.toString()) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("TidalApi: Processing crossfade response for track", trackId)

                    // Emit crossfade signal instead of normal playback
                    crossfadeUrlReady(trackId.toString(), info.url)
                    root.pendingCrossfadeId = "" // Clear the flag
                    return
                }
                
                // With overlapping requests a late reply for a track that was
                // skipped meanwhile must not replace the current one.
                if (root.latestRequestedTrackId !== "" && trackId
                        && trackId.toString() !== root.latestRequestedTrackId) {
                    if (applicationWindow.settings.debugLevel >= 1)
                        console.log("TidalApi: Ignoring stale playback reply for track", trackId)
                    return
                }

                // Normal playback handling
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("TidalApi: Processing normal playback for track", trackId, "timestamp:", Date.now())
                }

                mediaController.playUrl(info.url)
                currentPlayback(info.track)
                tidalApi.current_track_title = info.track.title
                tidalApi.current_track_artist = info.track.artist
                tidalApi.current_track_album = info.track.album
                tidalApi.current_track_image = info.track.image
            })

            // Unified batch loader - sent atomically by Python after all
            // cacheTrack calls. The mode-to-operation dispatch lives in
            // PlaylistManager so this layer only carries the wire format.
            py.setHandler('playlist_load', function(payload) {
                playlistManager.applyLoad(payload)
            })

            // Backend errors (unavailable track, no connection, ...). Shown as a
            // short Notice, at most one every ten seconds, so a burst of failures
            // does not turn into spam. - Claude Generated
            py.setHandler('error', function(info) {
                var msg = info && info.message ? String(info.message) : ""
                root.backendError(msg)
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("TIDAL: error:", msg)
                var now = Date.now()
                if (msg !== "" && now - root.lastErrorShownMs > 10000) {
                    root.lastErrorShownMs = now
                    applicationWindow.showInfoNotification(qsTr("Tidal"), msg)
                }
            })

            // Response Loading started
            py.setHandler('loadingStarted', function() {
                root.loadCount++
                loadWatchdog.restart()
            })

            // Response Loading finished
            py.setHandler('loadingFinished', function() {
                applicationWindow.milestone("firstLoaded")
                if (root.loadCount > 0) root.loadCount--
            })

            py.setHandler('apiError', function(error) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("api-error: " + error)
            })

            py.setHandler('playlistTrackAdded', function(track_info) {
                root.playlistTrackAdded(track_info)
            })

            py.setHandler('albumTrackAdded', function(track_info) {
                root.albumTrackAdded(track_info)
            })

            py.setHandler('mixTrackAdded', function(track_info) {
                root.mixTrackAdded(track_info)
            })

            py.setHandler('recentAlbum', function(album_info)
            {
                root.recentAlbum(album_info)
            })

            py.setHandler('recentArtist', function(artist_info)
            {
                root.recentArtist(artist_info)
            })

            py.setHandler('recentPlaylist', function(playlist_info)
            {
                root.recentPlaylist(playlist_info)
            })

            py.setHandler('recentMix', function(mix_info)
            {
                root.recentMix(mix_info)
            })

            py.setHandler('recentTrack', function(track_info)
            {
                root.recentTrack(track_info)
            })

            py.setHandler('foryouAlbum', function(album_info)
            {
                root.foryouAlbum(album_info)
            })

            py.setHandler('foryouArtist', function(artist_info)
            {
                root.foryouArtist(artist_info)
            })

            py.setHandler('foryouPlaylist', function(playlist_info)
            {
                root.foryouPlaylist(playlist_info)
            })

            py.setHandler('foryouMix', function(mix_info)
            {
                root.foryouMix(mix_info)
            })

            py.setHandler('customMix', function(mix_info, mixType)
            {
                root.customMix(mix_info, mixType)
            })

            py.setHandler('topArtist', function(artist_info)
            {
                if (settings.debugLevel >= 3) {
                    console.log("TIDAL: topArtist data:", artist_info)
                } else if (settings.debugLevel >= 2) {
                    console.log("TIDAL: topArtist received:", artist_info ? "data" : "no data")
                }
                root.topArtist(artist_info)
            })

            // Favorites status updates - handled here since FavoritesManager
            // no longer runs its own Python instance - Claude Generated
            py.setHandler('updateFavorite', function(id, status) {
                favManager.addFavoriteInfo(id, status)
                favManager.updateFavorite(id, status)
            })

    }

    onOAuthSuccess: {
        if (applicationWindow.settings.debugLevel >= 3) {
            console.log("OAuth Success - type:", type, "token length:", token.length, "rtoken length:", rtoken.length, "date:", date)
        } else if (applicationWindow.settings.debugLevel >= 1) {
            console.log("OAuth Success - type:", type, "token length:", token.length, "rtoken length:", rtoken.length, "date:", date)
        }
        authManager.updateTokens(type, token, rtoken, date)
        loginSuccess()
    }

    onLoginSuccess: {
        loginTrue = true
        applicationWindow.milestone("login")
        
        // Add current email to history
        if (applicationWindow.settings.mail && applicationWindow.settings.mail !== "") {
            applicationWindow.settings.addEmailToHistory(applicationWindow.settings.mail)
        }
        
        // Start post-login settling window (suppresses transient API errors)
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("LOGIN: Login successful, starting settling window")
        }
        sessionReinitTimer.start()
        
        // Show login success notification and switch to main page
        applicationWindow.showSuccessNotification(qsTr("Login Successful"), qsTr("Successfully logged in to Tidal"))
        applicationWindow.switchToMainPage()
    }

    onLoginFailed: {
        loginTrue = false
        if (authManager) {
            authManager.clearTokens()
        }
        
        // Show login failure notification
        applicationWindow.showErrorNotification(qsTr("Tidal"), qsTr("Login failed. Please try again."))
    }

    // Login Funktionen
    function getOAuth() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Request new login")
        pythonTidal.call('tidal.Tidaler.initialize', [quality])
        pythonTidal.call('tidal.Tidaler.request_oauth', [])
    }

    // Renews the access token if it expires within `margin` seconds. - Claude Generated
    function checkSession(margin) {
        pythonTidal.call('tidal.Tidaler.checkSession', [margin])
    }

    function loginIn(tokenType, accessToken, refreshToken, expiryTime) {
        if (settings.debugLevel >= 3) {
            console.log("AUTH: loginIn token length:", accessToken.length)
        } else if (settings.debugLevel >= 1) {
            console.log("AUTH: loginIn with token (length:", accessToken.length, "chars)")
        }
        pythonTidal.call('tidal.Tidaler.initialize', [quality])
        pythonTidal.call('tidal.Tidaler.login',
            [tokenType, accessToken, refreshToken, expiryTime])
    }

    // PERFORMANCE: Request Deduplication functions
    function generateRequestSignature(method, params) {
        return method + ":" + JSON.stringify(params || [])
    }
    
    function isRequestCached(signature) {
        var cached = requestCache[signature]
        if (cached && (Date.now() - cached.timestamp) < cacheTimeout) {
            return cached.result
        }
        return null
    }
    
    function cacheRequestResult(signature, result) {
        requestCache[signature] = {
            result: result,
            timestamp: Date.now()
        }
        
        // Clean old cache entries
        cleanRequestCache()
    }
    
    function cleanRequestCache() {
        var now = Date.now()
        for (var sig in requestCache) {
            if ((now - requestCache[sig].timestamp) > cacheTimeout) {
                delete requestCache[sig]
            }
        }
    }

    // PERFORMANCE: Async-First API Management
    function generateRequestId() {
        return ++requestCounter
    }
    
    function queueRequest(method, params, callback) {
        var signature = generateRequestSignature(method, params)

        // PERFORMANCE: Check if result is cached
        var cachedResult = isRequestCached(signature)
        if (cachedResult) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DEDUP: Using cached result for:", signature)
            if (callback) {
                // Use timer to call callback asynchronously (Qt.callLater not available in older Qt versions)
                var callbackTimer = Qt.createQmlObject(
                    "import QtQuick 2.0; Timer { interval: 1; repeat: false }",
                    tidalApi, "callbackTimer"
                )
                callbackTimer.triggered.connect(function() {
                    callback(cachedResult)
                    callbackTimer.destroy()
                })
                callbackTimer.start()
            }
            return -1  // Cached request ID
        }
        
        // PERFORMANCE: Check if request is already active
        if (activeRequests[signature]) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DEDUP: Request already active, attaching callback:", signature)
            if (callback) {
                activeRequests[signature].callbacks.push(callback)
            }
            return activeRequests[signature].id
        }
        
        // New request
        var requestId = generateRequestId()
        var request = {
            id: requestId,
            method: method,
            params: params || [],
            callback: callback,
            callbacks: callback ? [callback] : [],
            timestamp: Date.now(),
            signature: signature
        }
        
        // Mark as active
        activeRequests[signature] = request
        
        requestQueue.push(request)
        pendingRequests[requestId] = request
        
        // Process queue if not already processing
        if (!processingQueue) {
            processRequestQueue()
        }
        
        return requestId
    }
    
    function processRequestQueue() {
        if (processingQueue || requestQueue.length === 0) {
            return
        }

        processingQueue = true

        // Start the dedicated request processing timer
        requestProcessingTimer.start()
    }
    
    function completeRequest(requestId, result) {
        if (pendingRequests[requestId]) {
            var request = pendingRequests[requestId]
            
            // PERFORMANCE: Cache the result for deduplication
            if (request.signature) {
                cacheRequestResult(request.signature, result)
                
                // Remove from active requests
                delete activeRequests[request.signature]
                
                // Call all callbacks for deduplicated requests
                for (var i = 0; i < request.callbacks.length; i++) {
                    if (request.callbacks[i]) {
                        request.callbacks[i](result)
                    }
                }
            } else if (request.callback) {
                request.callback(result)
            }
            
            delete pendingRequests[requestId]

            // CRITICAL FIX: Reset processingQueue when all requests completed
            var remainingRequests = Object.keys(pendingRequests).length
            var queueEmpty = requestQueue.length === 0

            // Check if all requests completed AND queue is empty
            if (remainingRequests === 0) {
                // CRITICAL: Reset processingQueue if no more work to do
                if (queueEmpty) {
                    processingQueue = false
                } else {
                    // Trigger processing of remaining queue items
                    processRequestQueue()
                }
            }
        }
    }

    // Search Funktionen - Now Async-First
    function genericSearch(text) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("ASYNC: generic search", text)

        // Clear previous results immediately for instant feedback
        searchResults({tracks: [], albums: [], artists: [], playlists: []})

        // A search must always hit the backend: no result cache, no dedup against a stale request
        var sig = generateRequestSignature("tidal.Tidaler.genericSearch", [text])
        delete requestCache[sig]
        delete activeRequests[sig]

        return queueRequest("tidal.Tidaler.genericSearch", [text], function(result) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Search completed for:", text)
        })
    }

    function reInit() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Re-initializing Tidal session")
        // re-init Tiadal Api.qml
        // Clear queued/pending/active requests and caches to avoid stale search state
        try {
            // Stop request processing timer to avoid races
            requestProcessingTimer.stop()
        } catch (e) { /* ignore */ }

        // Empty the request queue
        requestQueue = []

        // Clear pending requests and notify callbacks with null (optional)
        for (var pid in pendingRequests) {
            try {
                var pr = pendingRequests[pid]
                if (pr && pr.callbacks) {
                    for (var i = 0; i < pr.callbacks.length; ++i) {
                        try { pr.callbacks[i](null) } catch (e) { /* ignore callback errors */ }
                    }
                } else if (pr && pr.callback) {
                    try { pr.callback(null) } catch (e) { /* ignore */ }
                }
            } catch (e) { /* ignore */ }
            delete pendingRequests[pid]
        }

        // Clear active dedupe map
        for (var sig in activeRequests) {
            delete activeRequests[sig]
        }

        // Clear request result cache
        requestCache = ({})

        // Reset processing flags/counters
        processingQueue = false
        loadCount = 0
        requestCounter = 0

        // Also run existing cache cleanup for safety
        cleanRequestCache()
        // re-init the Tidal client with the quality the user chose (a bare initialize() reset it to HIGH)
        pythonTidal.call('tidal.Tidaler.initialize', [quality])
    }

    function search(searchText) {
        // Check authentication before allowing search
        if (!isAuthenticated()) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("TidalApi: Cannot search - not authenticated")
            }
            applicationWindow.showWarningNotification(qsTr("Login Required"), qsTr("Please log in to search music"))
            return false
        }
        
        if(tracks) {
            pythonTidal.call('tidal.Tidaler.search_track', [searchText])
        }
        if(artists) {
            pythonTidal.call('tidal.Tidaler.search_artist', [searchText])
        }
        if(albums) {
            pythonTidal.call('tidal.Tidaler.search_album', [searchText])
        }
        if(playlists) {
            pythonTidal.call('tidal.Tidaler.search_playlist', [searchText])
        }
        return true
    }

    // Check if user is authenticated for API operations
    function isAuthenticated() {
        return applicationWindow.settings.access_token && 
               applicationWindow.settings.refresh_token &&
               applicationWindow.settings.access_token !== "" &&
               applicationWindow.settings.refresh_token !== "" &&
               loginTrue
    }
    
    // Post-login settling window: while running, transient API errors are
    // suppressed (see onError). The former Python re-initialize call here was
    // redundant - initialize() already ran before login. - Claude Generated
    Timer {
        id: sessionReinitTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (applicationWindow.settings.debugLevel >= 2) {
                console.log("LOGIN: Post-login settling window ended")
            }
        }
    }
    
    // Track Funktionen
    function playTrackId(id) {
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("TidalApi.playTrackId called with:", id)
        }
        
        // Check authentication before allowing track playback
        if (!isAuthenticated()) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("TidalApi: Cannot play track - not authenticated")
            }
            applicationWindow.showWarningNotification(qsTr("Login Required"), qsTr("Please log in to play music"))
            return false
        }
        
        // Duplicate calls no longer occur: _notifyCurrentTrack emits a single
        // playback-triggering signal, so the former dedup workaround
        // (lastPlayedTrackId/trackPlayInProgress) is gone. - Claude Generated
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("TidalApi: Calling Python backend for track URL:", id)
        }
        
        root.latestRequestedTrackId = String(id)
        pythonTidal.call("tidal.Tidaler.getTrackUrl", [id], function(name) {
            if (applicationWindow.settings.debugLevel >= 2) {
                console.log("TidalApi: Python callback received for track", id, "result type:", typeof name)
            }
        })
    }

    // Claude Generated: Track URL fetching for preloading
    function getTrackUrlForPreload(id) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("TidalApi.getTrackUrlForPreload called with:", id)
        
        // Set a flag to indicate this is a preload request
        root.pendingPreloadId = id.toString()
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("TidalApi: Set pendingPreloadId to:", root.pendingPreloadId)
        
        pythonTidal.call("tidal.Tidaler.getTrackUrl", [id], function(result) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("TidalApi: Preload URL received for track", id)
        })
    }
    
    // Claude Generated: Track URL fetching for crossfade
    function getTrackUrlForCrossfade(id) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("TidalApi.getTrackUrlForCrossfade called with:", id)
        
        // Set a flag to indicate this is a crossfade request
        root.pendingCrossfadeId = id.toString()
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("TidalApi: Set pendingCrossfadeId to:", root.pendingCrossfadeId)
        
        pythonTidal.call("tidal.Tidaler.getTrackUrl", [id], function(result) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("TidalApi: Crossfade URL received for track", id)
        })
    }
    
    // Claude Generated: Track request tracking
    property string pendingPreloadId: ""
    property string latestRequestedTrackId: ""   // newest track asked to play; older replies are dropped
    property double lastErrorShownMs: 0
    property string pendingCrossfadeId: ""

    // Async info fetches via the request queue: never block the UI thread and
    // deduplicate concurrent requests; results also arrive as the matching
    // cacheTrack/cacheAlbum/cacheArtist/cachePlaylist/cacheMix signal, which
    // TidalCache persists. - Claude Generated
    function requestTrackInfo(id, callback) {
        return queueRequest("tidal.Tidaler.getTrackInfo", [id], callback || null)
    }

    function requestAlbumInfo(id, callback) {
        return queueRequest("tidal.Tidaler.getAlbumInfo", [id], callback || null)
    }

    function requestArtistInfo(id, callback) {
        return queueRequest("tidal.Tidaler.getArtistInfo", [id], callback || null)
    }

    function requestPlaylistInfo(id, callback) {
        return queueRequest("tidal.Tidaler.getPlaylistInfo", [id], callback || null)
    }

    function requestMixInfo(id, callback) {
        return queueRequest("tidal.Tidaler.getMixInfo", [id], callback || null)
    }

    // Favorites toggles (single Python bridge; FavoritesManager delegates
    // here) - Claude Generated
    function setTrackFavorite(id, status) {
        pythonTidal.call('tidal.Tidaler.setTrackFavInfo', [id, status])
    }

    function setAlbumFavorite(id, status) {
        pythonTidal.call('tidal.Tidaler.setAlbumFavInfo', [id, status])
    }

    function setArtistFavorite(id, status) {
        pythonTidal.call('tidal.Tidaler.setArtistFavInfo', [id, status])
    }

    function setPlaylistFavorite(id, status) {
        pythonTidal.call('tidal.Tidaler.setPlaylistFavInfo', [id, status])
    }

    // Album Funktionen - Back to simple approach
    function getAlbumTracks(id) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Get album tracks", id)
        pythonTidal.call("tidal.Tidaler.getAlbumTracks", [id])
    }

    // Unified collection loaders - mode ∈ {"replace","append","play_now","play_next","queue"}.
    // Map each logical source to its Python loader; the loader emits a
    // single playlist_load batch which PlaylistManager.applyLoad() consumes.
    readonly property var _collectionLoaders: ({
        "album":            "tidal.Tidaler.playAlbumTracks",
        "album_from_track": "tidal.Tidaler.playAlbumfromTrack",
        "playlist":         "tidal.Tidaler.playPlaylist",
        "mix":              "tidal.Tidaler.playMix",
        "artist_top":       "tidal.Tidaler.playArtistTracks",
        "artist_all":       "tidal.Tidaler.playArtistAllTracks",
        "artist_radio":     "tidal.Tidaler.playArtistRadio",
        "continue":         "tidal.Tidaler.playContinuation",
    })

    function loadCollection(source, id, mode) {
        var pyMethod = _collectionLoaders[source]
        if (!pyMethod) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("TidalApi.loadCollection: unknown source", source)
            return
        }
        pythonTidal.call(pyMethod, [id, mode || "replace"])
    }

    // Artist Funktionen
    // Playlist Funktionen
    // --- playlist editing (own Tidal playlists) and lyrics - Claude Generated
    function createPlaylist(title, description) {
        pythonTidal.call('tidal.Tidaler.createPlaylist', [title, description || ""])
    }
    function editPlaylist(id, title, description) {
        pythonTidal.call('tidal.Tidaler.editPlaylist', [id, title, description === undefined ? null : description])
    }
    function deletePlaylist(id) {
        pythonTidal.call('tidal.Tidaler.deletePlaylist', [id])
    }
    function setPlaylistPublic(id, isPublic) {
        pythonTidal.call('tidal.Tidaler.setPlaylistPublic', [id, isPublic])
    }
    function addTracksToPlaylist(id, trackIds) {
        pythonTidal.call('tidal.Tidaler.addTracksToPlaylist', [id, trackIds])
    }
    function removeTracksFromPlaylist(id, trackIds) {
        pythonTidal.call('tidal.Tidaler.removeTracksFromPlaylist', [id, trackIds])
    }
    function getPlaylistTrackIds(id) {
        pythonTidal.call('tidal.Tidaler.getPlaylistTrackIds', [id])
    }
    function getLyrics(trackId) {
        pythonTidal.call('tidal.Tidaler.getLyrics', [trackId])
    }

    function getPersonalPlaylists() {
        pythonTidal.call('tidal.Tidaler.getPersonalPlaylists', [])
    }

    function getForYouPage() {
        pythonTidal.call('tidal.Tidaler.getForYouPage', [])
    }

    function getRecentPage() {
        pythonTidal.call('tidal.Tidaler.getRecentPage', [])
    }

    function getFavoriteAlbums() {
        pythonTidal.call('tidal.Tidaler.getFavoriteAlbums', [])
    }

    function getFavoriteTracks() {
        pythonTidal.call('tidal.Tidaler.getFavoriteTracks', [])
    }

    function getFavoriteArtists() {
        pythonTidal.call('tidal.Tidaler.getFavoriteArtists', [])
    }

    function getDailyMixes() {
        pythonTidal.call('tidal.Tidaler.getDailyMixes', [])
    }

    function getRadioMixes() {
        pythonTidal.call('tidal.Tidaler.getRadioMixes', [])
    }

    function getTopArtists() {
        pythonTidal.call('tidal.Tidaler.getTopArtists', [])
    }

    function getPlaylistTracks(id) {
        pythonTidal.call('tidal.Tidaler.getPlaylistTracks', [id])
    }

    function getMixTracks(id) {
        pythonTidal.call('tidal.Tidaler.getMixTracks', [id])
    }

    function getFavorites() {
        pythonTidal.call('tidal.Tidaler.get_favorite_tracks', [])
    }

    function getAlbumsofArtist(artistid) {
        pythonTidal.call('tidal.Tidaler.getAlbumsofArtist', [artistid])
    }

    function getTopTracksofArtist(artistid) {
        pythonTidal.call('tidal.Tidaler.getTopTracksofArtist', [artistid])
    }

    // All tracks of an artist, paged and capped in the REST client.
    // - Claude Generated
    function getAllTracksofArtist(artistid) {
        pythonTidal.call('tidal.Tidaler.getAllTracksofArtist', [artistid])
    }

    // - Claude Generated
    function getAlbumReview(id) {
        pythonTidal.call('tidal.Tidaler.getAlbumReview', [id])
    }

    function getArtistRadio(artistid) {
        pythonTidal.call('tidal.Tidaler.getArtistRadio', [artistid])
    }

    function getSimiliarArtist(artistid) {
        pythonTidal.call('tidal.Tidaler.getSimiliarArtist', [artistid])
    }

    // ROOT CAUSE FIX: Complete search requests when Python results arrive
    function completeSearchRequest(resultType, resultData) {
        // Find active genericSearch requests and complete them
        var completedRequests = []
        for (var requestId in pendingRequests) {
            var request = pendingRequests[requestId]
            if (request.method === "tidal.Tidaler.genericSearch") {
                completedRequests.push(requestId)
            }
        }

        // Complete all search requests
        for (var i = 0; i < completedRequests.length; i++) {
            completeRequest(completedRequests[i], {type: resultType, data: resultData})
        }

        // FALLBACK: If no pending requests found, force reset processing state
        if (completedRequests.length === 0 && processingQueue) {
            processingQueue = false
        }
    }
}


