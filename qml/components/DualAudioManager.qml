import QtQuick 2.0
import QtMultimedia 5.6

// Dual Audio Player Manager for seamless transitions - Claude Generated
Item {
    id: dualManager

    // Properties
    property bool preloadingEnabled: false
    property bool player1Active: true
    property double playerVolume: 1.0
    property double trackVolume: 1.0

    // Crossfade modes: 0=No Fade, 1=Timer Fade, 2=Buffer Dependent Fade, 3=Buffer Fade-Out Only
    property int crossfadeMode: 1  // Default: Timer Fade
    property int crossfadeTimeMs: 2000  // Configurable fade time (reduced from 3500ms)

    // Volume control. Each player's volume is computed in one place,
    // applyVolumes(), from (active?, crossfade override, normalVolume). Nothing
    // else writes Audio.volume and nothing binds it, so no write can drop a
    // binding. - Claude Generated
    property real normalVolume: playerVolume * trackVolume

    // Crossfade volume overrides (set during crossfade)
    property real player1CrossfadeVolume: -1  // -1 means use normal volume
    property real player2CrossfadeVolume: -1  // -1 means use normal volume

    onNormalVolumeChanged: applyVolumes()
    onPlayer1ActiveChanged: applyVolumes()

    function targetVolume(player) {
        var override = (player === audioPlayer1) ? player1CrossfadeVolume : player2CrossfadeVolume
        if (override >= 0)
            return override
        // from player1Active itself: player.isActive is a binding to it and may not have updated yet
        // when this runs from onPlayer1ActiveChanged
        return ((player === audioPlayer1) === player1Active) ? normalVolume : 0.0
    }

    function applyVolumes() {
        var v1 = targetVolume(audioPlayer1)
        var v2 = targetVolume(audioPlayer2)
        if (audioPlayer1.volume !== v1) audioPlayer1.volume = v1
        if (audioPlayer2.volume !== v2) audioPlayer2.volume = v2
    }

    Component.onCompleted: applyVolumes()

    // Preload state
    property string nextTrackUrl: ""
    property string nextTrackId: ""
    property bool preloadInProgress: false

    // Current track info
    property string currentTrackId: ""
    property string currentTrackUrl: ""

    // Signals for MediaHandler
    signal positionChanged(real position, real duration)
    signal durationChanged(real duration)
    signal playbackStateChanged(int state)
    signal trackFinished()
    signal preloadReady()
    signal playerError(string error)
    signal trackInfoChanged()

    // Player references - exported for Settings display
    property AudioPlayerComponent audioPlayer1: audioPlayer1
    property AudioPlayerComponent audioPlayer2: audioPlayer2
    
    // Active player reference
    property AudioPlayerComponent activePlayer: player1Active ? audioPlayer1 : audioPlayer2
    property AudioPlayerComponent inactivePlayer: player1Active ? audioPlayer2 : audioPlayer1

    // Timer for track info updates
    Timer {
        id: trackInfoUpdateTimer
        interval: 50
        repeat: false
        onTriggered: trackInfoChanged()
    }
    
    // Timer for unlocking player switch after immediate switches
    Timer {
        id: unlockTimer
        interval: 100  // Brief delay
        repeat: false
        onTriggered: playerSwitchLocked = false
    }

    // Crossfade state tracking
    property real fadeStartTime: 0
    property bool crossfadeInProgress: false
    property bool playerSwitchLocked: false  // Prevent concurrent switches
    property bool trackFinishedSignaled: false  // Prevent duplicate trackFinished signals

    // Audio Player 1 with Playlist
    AudioPlayerComponent {
        id: audioPlayer1
        playerId: "Player1"
        isActive: player1Active
        hasPlaylist: true
        parentManager: dualManager

        playlist: Playlist {
            id: playlistItem
            playbackMode: Playlist.Sequential

            onCurrentItemSourceChanged: {
                if (audioPlayer1.isActive && currentItemSource) {
                    if (applicationWindow.settings.debugLevel >= 1)
                        console.log('DualAudioManager: Playlist track changed to:', mediaController.maskUrl(currentItemSource))
                    currentTrackUrl = currentItemSource
                    trackInfoUpdateTimer.start()
                }
            }

            // WICHTIG: Automatischer Titelwechsel über Playlist
            onItemInserted: function(start_index, end_index) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log('DualAudioManager: Items inserted:', start_index, '-', end_index)
            }

            // Playlist automatic next track
            onCurrentIndexChanged: {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log('DualAudioManager: Playlist index changed to:', currentIndex)
                if (audioPlayer1.isActive && currentItemSource) {
                    // Only update URL and track info - don't auto-advance (handled by EndOfMedia)
                    currentTrackUrl = currentItemSource
                    trackInfoUpdateTimer.start()
                }
            }
        }

        onPlayerPlaying: {
            if (isActive) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 started playing")
                trackFinishedSignaled = false  // Reset flag when new track starts
                dualManager.playbackStateChanged(Audio.PlayingState)
            }
        }

        onPlayerPaused: {
            if (isActive) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 paused")
                dualManager.playbackStateChanged(Audio.PausedState)
            }
        }

        onPlayerStopped: {
            if (isActive) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 stopped")
                // A stop is not the end of a track: user stop, MPRIS stop,
                // logout, a source change and player errors all end up here.
                // trackFinished comes from EndOfMedia only (onPlayerStatusChanged).
                dualManager.playbackStateChanged(Audio.StoppedState)
            }
        }

        onPlayerError: {
            if (isActive) {
                dualManager.playerError(error)
            }
        }

        onPlayerPositionChanged: {
            if (isActive) {
                dualManager.positionChanged(position, duration)

                if (preloadingEnabled && !preloadInProgress && duration > 0) {
                    var timeLeft = (duration - position) / 1000
                    if (timeLeft <= 10 && timeLeft > 0) {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("DualAudioManager: Player1 - triggering preload")
                        triggerPreload()
                    }
                }
            }
        }

        onPlayerDurationChanged: {
            if (isActive) {
                dualManager.durationChanged(duration)
            }
        }

        onPlayerPlaybackStateChanged: {
            if (isActive) {
                dualManager.playbackStateChanged(state)
            }
        }

        onPlayerStatusChanged: {
            // KORRIGIERT: EndOfMedia für automatischen Titelwechsel
            if (isActive && status === Audio.EndOfMedia) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 reached end of media")

                // Only block auto-advance if there's an ongoing crossfade to a different track
                // Allow auto-advance if it's part of the normal playlist flow
                if (playerSwitchLocked && crossfadeInProgress) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("DualAudioManager: Auto-advance blocked - crossfade in progress")
                    return
                }

                // Check if next track is preloaded and ready for seamless switch
                if (preloadingEnabled && nextTrackId && inactivePlayer.isReady()) {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("DualAudioManager: Auto-advance using preloaded track - seamless switch!")
                    
                    // Use preloaded track for seamless transition
                    player1Active = !player1Active
                    currentTrackUrl = nextTrackUrl
                    currentTrackId = nextTrackId
                    
                    activePlayer.startPlayback()
                    
                    // Update playlist to reflect the change
                    if (playlistItem.itemCount > 1 && playlistItem.currentIndex < playlistItem.itemCount - 1) {
                        playlistItem.next()
                    }
                    
                    resetPreloadState()
                    trackInfoUpdateTimer.start()
                    
                } else {
                    // Let MediaHandler handle playlist advancement via trackFinished signal
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("DualAudioManager: Signaling track finished for MediaHandler to handle")
                    trackFinishedSignaled = true
                    trackFinished()
                }
            }

            if (!isActive && status === Audio.Loaded && source.toString() === nextTrackUrl.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 preload ready")
                preloadReady()
            }

            // Handle crossfade when inactive player is ready
            if (!isActive && crossfadeInProgress && (status === Audio.Loaded || status === Audio.Buffered)) {
                handleCrossfadeStep()
            }

            if (isActive && !crossfadeInProgress && pendingImmediateSwitch && source.toString() === pendingSwitchUrl.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 ready for immediate switch (no crossfade)")
                startPlayback()
                pendingImmediateSwitch = false
                pendingSwitchUrl = ""
                pendingSwitchTrackId = ""
                trackInfoUpdateTimer.start()
            }

            if (isActive && status === Audio.Loaded && !crossfadeInProgress && source.toString() === currentTrackUrl.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player1 loaded and ready to start")
                startPlayback()
            }
        }
    }

    // Audio Player 2 (No Playlist)
    AudioPlayerComponent {
        id: audioPlayer2
        playerId: "Player2"
        isActive: !player1Active
        hasPlaylist: false
        parentManager: dualManager

        onPlayerPlaying: {
            if (isActive) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 started playing")
                trackFinishedSignaled = false  // Reset flag when new track starts
                dualManager.playbackStateChanged(Audio.PlayingState)
            }
        }

        onPlayerPaused: {
            if (isActive) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 paused")
                dualManager.playbackStateChanged(Audio.PausedState)
            }
        }

        onPlayerStopped: {
            if (isActive) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 stopped")
                // A stop is not the end of a track: user stop, MPRIS stop,
                // logout, a source change and player errors all end up here.
                // trackFinished comes from EndOfMedia only (onPlayerStatusChanged).
                dualManager.playbackStateChanged(Audio.StoppedState)
            }
        }

        onPlayerError: {
            if (isActive) {
                dualManager.playerError(error)
            }
        }

        onPlayerPositionChanged: {
            if (isActive) {
                dualManager.positionChanged(position, duration)

                if (preloadingEnabled && !preloadInProgress && duration > 0) {
                    var timeLeft = (duration - position) / 1000
                    if (timeLeft <= 10 && timeLeft > 0) {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("DualAudioManager: Player2 - triggering preload")
                        triggerPreload()
                    }
                }
            }
        }

        onPlayerDurationChanged: {
            if (isActive) {
                dualManager.durationChanged(duration)
            }
        }

        onPlayerPlaybackStateChanged: {
            if (isActive) {
                dualManager.playbackStateChanged(state)
            }
        }

        onPlayerStatusChanged: {
            // Player2 hat keine Playlist, also direkt trackFinished bei EndOfMedia
            if (isActive && status === Audio.EndOfMedia) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 reached end of media - track finished")
                
                // Only block trackFinished if there's an ongoing crossfade
                if (!crossfadeInProgress) {
                    trackFinishedSignaled = true
                    trackFinished()
                } else {
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("DualAudioManager: TrackFinished blocked - crossfade in progress")
                }
            }

            if (!isActive && status === Audio.Loaded && source.toString() === nextTrackUrl.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 preload ready")
                preloadReady()
            }

            // Handle crossfade when inactive player is ready
            if (!isActive && crossfadeInProgress && (status === Audio.Loaded || status === Audio.Buffered)) {
                handleCrossfadeStep()
            }

            if (isActive && !crossfadeInProgress && pendingImmediateSwitch && source.toString() === pendingSwitchUrl.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 ready for immediate switch (no crossfade)")
                startPlayback()
                pendingImmediateSwitch = false
                pendingSwitchUrl = ""
                pendingSwitchTrackId = ""
                trackInfoUpdateTimer.start()
            }

            if (isActive && status === Audio.Loaded && !crossfadeInProgress && source.toString() === currentTrackUrl.toString()) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Player2 loaded and ready to start")
                startPlayback()
            }
        }
    }

    // Timer für kontinuierliche Crossfade-Updates
    Timer {
        id: crossfadeUpdateTimer
        interval: 50  // 50ms für smooth crossfade
        repeat: true
        running: crossfadeInProgress
        onTriggered: handleCrossfadeStep()
    }

    // Public API
    function play() {
        activePlayer.startPlayback()
    }

    function pause() {
        activePlayer.pausePlayback()
    }

    function stop() {
        activePlayer.stopPlayback()
    }

    function seek(position) {
        activePlayer.seekTo(position)
    }

    function setSource(url) {
        // The playlist belongs to player 1: a plain source change has to play
        // there. After a crossfade/preload switch player 2 may be the active
        // one and would otherwise keep (and restart) its old track.
        if (crossfadeInProgress)
            completeCrossfade()
        if (!player1Active) {
            audioPlayer2.stopPlayback()
            player1Active = true
        }
        pendingImmediateSwitch = false
        pendingSwitchUrl = ""
        pendingSwitchTrackId = ""

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1) {
            if (url) {
                console.log("DualAudioManager: Setting source:", mediaController.maskUrl(url))
            } else {
                console.log("DualAudioManager: Setting source: NULL")
            }
        }
        currentTrackUrl = url

        playlistItem.clear()
        if (url) {
            playlistItem.addItem(url)
        }
    }

    // Crossfade version: Load in inactive player without stopping current
    function crossfadeToTrack(url, trackId) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Starting crossfade to:", trackId, "mode:", crossfadeMode)

        // Prevent concurrent switches during crossfade or playlist operations
        if (playerSwitchLocked) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Player switch locked, ignoring crossfade request for", trackId)
            return false
        }

        if (crossfadeInProgress && currentTrackId === trackId) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Crossfade already in progress for same track, ignoring")
            return false
        }

        if (crossfadeInProgress) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Resetting previous crossfade for new track")
            completeCrossfade()
        }

        // Lock player switches during crossfade
        playerSwitchLocked = true

        var hasActiveTrack = activePlayer.playbackState === Audio.PlayingState || activePlayer.playbackState === Audio.PausedState
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Has active track playing:", hasActiveTrack)

        currentTrackUrl = url
        currentTrackId = trackId

        // Mode 0: Sofortiger Wechsel ohne Crossfade
        if (crossfadeMode === 0) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Mode 0 - immediate switch")
            // Player 1 stoppt, Player 2 bekommt URL und startet
            activePlayer.stopPlayback()
            player1Active = !player1Active
            activePlayer.loadTrack(url)
            // Player startet automatisch wenn ready (über onPlayerStatusChanged)
            trackInfoUpdateTimer.start()
            
            // Unlock immediately for mode 0
            unlockTimer.start()
            
            return true
        }

        // Für Modi 1-3: Crossfade starten
        if (!hasActiveTrack) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: No active track - loading and playing immediately")
            inactivePlayer.loadTrack(url)
            player1Active = !player1Active
            pendingSwitchUrl = url
            pendingSwitchTrackId = trackId
            pendingImmediateSwitch = true
            trackInfoUpdateTimer.start()
            
            // Unlock after brief delay since no crossfade is needed
            unlockTimer.start()
            
            return true
        }

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Starting crossfade mode", crossfadeMode)

        // Crossfade initialisieren
        crossfadeInProgress = true
        fadeStartTime = Date.now()
        // The outgoing player keeps its volume until the fade steps take over
        // (it used to drop to 0 the moment the players were swapped), the
        // incoming one starts silent.
        setCrossfadeVolume(activePlayer, normalVolume)
        setCrossfadeVolume(inactivePlayer, 0.0)

        // Zweiten Player laden
        inactivePlayer.loadTrack(url)

        // Player wechseln (neuer wird aktiv)
        player1Active = !player1Active

        trackInfoUpdateTimer.start()
        return true
    }

    // KORRIGIERTE Crossfade-Implementierung mit richtiger Player-Zuordnung
    function handleCrossfadeStep() {
        if (!crossfadeInProgress) return

        // KORRIGIERT: Player-Zuordnung
        var oldPlayer = inactivePlayer  // Der gerade ausfadende Player (war aktiv, ist jetzt inaktiv)
        var newPlayer = activePlayer    // Der neue Player (ist jetzt aktiv)

        var newPlayerBuffer = newPlayer.getBufferProgress()
        var newPlayerReady = newPlayer.isReady()
        var elapsed = Date.now() - fadeStartTime
        var timeProgress = Math.min(elapsed / crossfadeTimeMs, 1.0)

        // Reduce log spam - only log every 500ms or important events
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 3 && elapsed % 500 < 50) {
            console.log("DualAudioManager: Crossfade step - mode:", crossfadeMode,
                       "buffer:", newPlayerBuffer.toFixed(2), "ready:", newPlayerReady,
                       "time:", timeProgress.toFixed(2), "oldPlayer:", oldPlayer.playerId, "newPlayer:", newPlayer.playerId)
        }

        if (crossfadeMode === 1) {
            // Mode 1: Zeitbasiertes Fading während der neue lädt
            var oldVolume = normalVolume * (1.0 - timeProgress)
            setCrossfadeVolume(oldPlayer, oldVolume)

            // Neuer Player startet wenn ready
            if (newPlayerReady && newPlayer.playbackState !== Audio.PlayingState) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Starting new player")
                newPlayer.startPlayback()
                setCrossfadeVolume(newPlayer, normalVolume)
            }

            // Crossfade komplett wenn Zeit abgelaufen und neuer Player läuft
            if (timeProgress >= 1.0 && newPlayer.playbackState === Audio.PlayingState) {
                completeCrossfade()
            }
        }
        else if (crossfadeMode === 2) {
            // Mode 2: Buffer-abhängiger Crossfade (beide Player gleichzeitig)
            var fadeProgress = newPlayerBuffer * 0.5  // Halb so schnell wie Buffer
            var oldVolume = normalVolume * (1.0 - fadeProgress)
            var newVolume = normalVolume * fadeProgress

            setCrossfadeVolume(oldPlayer, oldVolume)

            // Neuer Player startet wenn ready
            if (newPlayerReady && newPlayer.playbackState !== Audio.PlayingState) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Starting new player")
                newPlayer.startPlayback()
            }

            if (newPlayer.playbackState === Audio.PlayingState) {
                setCrossfadeVolume(newPlayer, newVolume)
            }

            // Crossfade komplett wenn Buffer voll
            if (newPlayerBuffer >= 1.0) {
                completeCrossfade()
            }
        }
        else if (crossfadeMode === 3) {
            // Mode 3: Buffer-abhängiger Fade-out (nur alter Player)
            var oldVolume = normalVolume * (1.0 - newPlayerBuffer*0.75)
            setCrossfadeVolume(oldPlayer, oldVolume)

            // Neuer Player startet wenn ready (volle Lautstärke)
            if (newPlayerReady && newPlayer.playbackState !== Audio.PlayingState) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("DualAudioManager: Starting new player")
                newPlayer.startPlayback()
                setCrossfadeVolume(newPlayer, normalVolume)
            }

            // Crossfade komplett wenn Buffer voll
            if (newPlayerBuffer >= 1.0) {
                completeCrossfade()
            }
        }
    }

    function completeCrossfade() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Crossfade complete - restoring volumes")

        crossfadeInProgress = false
        crossfadeUpdateTimer.stop()

        // Volumes wiederherstellen
        clearCrossfadeVolumes()

        // Inaktiven Player stoppen
        inactivePlayer.stopPlayback()

        // Unlock player switches
        playerSwitchLocked = false

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Crossfade finished - ready for next")
    }

    function clearPlaylist() {
        playlistItem.clear()
    }

    function startPreload(trackId, url) {
        if (!preloadingEnabled || preloadInProgress) {
            return false
        }

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Starting preload for track", trackId)
        nextTrackId = trackId
        nextTrackUrl = url
        preloadInProgress = true

        inactivePlayer.loadTrack(url)
        return true
    }

    function switchToTrackImmediately(url, trackId) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Immediate switch to track", trackId)

        // Check if player switching is locked
        if (playerSwitchLocked) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Cannot switch - player switching locked")
            return false
        }

        if (inactivePlayer.source.toString() === url.toString() && inactivePlayer.isReady()) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Track already preloaded - seamless switch!")

            // Lock during switch
            playerSwitchLocked = true
            
            player1Active = !player1Active
            currentTrackUrl = url
            currentTrackId = trackId

            activePlayer.startPlayback()
            resetPreloadState()
            
            // Unlock after brief delay to ensure switch completes
            unlockTimer.start()
            
            return true
        }

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Starting crossfade load")
        inactivePlayer.loadTrack(url)

        return waitForLoadAndSwitch(url, trackId)
    }

    function waitForLoadAndSwitch(url, trackId) {
        pendingSwitchUrl = url
        pendingSwitchTrackId = trackId
        pendingImmediateSwitch = true
        return true
    }

    property string pendingSwitchUrl: ""
    property string pendingSwitchTrackId: ""
    property bool pendingImmediateSwitch: false

    function getInactivePlayerBufferProgress() {
        return inactivePlayer.getBufferProgress()
    }

    function switchToPreloadedTrack() {
        if (!preloadingEnabled || !nextTrackUrl) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: No preloaded track available")
            return false
        }

        if (!inactivePlayer.isReady() || inactivePlayer.source.toString() !== nextTrackUrl.toString()) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("DualAudioManager: Preload not ready")
            return false
        }

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Switching to preloaded track")

        player1Active = !player1Active
        activePlayer.startPlayback()

        currentTrackUrl = nextTrackUrl
        currentTrackId = nextTrackId

        resetPreloadState()
        return true
    }

    function resetPreloadState() {
        preloadInProgress = false
        nextTrackUrl = ""
        nextTrackId = ""
    }

    function triggerPreload() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Preload trigger (handled by MediaHandler)")
    }

    property alias playlist: playlistItem

    function resetPlayers() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Resetting audio players")

        audioPlayer1.stop()
        audioPlayer2.stop()

        crossfadeInProgress = false
        preloadInProgress = false
        pendingImmediateSwitch = false

        currentTrackId = ""
        currentTrackUrl = ""
        nextTrackId = ""
        nextTrackUrl = ""
        pendingSwitchUrl = ""
        pendingSwitchTrackId = ""

        clearCrossfadeVolumes()
        player1Active = true
        playlistItem.clear()

        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("DualAudioManager: Players reset complete")
    }

    function setCrossfadeVolume(player, volume) {
        // Only log volume changes at debug level 3 to reduce spam
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 3) {
            console.log("DualAudioManager: Setting volume", volume.toFixed(2), "for", player.playerId)
        }
        if (player === audioPlayer1)
            player1CrossfadeVolume = volume
        else if (player === audioPlayer2)
            player2CrossfadeVolume = volume
        applyVolumes()
    }

    function clearCrossfadeVolumes() {
        player1CrossfadeVolume = -1
        player2CrossfadeVolume = -1
        applyVolumes()
    }
}
