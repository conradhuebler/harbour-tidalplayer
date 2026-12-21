import QtQuick 2.0
import Sailfish.Silica 1.0
import QtMultimedia 5.6
import Amber.Mpris 1.0

Item {
    id: mediaHandler

    // Media properties
    property string media_source
    property string track_id
    property string track_name
    property string album_name
    property string artist_name
    property string artwork_url
    property int track_duration

    property alias playlist: dualAudioManager.playlist
    property alias dualAudioManager: dualAudioManager
    
    // Track Preloading properties - Claude Generated  
    property bool preloadingEnabled: applicationWindow.settings.enableTrackPreloading || false
    property string nextTrackUrl: ""
    property string nextTrackId: ""
    property bool preloadInProgress: false
    property bool expectingPreloadResponse: false
    
    // Debug: Monitor preloading state changes
    onPreloadingEnabledChanged: {
        if (settings.debugLevel >= 1) {
            console.log("MEDIA: Track preloading", preloadingEnabled ? "enabled" : "disabled")
        }
    }
    
    // Dual Audio Manager for seamless transitions - Claude Generated
    DualAudioManager {
        id: dualAudioManager
        preloadingEnabled: mediaHandler.preloadingEnabled
        // 0 ("None") is a valid choice: only an unset value falls back to 1, the timer fade
        crossfadeMode: applicationWindow.settings.crossfadeMode !== undefined ? applicationWindow.settings.crossfadeMode : 1
        crossfadeTimeMs: applicationWindow.settings.crossfadeTimeMs || 1000  // Default: 1 second
        playerVolume: player_volume
        trackVolume: track_volume
        
        onPositionChanged: {
            mediaHandler.mediaPositionChanged()

            // the stream really plays (moves): earlier failures are history
            if (position > 1000 && (failureSkips > 0 || failureRetries > 0)) {
                failureSkips = 0
                failureRetries = 0
            }

            // MPRIS clients poll the position; about once a second (or after a
            // seek/new track) is enough. - Claude Generated
            if (Math.abs(position - mediaHandler.lastMprisPosition) >= 1000) {
                mediaHandler.lastMprisPosition = position
                mprisPlayer.position = position
            }

            // Debug every 30 seconds to avoid spam (position is in ms)
            if (settings.debugLevel >= 2) {
                var posSec = Math.floor(position / 1000)
                if (posSec > 0 && posSec % 30 === 0) {
                    var timeLeft = (duration - position) / 1000
                    console.log("MediaHandler: Position debug - timeLeft:", timeLeft + "s", "preloadInProgress:", preloadInProgress)
                }
            }

            // Trigger preload when 10 seconds left
            if (preloadingEnabled && !preloadInProgress && duration > 0) {
                var timeLeftPreload = (duration - position) / 1000
                if (timeLeftPreload <= 10 && timeLeftPreload > 0) {
                    if (settings.debugLevel >= 1)
                        console.log("MediaHandler: 10 seconds left, attempting preload")
                    tryPreloadNextTrack()
                }
            }
        }
        
        onDurationChanged: {
            // track_duration is in seconds everywhere (cache, statistics,
            // MPRIS length below); the player's duration is in milliseconds.
            if (duration > 0) {
                track_duration = Math.round(duration / 1000)
            }
            mediaHandler.mediaDurationChanged()
        }
        
        onPlaybackStateChanged: {
            mediaHandler.mediaPlaybackStateChanged()
            
            // Update MPRIS status based on playback state
            if (state === Audio.PlayingState) {
                // (the failure counters reset only once the position moves: PlayingState also
                // arrives at play(), before the stream could have failed)
                mprisPlayer.playbackStatus = Mpris.Playing
            } else if (state === Audio.PausedState) {
                mprisPlayer.playbackStatus = Mpris.Paused
                // Persist position immediately on pause so resume stays accurate
                // despite the longer autosave interval - Claude Generated
                if (applicationWindow.settings)
                    applicationWindow.settings.saveCurrentState()
            } else if (state === Audio.StoppedState) {
                mprisPlayer.playbackStatus = Mpris.Stopped
            }
        }
        
        onTrackFinished: {
            if (Date.now() < suppressAutoNextUntil) {
                suppressAutoNextUntil = 0
                return
            }
            // Try seamless transition first
            if (playlistManager.canNext) {
                if (dualAudioManager.switchToPreloadedTrack()) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("MediaHandler: Seamless transition successful")
                    playlistManager.nextTrack()
                    updateTrackInfoFromPlaylist()
                } else {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("MediaHandler: Auto-advancing to next track (normal)")
                    playlistManager.nextTrack()
                }
                return
            }
            // No next track available right now. If a collection is still
            // being loaded from the backend, defer the decision until the
            // batch arrives (or the load fails / times out) - otherwise we
            // would prematurely declare the playlist finished while more
            // tracks are on the wire.
            if (playlistManager.isLoadingCollection) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("MediaHandler: Track ended while collection still loading - deferring next-track decision")
                deferredNextConnections.target = playlistManager
                return
            }
            // Opt-in: carry on with similar music instead of stopping.
            if (playlistManager.continueQueue()) {
                deferredNextConnections.target = playlistManager
                return
            }
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Playlist finished")
            playlistManager.playlistFinished()
        }
        
        onPlayerError: {
            console.error("MediaHandler: Playback error:", maskUrl(error), "timestamp:", Date.now())
            mprisPlayer.playbackStatus = Mpris.Stopped

            // Handle URL expiry (403 Forbidden) - retry with fresh URL from API,
            // at most twice per failure series
            var errorStr = String(error)
            if ((errorStr.indexOf("Forbidden") !== -1 || errorStr.indexOf("403") !== -1)
                    && failureRetries < 2) {
                failureRetries++
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("MediaHandler: URL expired (403) - retrying with fresh URL from API")
                }

                // Drop the stale URL from the internal playlist so the player
                // doesn't immediately re-attempt the same expired source via
                // DualAudioManager's onCurrentIndexChanged handler.
                dualAudioManager.clearPlaylist()

                // Get current track ID and retry via API
                var trackId = playlistManager.currentId()
                if (trackId && trackId > 0) {
                    // Request fresh URL from API
                    tidalApi.playTrackId(trackId)
                }
                return
            }

            // Any other error (or a 403 that keeps coming): the player is
            // Stopped now, which no longer counts as "track finished" - skip
            // on explicitly, with a cap so a dead connection cannot loop.
            skipAfterFailure("player error")
        }
        
        onTrackInfoChanged: {
            if (settings.debugLevel >= 2) {
                console.log("MEDIA: Track info changed, updating...")
            }
            updateTrackInfoFromPlaylist()
        }
    }
    
    // Active player reference for compatibility
    readonly property var activePlayer: dualAudioManager.activePlayer
    readonly property var audio_player: activePlayer
    
    // Playback state
    property bool player_available: playlist.itemCount > 0
    property double player_volume: 1.0
    property double track_volume: 1.0
    // One-shot suppression of a spurious trackFinished right after a manual
    // track change. Deadline-based instead of the old blockAutoNext boolean,
    // which could get stuck and needed a self-healing reset timer.
    // - Claude Generated
    property double suppressAutoNextUntil: 0

    // A manual track change: ignore a spurious trackFinished for a moment,
    // drop a pending "advance when the collection arrives", and start the
    // failure count anew. - Claude Generated
    function suppressAutoNext() {
        suppressAutoNextUntil = Date.now() + 200
        deferredNextConnections.target = null
        failureSkips = 0
        failureRetries = 0
    }

    // Playback failures in a row (unavailable track, player error) that were
    // answered with "next track". Reset when something plays or by the user.
    property int failureSkips: 0
    property int failureRetries: 0
    readonly property int maxFailureSkips: 3
    property real lastMprisPosition: -10000

    // Strips the query string (tokens, signatures) from a stream URL, or from
    // any text that contains one, before it is logged. - Claude Generated
    function maskUrl(url) {
        if (url === undefined || url === null)
            return "NULL"
        return String(url).replace(/\?[^\s"']*/g, "?***")
    }

    function clearTrackMetadata() {
        track_id = ""
        track_name = ""
        album_name = ""
        artist_name = ""
        artwork_url = ""
        track_duration = 0
    }

    // The requested track cannot be played. Moves on to the next one, at most
    // maxFailureSkips times in a row; the old track's metadata does not stay
    // behind. - Claude Generated
    function skipAfterFailure(reason) {
        resetPreloadState()
        expectingCrossfadeResponse = false
        clearTrackMetadata()
        if (failureSkips >= maxFailureSkips) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: giving up after", failureSkips, "failed tracks in a row (" + reason + ")")
            dualAudioManager.stop()
            return
        }
        failureSkips++
        if (playlistManager.canNext) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: skipping unplayable track (" + reason + "), skip", failureSkips)
            playlistManager.nextTrack()
            updateTrackInfoFromPlaylist()
        } else {
            dualAudioManager.stop()
            playlistManager.playlistFinished()
        }
    }

    // When a track ends while a collection is still being fetched we
    // attach to playlistManager.listChanged via this Connections object
    // and retry the advance once new tracks arrive.
    function resolveDeferred() {
        if (deferredNextConnections.target === null)
            return
        if (playlistManager.canNext) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Deferred advance - tracks arrived, advancing")
            deferredNextConnections.target = null
            playlistManager.nextTrack()
        } else if (!playlistManager.isLoadingCollection) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Deferred advance - load done, no next track")
            deferredNextConnections.target = null
            playlistManager.playlistFinished()
        }
    }

    Connections {
        id: deferredNextConnections
        target: null
        onListChanged: mediaHandler.resolveDeferred()
        // a failed or abandoned load ends without any list change
        onIsLoadingCollectionChanged: mediaHandler.resolveDeferred()
    }

    // Nothing waits forever: if neither tracks nor a failure arrive, finish.
    Timer {
        interval: 30000
        repeat: false
        running: deferredNextConnections.target !== null
        onTriggered: {
            if (deferredNextConnections.target !== null) {
                deferredNextConnections.target = null
                playlistManager.playlistFinished()
            }
        }
    }
    
    // Compatibility properties for existing code
    readonly property real position: dualAudioManager.activePlayer ? dualAudioManager.activePlayer.position : 0
    readonly property real duration: dualAudioManager.activePlayer ? dualAudioManager.activePlayer.duration : 0
    // Master output volume, 0..1. A plain property on purpose: writing it
    // (also from the sleep timer's fade) goes through onVolumeChanged to
    // player_volume -> DualAudioManager.applyVolumes() and so reaches the
    // Audio elements; it used to be a binding that the first write dropped
    // without changing any sound. - Claude Generated
    property real volume: 1.0
    onVolumeChanged: {
        var v = Math.max(0, Math.min(1, volume))
        if (v !== player_volume)
            player_volume = v
    }
    function setVolume(v) {
        volume = v
    }
    readonly property int playbackState: dualAudioManager.activePlayer ? dualAudioManager.activePlayer.playbackState : Audio.StoppedState
    readonly property int status: dualAudioManager.activePlayer ? dualAudioManager.activePlayer.status : Audio.UnknownStatus
    readonly property string source: dualAudioManager.currentTrackUrl
    readonly property bool isPlaying: dualAudioManager.activePlayer ? (dualAudioManager.activePlayer.playbackState === Audio.PlayingState) : false
    
    // Current track info (compatibility) - separate properties to avoid binding conflicts
    property string current_track_title: ""
    property string current_track_artist: ""
    property string current_track_album: ""
    property string current_track_image: ""
    property int current_track_duration: 0

    // Custom signals (avoid duplicate names)
    signal mediaPositionChanged()
    signal mediaDurationChanged()
    signal mediaPlaybackStateChanged()
    signal currentTrackChanged(var trackInfo)

    // MPRIS integration using Amber.Mpris
    MprisPlayer {
        id: mprisPlayer

        serviceName: "tidalplayer"
        identity: "Tidal Music Player"
        supportedUriSchemes: ["http", "https"]
        supportedMimeTypes: ["audio/mpeg", "audio/flac", "audio/x-vorbis+ogg"]

        canControl: true
        canGoNext: playlistManager.canNext
        canGoPrevious: playlistManager.canPrev
        canPause: player_available
        canPlay: player_available
        canSeek: dualAudioManager.activePlayer ? dualAudioManager.activePlayer.seekable : false
        canQuit: false
        canRaise: true
        hasTrackList: true
        playbackStatus: Mpris.Stopped
        loopStatus: Mpris.LoopNone
        shuffle: false
        volume: player_volume

        // MPRIS control handlers
        onPauseRequested: {
            dualAudioManager.pause()
        }

        onPlayRequested: {
            dualAudioManager.play()
        }

        onPlayPauseRequested: {
            if (isPlaying) {
                dualAudioManager.pause() 
            } else {
                dualAudioManager.play()
            }
        }

        onStopRequested: {
            dualAudioManager.stop()
        }

        onNextRequested: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log('MPRIS: Next requested')
            suppressAutoNext()
            
            // Enhanced: Try immediate switch if preloading enabled
            if (preloadingEnabled && playlistManager.canNext) {
                var nextIndex = playlistManager.currentIndex + 1
                if (nextIndex < playlistManager.size) {
                    var nextTrackId = playlistManager.requestPlaylistItem(nextIndex)
                    if (nextTrackId) {
                        var nextTrackInfo = cacheManager.getTrackInfo(nextTrackId)
                        if (nextTrackInfo && nextTrackInfo.url) {
                            var bufferProgress = getInactivePlayerBufferProgress()
                            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                                console.log('MPRIS: Next - buffer progress:', bufferProgress)
                            
                            if (switchToTrackImmediately(nextTrackInfo.url, nextTrackId)) {
                                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                                    console.log('MPRIS: Next - seamless switch successful')
                                playlistManager.nextTrack()
                                return
                            }
                        }
                    }
                }
            }
            
            // Fallback to normal next
            playlistManager.nextTrackClicked()
        }

        onPreviousRequested: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log('MPRIS: Previous requested')
            
            // Enhanced: Try immediate switch if preloading enabled
            if (preloadingEnabled && playlistManager.canPrev) {
                var prevIndex = playlistManager.currentIndex - 1
                if (prevIndex >= 0) {
                    var prevTrackId = playlistManager.requestPlaylistItem(prevIndex)
                    if (prevTrackId) {
                        var prevTrackInfo = cacheManager.getTrackInfo(prevTrackId)
                        if (prevTrackInfo && prevTrackInfo.url) {
                            var bufferProgress = getInactivePlayerBufferProgress()
                            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                                console.log('MPRIS: Previous - buffer progress:', bufferProgress)
                            
                            if (switchToTrackImmediately(prevTrackInfo.url, prevTrackId)) {
                                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                                    console.log('MPRIS: Previous - seamless switch successful')
                                playlistManager.previousTrack()
                                return
                            }
                        }
                    }
                }
            }
            
            // Fallback to normal previous
            playlistManager.previousTrackClicked()
        }

        // MPRIS sends microseconds, the player works in milliseconds.
        // Seek's offset is relative to the current position.
        onSeekRequested: {
            var newPos = mediaHandler.position + (offset / 1000)
            if (newPos < 0)
                newPos = 0
            if (newPos <= mediaHandler.duration) {
                dualAudioManager.seek(newPos)
            }
        }

        onSetPositionRequested: {
            var seekPos = position / 1000
            if (seekPos >= 0 && seekPos <= mediaHandler.duration) {
                dualAudioManager.seek(seekPos)
            }
        }
    }

    // Forget what was playing (logout): the player, the cover and the lock screen show nothing of the old account.
    function clearTrackInfo() {
        track_id = ""
        track_name = ""
        album_name = ""
        artist_name = ""
        artwork_url = ""
        track_duration = 0
        mprisPlayer.metaData.length = 0
    }

    // Update MPRIS metadata when track properties change
    onTrack_nameChanged: {
        mprisPlayer.metaData.title = track_name
    }

    onAlbum_nameChanged: {
        mprisPlayer.metaData.albumTitle = album_name
    }

    onArtist_nameChanged: {
        mprisPlayer.metaData.contributingArtist = artist_name
    }

    onArtwork_urlChanged: {
        mprisPlayer.metaData.artUrl = artwork_url
    }

    onTrack_durationChanged: {
        if (track_duration > 0) {
            mprisPlayer.metaData.length = track_duration * 1000000  // Convert to microseconds
        }
    }

    onPlayer_volumeChanged: {
        dualAudioManager.playerVolume = player_volume
        if (volume !== player_volume)
            volume = player_volume
    }

    onTrack_volumeChanged: {
        dualAudioManager.trackVolume = track_volume
    }

    // Public API functions
    // Remembers when play() last had to load the queue's current track, so that
    // a play() which follows right behind setSource() (it is called by the load
    // path itself) can never start another load. - Claude Generated
    property double _loadForPlayAt: 0

    function play() {
        // A queue restored at app start has a current track but nothing loaded
        // yet: starting the player alone would do nothing. Load the track first.
        var nothingLoaded = (media_source === undefined || media_source === null || String(media_source) === "")
        if (nothingLoaded && playlistManager.currentIndex >= 0 && playlistManager.size > 0
                && Date.now() - _loadForPlayAt > 5000) {
            _loadForPlayAt = Date.now()
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: play with nothing loaded - starting the current queue track")
            playlistManager._notifyCurrentTrack()
            return
        }
        dualAudioManager.play()
    }

    function pause() {
        dualAudioManager.pause()
    }

    function stop() {
        dualAudioManager.stop()
    }

    function seek(position) {
        dualAudioManager.seek(position)
    }

    function setSource(url) {
        if (applicationWindow.settings.debugLevel >= 1) {
            if (url) {
                console.log("MediaHandler: Setting source:", maskUrl(url))
            } else {
                console.log("MediaHandler: Setting source: NULL")
            }
        }
        media_source = url
        dualAudioManager.setSource(url)
    }

    function playUrl(url) {
        if (applicationWindow.settings.debugLevel >= 1) {
            if (settings.debugLevel >= 2) {
                if (url) {
                    console.log("MEDIA: Playing URL:", maskUrl(url), "- preloading:", preloadingEnabled)
                } else {
                    console.log("MEDIA: Playing URL: NULL - preloading:", preloadingEnabled)
                }
            }
        }
        // not suppressAutoNext(): a URL that arrived must not reset the
        // failure count (a player error right after it would then loop)
        suppressAutoNextUntil = Date.now() + 200
        deferredNextConnections.target = null
        setSource(url)
        play()
        
        // Reset preload state when new track starts
        if (applicationWindow.settings.debugLevel >= 2) {
            console.log("MediaHandler: Resetting preload state for new track")
        }
        resetPreloadState()
    }
    
    // Enhanced: Play track with immediate switching capability
    function playTrackWithImmediateSwitch(trackId, url) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Playing track with immediate switch:", trackId)
        
        // Try immediate switch first if preloading enabled
        if (preloadingEnabled && switchToTrackImmediately(url, trackId)) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Track played via immediate switch")
            return true
        } else {
            // Fallback to normal URL playing
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Using normal playback for track")
            playUrl(url)
            return false
        }
    }

    // Playlist management
    function clearPlaylist() {
        dualAudioManager.clearPlaylist()
    }

    // Preload Functions - Claude Generated
    /**
     * Attempts to preload the next track in background
     */
    function tryPreloadNextTrack() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: tryPreloadNextTrack called - enabled:", preloadingEnabled, "inProgress:", preloadInProgress)
        
        if (!preloadingEnabled || preloadInProgress) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Preload skipped - not enabled or already in progress")
            return
        }
        
        // Get next track ID from playlist manager
        var nextIndex = playlistManager.currentIndex + 1
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Current index:", playlistManager.currentIndex, "Next index:", nextIndex, "Playlist size:", playlistManager.size)
        
        if (nextIndex >= playlistManager.size) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: No next track to preload")
            return
        }
        
        var nextTrackId = playlistManager.requestPlaylistItem(nextIndex)
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Next track ID:", nextTrackId, "Current track ID:", track_id)
        
        if (!nextTrackId || nextTrackId === track_id) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Invalid or same track ID, skipping preload")
            return
        }
        
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Starting preload for track", nextTrackId)
        preloadInProgress = true
        expectingPreloadResponse = true
        mediaHandler.nextTrackId = nextTrackId
        
        // Request URL for next track
        tidalApi.getTrackUrlForPreload(nextTrackId)
    }
    
    /**
     * Sets the preloaded URL in the DualAudioManager
     */
    function setPreloadUrl(url) {
        if (!preloadingEnabled || !preloadInProgress) {
            return
        }
        
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Starting preload in DualAudioManager:", maskUrl(url))
        nextTrackUrl = url
        
        // Use DualAudioManager's preload functionality
        if (dualAudioManager.startPreload(nextTrackId, url)) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Preload started successfully")
        } else {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Failed to start preload")
            resetPreloadState()
        }
    }
    
    /**
     * Sets the crossfade URL and initiates crossfade
     */
    function setCrossfadeUrl(url, trackId) {
        if (!preloadingEnabled) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("MediaHandler: Crossfade not enabled, falling back to normal playback")
            }
            playUrl(url)
            return
        }
        
        if (applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Starting crossfade in DualAudioManager:", maskUrl(url), "for track", trackId)
        
        // Set track ID immediately for proper track info display
        dualAudioManager.currentTrackId = trackId
        dualAudioManager.currentTrackUrl = url
        
        // Use DualAudioManager's crossfade functionality
        if (dualAudioManager.crossfadeToTrack(url, trackId)) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Crossfade started successfully")
            // Update track info immediately
            updateTrackInfoFromPlaylist()
        } else {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Failed to start crossfade, using normal playback")
            playUrl(url)
        }
    }
    
    /**
     * Resets preload state
     */
    function resetPreloadState() {
        preloadInProgress = false
        nextTrackUrl = ""
        nextTrackId = ""
        expectingPreloadResponse = false
        dualAudioManager.resetPreloadState()
    }
    
    /**
     * Updates track info from current playlist position or crossfade track
     */
    function updateTrackInfoFromPlaylist() {
        var trackId = ""
        
        if (settings.debugLevel >= 3) {
            console.log("MEDIA: updateTrackInfoFromPlaylist - currentTrackId:", dualAudioManager.currentTrackId, "currentIndex:", playlistManager.currentIndex)
        }
        
        // Priority: playlist track ID, fallback to crossfade track ID
        if (playlistManager.currentIndex >= 0) {
            var playlistTrackId = playlistManager.currentId()
            if (playlistTrackId) {
                trackId = playlistTrackId
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("MediaHandler: Using playlist track ID:", trackId)
                // Update DualAudioManager to stay in sync
                if (dualAudioManager.currentTrackId !== trackId) {
                    dualAudioManager.currentTrackId = trackId
                }
            }
        } else if (dualAudioManager.currentTrackId) {
            trackId = dualAudioManager.currentTrackId
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Using crossfade track ID:", trackId)
        }
        
        if (trackId) {
            var trackInfo = cacheManager.getTrackInfo(trackId)
            if (trackInfo) {
                track_id = trackId
                track_name = trackInfo.title || ""
                album_name = trackInfo.album || ""
                artist_name = trackInfo.artist || ""
                artwork_url = trackInfo.image || ""
                track_duration = trackInfo.duration || 0
                
                // Update compatibility properties
                current_track_title = track_name
                current_track_artist = artist_name
                current_track_album = album_name
                current_track_image = artwork_url
                current_track_duration = track_duration
                
                if (settings.debugLevel >= 2) {
                    console.log("MEDIA: Updated track info for", track_name, "by", artist_name)
                }
                
                // Emit signals for MiniPlayer and other components
                var trackData = {
                    trackid: trackId,
                    track_num: playlistManager.currentIndex + 1,
                    title: track_name,
                    artist: artist_name,
                    album: album_name,
                    image: artwork_url,
                    duration: track_duration
                }
                
                currentTrackChanged(trackData)
                
                // Also emit currentPlayback for Cover page compatibility
                if (tidalApi) {
                    tidalApi.currentPlayback(trackData)
                }
            }
        }
    }

    // Handle preload and crossfade responses - Claude Generated
    Connections {
        target: tidalApi
        onCacheTrack: {
            // Cache lookups are async-first: if the current track's metadata
            // was missing when updateTrackInfoFromPlaylist ran, fill it in
            // once the info arrives. - Claude Generated
            if (track_info && String(track_info.trackid) === String(track_id) && !track_name)
                updateTrackInfoFromPlaylist()
        }
        onPlaybackFailed: {
            var failed = String(trackId)
            var current = String(playlistManager.currentId())
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: playback failed for track", failed, "current:", current, "-", message)
            if (failed !== current) {
                // a preload (or a reply for a track that is no longer the
                // current one) failed: forget the expectation, keep playing
                if (failed === String(nextTrackId))
                    resetPreloadState()
                if (failed === String(crossfadeTrackId))
                    expectingCrossfadeResponse = false
                return
            }
            // the requested track itself - with preloading on this is the
            // crossfade request, otherwise the plain play request
            skipAfterFailure("unavailable")
        }

        onPreloadUrlReady: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Preload URL ready - expecting:", expectingPreloadResponse, "trackId:", trackId, "nextTrackId:", nextTrackId)
            if (expectingPreloadResponse && trackId.toString() === nextTrackId.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("MediaHandler: Received preload URL for track", trackId, "URL:", maskUrl(url))
                setPreloadUrl(url)
                expectingPreloadResponse = false
            } else {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("MediaHandler: Unexpected preload response for track", trackId, "(expected:", nextTrackId, ")")
            }
        }
        
        onCrossfadeUrlReady: {
            if (applicationWindow.settings.debugLevel >= 2) {
                console.log("MediaHandler: Crossfade URL ready - expecting:", expectingCrossfadeResponse, "trackId:", trackId, "crossfadeTrackId:", crossfadeTrackId)
            }
            if (expectingCrossfadeResponse && trackId.toString() === crossfadeTrackId.toString()) {
                if (applicationWindow.settings.debugLevel >= 1)
                    console.log("MediaHandler: Received crossfade URL for track", trackId, "URL:", maskUrl(url))
                setCrossfadeUrl(url, trackId)
                expectingCrossfadeResponse = false
            } else {
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("MediaHandler: Unexpected crossfade response for track", trackId, "(expected:", crossfadeTrackId, ")")
                }
            }
        }
    }

    // Enhanced: Immediate track switching for Next/Previous/Selection - Claude Generated
    function switchToTrackImmediately(url, trackId) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Attempting immediate track switch to", trackId)
        
        // Use DualAudioManager's crossfade switching for seamless transitions
        if (dualAudioManager.crossfadeToTrack(url, trackId)) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Crossfade switch initiated")
            // Update track info after successful switch
            updateTrackInfoFromPlaylist()
            return true
        } else {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("MediaHandler: Crossfade switch not possible, falling back to normal loading")
            return false
        }
    }
    
    function getInactivePlayerBufferProgress() {
        return dualAudioManager.getInactivePlayerBufferProgress()
    }
    
    // Enhanced: Request track for crossfade - load URL in background while current plays
    function requestTrackForCrossfade(trackId) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("MediaHandler: Requesting track for crossfade:", trackId)
        
        // Set up crossfade request - track will switch when URL is ready
        crossfadeTrackId = trackId
        expectingCrossfadeResponse = true
        
        // Request URL but handle as crossfade instead of normal playback
        tidalApi.getTrackUrlForCrossfade(trackId)
        
        return true
    }
    
    // Properties for crossfade requests
    property string crossfadeTrackId: ""
    property bool expectingCrossfadeResponse: false

    // Helper functions
    function seconds_to_minutes_seconds(total_seconds) {
        if (isNaN(total_seconds)) return "00:00"
        var minutes = Math.floor(total_seconds / 60)
        var seconds = Math.floor(total_seconds % 60)
        return minutes + ":" + ("00" + seconds).slice(-2)
    }

    Component.onCompleted: {
        if (settings.debugLevel >= 1) {
            console.log("MEDIA: Initialized with Amber.Mpris")
            console.log("MEDIA: Track preloading setting:", preloadingEnabled)
        }
        
        // Set up property bindings after component creation to avoid conflicts
        current_track_title = Qt.binding(function() { return track_name })
        current_track_artist = Qt.binding(function() { return artist_name })
        current_track_album = Qt.binding(function() { return album_name })
        current_track_image = Qt.binding(function() { return artwork_url })
        current_track_duration = Qt.binding(function() { return track_duration })
    }
}
