import QtQuick 2.0
import Sailfish.Silica 1.0
import QtMultimedia 5.6
import Amber.Mpris 1.0
import Nemo.Configuration 1.0
import Nemo.Notifications 1.0

import "components"
import "cover"
import "pages"
import "pages/widgets"


ApplicationWindow
{
    id: applicationWindow
    
    property var mainPage
    property var personalPage
    property alias mediaController: mediaController

    property bool loginTrue : false
    property var locale: Qt.locale()
    property date currentDate: new Date()
    property MiniPlayer minPlayerPanel : miniPlayerPanel
    property QueueOverlay queueOverlay : queueOverlayPanel
    property QtObject settings : QtObject
    {
        property string token_type : ""
        property string access_token : ""
        property string refresh_token : ""
        property int expiry_time : -1
        property string mail: ""
        property string audio_quality : ""
        property bool resume_playback : false
        property string last_track_url: ""
        property string last_track_id: ""
        property real last_track_position: 0.0
        property bool hide_player: false
        property bool auto_load_playlist: true
        property bool stay_logged_in: false
        property string defaultPlayAction: "replace"
        // When a track is appended/queued while nothing is playing, should
        // playback start automatically on the first appended item?
        // Default off: "Add to Playlist" is a pure queueing action.
        property bool autoPlayOnAppendWhenIdle: false
        property var homescreenSectionOrder: ["recent", "foryou", "topartist", "topalbum",
                                              "toptrack", "personalPlaylist", "dailyMixes",
                                              "radioMixes", "favArtists"]

        property bool recentList: true
        property bool yourList: true //shows currently popular playlists
        property bool topartistList: true // your favourite artists
        property bool topalbumsList: true // your favourite albums
        property bool toptrackList: true  // your favourite tracks
        property bool personalPlaylistList: true
        property bool dailyMixesList: true // custom mixes
        property bool radioMixesList: true // personal radio stations
        property bool topArtistsList: true // your top artists (most played)
        property bool enableTrackPreloading: false // dual audio player for seamless transitions
        property int crossfadeMode: 1 // crossfade mode: 0=No Fade, 1=Timer, 2=Buffer Crossfade, 3=Buffer Fade-Out
        property int crossfadeTimeMs: 1000 // crossfade time in milliseconds
        property int debugLevel: 0 // debug logging level: 0=None, 1=Normal, 2=Informative, 3=Verbose/Spawn

        // Appearance - artwork treatment ported from the desktop player
        property bool artworkEffects: true   // rounded corners, shadows, reflections
        property bool blurBackdrops: true    // blurred artwork behind headers/player
        property bool homeCoverFlow: false   // homescreen shelves as a cover flow

        // Keep playing after the last track (opt-in)
        property bool autoContinue: false
        // shares of the sources in percent, "radio:50,similar:50" (see continueweights.js)
        property string autoContinueWeights: "radio:50,similar:50"
        property bool autoContinueShuffle: true
        property var emailHistory: [] // List of previously used email addresses
        
        // Email history management functions
        function addEmailToHistory(email) {
            if (!email || email === "") return
            
            var history = emailHistory.slice() // Copy array
            var index = history.indexOf(email)
            
            if (index !== -1) {
                // Move existing email to front
                history.splice(index, 1)
            }
            
            // Add to front
            history.unshift(email)
            
            // Keep only last 5 emails
            if (history.length > 5) {
                history = history.slice(0, 5)
            }
            
            emailHistory = history
            
            if (debugLevel >= 2) {
                console.log("EMAIL: Added to history:", email, "Total entries:", history.length)
            }
        }
        
        function getEmailHistory() {
            return emailHistory || []
        }
        
        function removeEmailFromHistory(email) {
            if (!email || email === "") return false
            
            var history = emailHistory.slice() // Copy array
            var index = history.indexOf(email)
            
            if (index !== -1) {
                history.splice(index, 1)
                emailHistory = history
                
                if (debugLevel >= 2) {
                    console.log("EMAIL: Removed from history:", email, "Remaining entries:", history.length)
                }
                return true
            }
            
            if (debugLevel >= 2) {
                console.log("EMAIL: Email not found in history:", email)
            }
            return false
        }
        
        function clearEmailHistory() {
            var oldLength = (emailHistory || []).length
            emailHistory = []
            
            if (debugLevel >= 1) {
                console.log("EMAIL: Cleared history (" + oldLength + " entries removed)")
            }
        }
        
        // Quick resume functions
        function saveCurrentState() {
            if (mediaController && mediaController.track_id && mediaController.source) {
                // only the track and the position: a stream URL is signed, expires within hours and
                // would put a token into dconf (see commit 8dc5269); resume asks Tidal for a fresh one
                last_track_id = mediaController.track_id
                last_track_position = mediaController.position
                
                // Save to persistent storage
                lastTrackId.value = last_track_id
                lastTrackPosition.value = last_track_position
                
                if (settings.debugLevel >= 2) {
                    console.log("RESUME: Saved state - track:", last_track_id, "position:", (last_track_position/1000).toFixed(1) + "s")
                }
            }
        }
        
        function restoreCurrentState() {
            // Check if we have valid authentication before trying to resume
            if (!access_token || !refresh_token || 
                access_token === "" || refresh_token === "") {
                if (settings.debugLevel >= 1) {
                    console.log("RESUME: No valid tokens - skipping resume playback")
                }
                return
            }
            
            if (resume_playback && lastTrackId.value) {
                if (settings.debugLevel >= 1) {
                    console.log("RESUME: Restoring track:", lastTrackId.value, "position:", (lastTrackPosition.value/1000).toFixed(1) + "s")
                }
            } else {
                if (settings.debugLevel >= 1) {
                    console.log("RESUME: Resume disabled or no saved state available")
                }
                return
            }
            
            // Set track info immediately for UI. Pure cache/DB lookup only:
            // cacheManager.getTrackInfo would fall back to a synchronous
            // Python call and block the UI thread. - Claude Generated
            var trackInfo = cacheManager.getTrack(lastTrackId.value)
            if (trackInfo) {
                if (settings.debugLevel >= 1) {
                    console.log("RESUME: Track info found in cache:", trackInfo.title, "by", trackInfo.artist)
                }
                mediaController.track_id = lastTrackId.value
                mediaController.track_name = trackInfo.title || ""
                mediaController.album_name = trackInfo.album || ""
                mediaController.artist_name = trackInfo.artist || ""
                mediaController.artwork_url = trackInfo.image || ""
                mediaController.track_duration = trackInfo.duration || 0
                
                // Trigger UI updates by emitting currentTrackChanged signal
                var trackData = {
                    trackid: lastTrackId.value,
                    track_num: 1,
                    title: trackInfo.title || "",
                    artist: trackInfo.artist || "",
                    album: trackInfo.album || "",
                    image: trackInfo.image || "",
                    duration: trackInfo.duration || 0
                }
                mediaController.currentTrackChanged(trackData)
                
                // Also emit for Cover page compatibility
                if (tidalApi) {
                    tidalApi.currentPlayback(trackData)
                }
            } else {
                if (settings.debugLevel >= 1) {
                    console.log("RESUME: No track info found in cache for track ID:", lastTrackId.value)
                    console.log("RESUME: Will fetch track info from API...")
                }
                // Fallback: Request track info asynchronously from API
                // (tidalApi.getTrack existed nowhere - this was a TypeError)
                mediaController.track_id = lastTrackId.value
                tidalApi.requestTrackInfo(lastTrackId.value, function(track) {
                    if (!track)
                        return
                    mediaController.track_name = track.title || ""
                    mediaController.album_name = track.album || ""
                    mediaController.artist_name = track.artist || ""
                    mediaController.artwork_url = track.image || ""
                    mediaController.track_duration = track.duration || 0
                    mediaController.currentTrackChanged(track)
                    tidalApi.currentPlayback(track)
                })
            }
            
            // Ask Tidal for a fresh stream URL (a stored one has expired by now), start the track and
            // go to the saved position as soon as playback really runs.
            mediaController.dualAudioManager.currentTrackId = lastTrackId.value
            
            // CRITICAL: Restore playlist state after resume
            playlistSyncTimer.trackIdToSync = lastTrackId.value
            playlistSyncTimer.start()
            
            resumeSeekMs = lastTrackPosition.value      // kept: the saved position is overwritten while loading
            resumeSeekPending = resumeSeekMs > 1000
            resumeSeekTries = 0
            if (resumeSeekPending) resumeSeekTimer.start()
            tidalApi.playTrackId(lastTrackId.value)
        }
    }
    
    // Resume system timers
    Timer {
        id: autoSaveTimer
        // Save periodically as a safety net; pause/stop also persists state
        // immediately (see MediaHandler), so a longer interval cuts idle
        // CPU/flash wakeups without hurting resume accuracy. - Claude Generated
        interval: 30000  // Save every 30 seconds
        repeat: true
        running: mediaController && mediaController.isPlaying
        onTriggered: {
            applicationWindow.settings.saveCurrentState()
        }
    }
    
    // The seek of a resume waits for playback to start (the URL has to arrive first, and a Hi-Res
    // manifest takes its time); the timer only cancels the wish when that never happens.
    property bool resumeSeekPending: false
    property int resumeSeekMs: 0
    property int resumeSeekTries: 0
    // QtMultimedia reports "playing" at play(), long before the stream can seek: look until
    // the active player says it is seekable (and gives up after about 30 s).
    Timer {
        id: resumeSeekTimer
        interval: 300
        repeat: true
        onTriggered: {
            if (!resumeSeekPending || ++resumeSeekTries > 100) {
                resumeSeekPending = false
                stop()
                return
            }
            var player = mediaController.dualAudioManager ? mediaController.dualAudioManager.activePlayer : null
            if (!player || !mediaController.isPlaying || !player.seekable) return
            resumeSeekPending = false
            stop()
            if (settings.debugLevel >= 2)
                console.log("RESUME: Seeking to", (resumeSeekMs/1000).toFixed(1) + "s")
            mediaController.seek(resumeSeekMs)
        }
    }
    
    Timer {
        id: saveStateTimer
        interval: 2000
        onTriggered: applicationWindow.settings.saveCurrentState()
    }
    
    Timer {
        id: resumeRestoreTimer
        interval: 10  // Wait 3 seconds for everything to initialize
        onTriggered: {
            if (settings.debugLevel >= 1) {
                console.log("RESUME: Attempting to restore playback...")
            }
            applicationWindow.settings.restoreCurrentState()
        }
    }
    
    Timer {
        id: playlistSyncTimer
        interval: 1000  // Wait for track to start loading
        repeat: false
        property string trackIdToSync: ""
        onTriggered: {
            if (settings.debugLevel >= 1) {
                console.log("RESUME: Syncing playlist state with resumed track", trackIdToSync)
            }
            playlistManager.syncCurrentTrack(trackIdToSync)
        }
    }
    
    // Timer to check authentication and redirect to settings if needed
    Timer {
        id: authCheckTimer
        interval: 1000  // Wait 1 second for settings to load
        repeat: false
        property int restartCount: 0  // Track restart attempts
        onTriggered: {
            // Don't perform auth check if backend has critical errors
            if (tidalApi.criticalError) {
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("AUTH_CHECK: Skipping authentication check - critical backend error detected")
                }
                return
            }
            
            // If backend hasn't initialized yet, wait a bit longer (but not too long)
            if (!tidalApi.backendInitialized && !tidalApi.criticalError) {
                if (applicationWindow.settings.debugLevel >= 2) {
                    console.log("AUTH_CHECK: Backend still initializing, retrying in 1 second...")
                }
                // Restart timer with slightly longer delay, max 3 attempts
                if (authCheckTimer.restartCount < 2) {
                    authCheckTimer.restartCount++
                    authCheckTimer.interval = 1500  // 1.5 seconds
                    authCheckTimer.restart()
                    return
                } else {
                    // After 3 attempts, proceed anyway (backend might be slow but working)
                    if (applicationWindow.settings.debugLevel >= 1) {
                        console.log("AUTH_CHECK: Proceeding after max retries, backend status unknown")
                    }
                }
            }
            
            var hasValidAuth = applicationWindow.settings.access_token && 
                             applicationWindow.settings.refresh_token &&
                             applicationWindow.settings.access_token !== "" &&
                             applicationWindow.settings.refresh_token !== ""
            
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH_CHECK: Checking authentication - hasValidAuth:", hasValidAuth)
            }
            
            if (!hasValidAuth) {
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("AUTH_CHECK: No valid authentication - redirecting to settings")
                }
                showInfoNotification(qsTr("Welcome"), qsTr("Please log in to access Tidal music"))
                safeNavigateToSettings()
            } else {
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("AUTH_CHECK: User is authenticated - staying on main page")
                }
            }
        }
    }
    
    // Save state when track changes
    Connections {
        target: mediaController
        onCurrentTrackChanged: {
            if (trackInfo && trackInfo.trackid) {
                // Save with small delay to ensure track is properly loaded
                saveStateTimer.start()
            }
        }
    }

    // Configuration Storage
    ConfigurationValue {
        id: token_type
        key: "/token_type"
    }

    ConfigurationValue {
        id: access_token
        key: "/access_token"
        value: ""
    }

    ConfigurationValue {
        id: refresh_token
        key: "/refresh_token"
    }

    ConfigurationValue {
        id: expiry_time
        key: "/expiry_time"
    }

    ConfigurationValue {
        id: mail
        key: "/mail"
    }

    ConfigurationValue {
        id: audioQuality
        key: "/audioQuality"
        defaultValue: "HIGH"  // Standardwert
    }

    ConfigurationValue {
        id: resumePlayback
        key : "/resumePlayback"
        defaultValue: false
    }

    ConfigurationValue {
        id: hidePlayerOnFinished
        key : "/hidePlayerOnFinished"
        defaultValue: false
    }

    ConfigurationValue {
        id: autoLoadPlaylist
        key : "/autoLoadPlaylist"
        defaultValue: true
    }

    ConfigurationValue {
        id: stayLoggedInConfig
        key : "/stayLoggedIn"
        defaultValue: false
    }

    ConfigurationValue {
        id: homescreenSectionOrderConfig
        key : "/homescreenSectionOrder"
        defaultValue: "[\"recent\",\"foryou\",\"topartist\",\"topalbum\",\"toptrack\",\"personalPlaylist\",\"dailyMixes\",\"radioMixes\",\"favArtists\"]"
    }

    ConfigurationValue {
        id: defaultPlayAction
        key : "/defaultPlayAction"
        defaultValue: "replace"
    }

    ConfigurationValue {
        id: artworkEffectsConfig
        key : "/artworkEffects"
        defaultValue: true
    }

    ConfigurationValue {
        id: blurBackdropsConfig
        key : "/blurBackdrops"
        defaultValue: true
    }

    ConfigurationValue {
        id: homeCoverFlowConfig
        key : "/homeCoverFlow"
        defaultValue: false
    }

    ConfigurationValue {
        id: autoContinueConfig
        key : "/autoContinue"
        defaultValue: false
    }

    ConfigurationValue {
        id: autoContinueWeightsConfig
        key : "/autoContinueWeights"
        defaultValue: "radio:50,similar:50"
    }

    ConfigurationValue {
        id: autoContinueShuffleConfig
        key : "/autoContinueShuffle"
        defaultValue: true
    }

    ConfigurationValue {
        id: autoPlayOnAppendWhenIdleConfig
        key : "/autoPlayOnAppendWhenIdle"
        defaultValue: false
    }

    ConfigurationValue {
        id: recentListConfig
        key : "/recentList"
        defaultValue: true
    }

    ConfigurationValue {
        id: yourListConfig
        key : "/yourList"
        defaultValue: true
    }

    ConfigurationValue {
        id: topartistListConfig
        key : "/topartistList"
        defaultValue: true
    }

    ConfigurationValue {
        id: topalbumsListConfig
        key : "/topalbumsList"
        defaultValue: true
    }

    ConfigurationValue {
        id: toptrackListConfig
        key : "/toptrackList"
        defaultValue: true
    }

    ConfigurationValue {
        id: personalPlaylistListConfig
        key : "/personalPlaylistList"
        defaultValue: true
    }

    ConfigurationValue {
        id: dailyMixesListConfig
        key : "/dailyMixesList"
        defaultValue: true
    }
    
    ConfigurationValue {
        id: radioMixesListConfig
        key : "/radioMixesList"
        defaultValue: true
    }
    
    ConfigurationValue {
        id: lastTrackUrl
        key: "/lastTrackUrl"
        defaultValue: ""
    }
    
    ConfigurationValue {
        id: lastTrackId
        key: "/lastTrackId"
        defaultValue: ""
    }
    
    ConfigurationValue {
        id: lastTrackPosition
        key: "/lastTrackPosition"
        defaultValue: true
    }
    
    ConfigurationValue {
        id: topArtistsListConfig
        key : "/topArtistsList"
        defaultValue: true
    }
    
    ConfigurationValue {
        id: enableTrackPreloadingConfig
        key : "/enableTrackPreloading"
        defaultValue: false
    }
    
    ConfigurationValue {
        id: crossfadeModeConfig
        key : "/crossfadeMode"
        defaultValue: 1  // Default: Timer Fade
    }
    
    ConfigurationValue {
        id: crossfadeTimeMsConfig
        key : "/crossfadeTimeMs"
        defaultValue: 1000  // Default: 1 second
    }
    
    ConfigurationValue {
        id: debugLevelConfig
        key : "/debugLevel"
        defaultValue: 0  // Default: No debug output
    }

    ConfigurationValue {
        id: emailHistoryConfig
        key : "/emailHistory"
        defaultValue: "[]"  // JSON array of email addresses
    }

    property int remainingMinutes: 0
    property int remainingSeconds: 0  // Total seconds for precise display
    property string timerAction: "fade"
    property double sleepEndsAt: 0    // epoch ms; the countdown follows the clock, not the ticks

    // What the sleep timer dialog starts with (the last choice). - Claude Generated
    ConfigurationValue {
        id: sleepMinutesConfig
        key: "/sleepTimerMinutes"
        defaultValue: 30
    }
    ConfigurationValue {
        id: sleepActionConfig
        key: "/sleepTimerAction"
        defaultValue: "fade"
    }
    property alias lastSleepMinutes: sleepMinutesConfig.value
    property alias lastSleepAction: sleepActionConfig.value

    function _updateSleepRemaining() {
        remainingSeconds = Math.max(0, Math.round((sleepEndsAt - Date.now()) / 1000))
        remainingMinutes = Math.ceil(remainingSeconds / 60)
    }

    property var sleepTimer: Timer {
        id: sleepTimer
        interval: 1000
        repeat: true
        onTriggered: {
            applicationWindow._updateSleepRemaining()
            if (remainingSeconds <= 0) {
                stop()
                remainingMinutes = 0
                remainingSeconds = 0
                executeTimerAction()
            }
        }
    }

    // Starts (or restarts) the timer.
    function startSleepTimer(minutes, action) {
        if (settings.debugLevel >= 1) {
            console.log("SLEEP: Starting sleep timer:", minutes, "minutes, action:", action || "fade")
        }
        if (minutes > 0) {
            _stopFade()
            timerAction = action || "fade"
            sleepEndsAt = Date.now() + minutes * 60000
            _updateSleepRemaining()
            sleepTimer.start()
            sleepMinutesConfig.value = minutes
            sleepActionConfig.value = timerAction
            showNotice(qsTr("Sleep timer"), qsTr("%1 in %2").arg(sleepActionText(timerAction)).arg(formatTimerDuration(minutes)))
        }
    }

    function sleepActionText(action) {
        switch (action) {
            case "stop": return qsTr("Stops playback")
            case "fade": return qsTr("Fades out and pauses")
            case "close": return qsTr("Closes the app")
            default: return qsTr("Pauses playback")
        }
    }

    // Adds time to a running timer.
    function extendSleepTimer(minutes) {
        if (!sleepTimer.running) return
        sleepEndsAt += minutes * 60000
        _updateSleepRemaining()
    }

    function _stopFade() {
        if (fadeOutTimer.running || fadeOutTimer.fadeSteps > 0) {
            fadeOutTimer.stop()
            if (fadeOutTimer.fadeSteps > 0) mediaController.setVolume(fadeOutTimer.originalVolume)
            fadeOutTimer.fadeSteps = 0
        }
    }

    // Cancels the timer, also a fade that has already begun.
    function cancelSleepTimer() {
        var wasActive = sleepTimer.running || fadeOutTimer.running
        sleepTimer.stop()
        _stopFade()
        remainingMinutes = 0
        remainingSeconds = 0
        if (wasActive) showNotice(qsTr("Sleep timer"), qsTr("Timer cancelled"))
    }

    // Execute the selected action when timer expires
    function executeTimerAction() {
        if (settings.debugLevel >= 1) {
            console.log("SLEEP: Executing timer action:", timerAction)
        }

        switch (timerAction) {
            case "stop":
                mediaController.stop()
                showNotice(qsTr("Sleep timer"), qsTr("Playback stopped"))
                break

            case "fade":
                // 10 seconds down, then pause; nothing to fade when it is not playing
                if (mediaController.isPlaying) fadeOutTimer.start()
                break

            case "close":
                Qt.quit()
                break

            case "pause":
            default:
                mediaController.pause()
                showNotice(qsTr("Sleep timer"), qsTr("Playback paused"))
                break
        }
    }

    // Fade out timer for smooth volume reduction
    Timer {
        id: fadeOutTimer
        interval: 200  // Update every 200ms
        repeat: true
        property real originalVolume: 1.0
        property int fadeSteps: 0
        property int maxFadeSteps: 50  // 10 seconds total (50 * 200ms)

        onTriggered: {
            if (!mediaController.isPlaying) {          // paused by hand meanwhile: leave it be
                applicationWindow._stopFade()
                return
            }
            if (fadeSteps === 0) {
                var v = mediaController.volume
                originalVolume = (v === undefined || v === null || isNaN(v)) ? 1.0 : v
            }

            fadeSteps++
            var newVolume = originalVolume * (1.0 - (fadeSteps / maxFadeSteps))

            if (newVolume <= 0.0 || fadeSteps >= maxFadeSteps) {
                mediaController.pause()
                mediaController.setVolume(originalVolume)  // Restore volume for next play
                fadeOutTimer.stop()
                fadeSteps = 0
                showNotice(qsTr("Sleep timer"), qsTr("Playback paused"))
            } else {
                mediaController.setVolume(newVolume)
            }
        }
    }

    // "30 min", "1 h 30 min"
    function formatTimerDuration(minutes) {
        var m = Math.round(minutes)
        if (m < 60) return qsTr("%1 min").arg(m)
        var h = Math.floor(m / 60), r = m % 60
        return r === 0 ? qsTr("%1 h").arg(h) : qsTr("%1 h %2 min").arg(h).arg(r)
    }

    // Show system message/notification
    function showSystemMessage(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("System message:", title, "-", message)
        // Create a simple notification banner
        var component = Qt.createComponent("components/NotificationBanner.qml")
        if (component.status === Component.Ready) {
            var banner = component.createObject(applicationWindow, {
                "title": title,
                "message": message
            })
            if (banner) {
                banner.show()
            }
        }
    }

    // Two levels of feedback. Routine status (logged in/out, welcome) is a
    // Notice: the short black bar at the bottom that disappears by itself and
    // leaves nothing behind. Errors and warnings stay a Notification: the
    // system banner at the top, also queued in the events view. - Claude Generated
    Notice {
        id: appNotice
        duration: Notice.Long
    }

    Notification {
        id: appNotification
        appName: "Tidal Player"
        appIcon: "/usr/share/icons/hicolor/86x86/apps/harbour-tidalplayer.png"
    }

    function publishNotification(category, title, message) {
        appNotification.close()
        appNotification.category = category
        appNotification.summary = title
        appNotification.body = message || ""
        appNotification.publish()
    }

    // The bar has room for one line: the message says more than the title.
    function showNotice(title, message) {
        appNotice.text = message || title
        appNotice.show()
    }

    // Creates a playlist where the user wants it: 0 this device, 1 Tidal, 2 both (synchronized).
    // `position` only matters for the device copy (the saved playing position).
    function createPlaylistFrom(name, location, trackIds, position) {
        if (location === 1) {
            playlistSync.createRemote(name, trackIds)
            return true
        }
        if (playlistStorage.getEntry(name)) {
            showInfoNotification(qsTr("Playlist"),
                qsTr("There is already a playlist called “%1” on this device").arg(name))
            return false
        }
        playlistStorage.savePlaylist(name, trackIds, position || 0)
        if (location === 2) playlistSync.upload(name, true)     // "synchronized" asked for: keep it in step
        return true
    }

    function syncSummaryText(name, s) {
        var skipped = s.skipped > 0 ? " · " + qsTr("%n track(s) are not available on Tidal", "", s.skipped) : ""
        if (s.kind === "upload")
            return qsTr("“%1” is now synchronized with Tidal").arg(name) + skipped
        if (s.kind === "create")
            return qsTr("“%1” is on Tidal now").arg(name) + skipped
        if (s.kind === "download")
            return s.linked ? qsTr("“%1” is now synchronized with this device").arg(s.localName)
                            : qsTr("Copied to this device as “%1”").arg(s.localName)
        if (s.already)
            return qsTr("“%1” is already in sync").arg(name)
        var parts = []
        if (s.pushedAdded > 0) parts.push(qsTr("%n added on Tidal", "", s.pushedAdded))
        if (s.pushedRemoved > 0) parts.push(qsTr("%n removed on Tidal", "", s.pushedRemoved))
        if (s.pulledAdded > 0) parts.push(qsTr("%n added on this device", "", s.pulledAdded))
        if (s.pulledRemoved > 0) parts.push(qsTr("%n removed on this device", "", s.pulledRemoved))
        if (parts.length === 0 && s.reordered)
            parts.push(qsTr("order updated"))
        return qsTr("“%1” synchronized").arg(name) + (parts.length ? ": " + parts.join(", ") : "") + skipped
    }

    Connections {
        target: playlistSync
        // automatic runs stay quiet when they work
        onFinished: if (!summary.auto || summary.skipped > 0) showInfoNotification(qsTr("Playlist"), syncSummaryText(name, summary))
        onFailed: if (important) showWarningNotification(qsTr("Playlist not synchronized"), qsTr("“%1”: %2").arg(name).arg(message))
        onConfirmRequested: {
            var parts = []
            if (removeOnDevice > 0) parts.push(qsTr("%n track(s) from this device", "", removeOnDevice))
            if (removeOnTidal > 0) parts.push(qsTr("%n track(s) from Tidal", "", removeOnTidal))
            var dlg = pageStack.push(Qt.resolvedUrl("dialogs/ConfirmationDialog.qml"), {
                title: qsTr("Synchronize “%1”").arg(name),
                message: qsTr("This removes %1.").arg(parts.join(qsTr(" and "))),
                acceptText: qsTr("Synchronize") })
            dlg.accepted.connect(function() { playlistSync.confirm(true) })
            dlg.rejected.connect(function() { playlistSync.confirm(false) })
        }
    }

    function showErrorNotification(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("ERROR:", title, "-", message)
        publishNotification("x-nemo.general.error", title, message)
    }

    function showWarningNotification(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("WARNING:", title, "-", message)
        publishNotification("x-nemo.general.warning", title, message)
    }

    function showSuccessNotification(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("SUCCESS:", title, "-", message)
        showNotice(title, message)
    }

    function showInfoNotification(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("INFO:", title, "-", message)
        showNotice(title, message)
    }

    // Persistent critical error dialog - Claude Generated
    function showCriticalErrorDialog(title, message) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("CRITICAL DIALOG:", title, "-", message)
        
        if (criticalErrorDialog) {
            criticalErrorDialog.destroy()
        }
        
        // Create inline dialog component
        var dialogComponent = Qt.createQmlObject('
            import QtQuick 2.0
            import Sailfish.Silica 1.0
            
            Dialog {
                id: errorDialog
                property string errorTitle: ""
                property string errorMessage: ""
                
                canAccept: false
                allowedOrientations: Orientation.All
                
                Column {
                    anchors.centerIn: parent
                    width: parent.width - Theme.paddingLarge * 2
                    spacing: Theme.paddingLarge
                    
                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: "image://theme/icon-l-attention"
                        color: Theme.errorColor
                    }
                    
                    Label {
                        width: parent.width
                        text: errorDialog.errorTitle
                        font.pixelSize: Theme.fontSizeLarge
                        font.bold: true
                        color: Theme.errorColor
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }
                    
                    Label {
                        width: parent.width
                        text: errorDialog.errorMessage
                        font.pixelSize: Theme.fontSizeMedium
                        color: Theme.primaryColor
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                    }
                    
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.paddingMedium
                        
                        /*Button {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("Download Fix")
                            onClicked: {
                                Qt.openUrlExternally("https://sailfish.openrepos.net/lpr/personal/main/p/python3-typing_extensions-3.10.0.2-0.noarch.rpm")
                            }
                        }*/
                        
                        Button {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("Close App")
                            preferredWidth: Theme.buttonWidthMedium
                            icon.source: "image://theme/icon-m-dismiss"
                            icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                            onClicked: {
                                Qt.quit()
                            }
                        }
                    }
                }
            }
        ', applicationWindow, "criticalErrorDialog")
        
        if (dialogComponent) {
            dialogComponent.errorTitle = title
            dialogComponent.errorMessage = message
            criticalErrorDialog = dialogComponent
            pageStack.push(dialogComponent)
        } else {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("ERROR: Could not create inline dialog")
            // Fallback to very long notification
            notificationRemorse.execute(title + "\n" + message, function() {}, 30000)
        }
    }
    
    property var criticalErrorDialog: null

    // Safe navigation function - blocks Settings navigation during critical errors
    function safeNavigateToSettings() {
        if (tidalApi.criticalError) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("NAVIGATION: Settings navigation blocked due to critical backend error")
            }
            return false
        }
        
        pageStack.push(Qt.resolvedUrl("pages/Settings.qml"))
        return true
    }

    // Monitor critical errors and prevent further navigation
    Connections {
        target: tidalApi
        onCriticalErrorChanged: {
            if (tidalApi.criticalError) {
                // Stop any running timers that might navigate away
                authCheckTimer.stop()
                
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("CRITICAL: Backend error detected, stopping navigation timers")
                }
            }
        }
    }

    // Switch to main page after successful login
    function switchToMainPage() {
        if (settings.debugLevel >= 1) {
            console.log("AUTH: Switching to main page after successful login, current depth:", pageStack.depth)
        }
        
        // Use timer to delay navigation slightly to ensure login process is complete
        switchTimer.start()
    }
    
    Timer {
        id: switchTimer
        interval: 500  // Wait 500ms for login to settle
        repeat: false
        onTriggered: {
            if (settings.debugLevel >= 1) {
                console.log("AUTH: Executing delayed switch to main page, pageStack depth:", pageStack.depth)
            }
            
            // Navigate back to first page
            if (pageStack.depth > 1) {
                pageStack.pop(pageStack.find(function(page) {
                    return page === applicationWindow.mainPage
                }))
            }
        }
    }



    TidalApi {
        id: tidalApi
        // its twice defined here in this file, the second time in connections
        /*onLoginFailed: {
            authManager.clearTokens()
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Login failed")
            pageStack.push(Qt.resolvedUrl("pages/Settings.qml"))
        }*/
    }


    PlaylistManager {
        id: playlistManager
        onCurrentTrackChanged: {
            if (track) {
                if (settings.debugLevel >= 2) {
                    console.log("PLAYLIST: Track changed to", track, "- preloading enabled:", mediaController.preloadingEnabled)
                }
                
                // Enhanced: Use crossfade system if preloading enabled
                if (mediaController.preloadingEnabled) {
                    // Always request fresh URL with token via crossfade system
                    if (applicationWindow.settings.debugLevel >= 1) {
                        console.log("PlaylistManager: Requesting fresh URL via crossfade system for track", track)
                    }
                    mediaController.requestTrackForCrossfade(track)
                } else {
                    // Preloading disabled, use normal API
                    tidalApi.playTrackId(track)
                }
            }
        }

    }

    FavoritesManager {
        id: favManager
    }

    TidalCache
    {
        id: cacheManager
    }

    // Keeps playlists on the device and on Tidal in step - Claude Generated
    PlaylistSync {
        id: playlistSync
    }

    PlaylistStorage {
        id: playlistStorage

        //property string currentPlaylistName: ""

        onPlaylistLoaded: {
            // Wenn eine Playlist geladen wird
            playlistTitle = name;
            // one step: appending track by track was quadratic and, without a login, produced
            // one "Login Required" notification per track and an empty queue
            playlistManager.loadTrackIdsReplacing(trackIds, position);
        }
    }


    MediaHandler
    {
        id: mediaController  // Keep same ID for compatibility
    }

    AdvancedPlayManager {
        id: advancedPlayManager
    }

    // MPRIS Player is now handled in MediaHandler

    initialPage: Component {
        FirstPage {
            id: firstpage
            Component.onCompleted: {
                // Store reference to the page
                applicationWindow.mainPage = this
                
                // Check if authentication is needed and redirect to settings
                authCheckTimer.restartCount = 0  // Reset restart counter
                authCheckTimer.start()
            }
        }
    }
    cover: CoverPage {
        application: applicationWindow
    }
    // Landscape/tablet mode: the pages all declare Orientation.All, so the
    // window must not narrow that down to the device default. - Claude Generated
    allowedOrientations: Orientation.All


    // The player has to survive page changes, so it lives here rather than in
    // a page - but only a Page rotates itself in Silica. Everything above it
    // (content, pageStack) keeps the screen's physical, unrotated geometry, so
    // a panel parented there stays put while the UI turns: in landscape it
    // ended up as a band across the side, covering the page.
    //
    // This layer does what Silica's own _rotatingItem does, but as a child of
    // `content` - which is the ApplicationWindow's default parent and comes
    // after the page stack, so the player still draws on top of the pages.
    // Inside it, "bottom" and "right" mean what the user sees. - Claude Generated
    Item {
        id: playerLayer
        z: 10

        readonly property int uiOrientation: pageStack && pageStack.currentPage
                                             ? pageStack.currentPage.orientation
                                             : Orientation.Portrait
        readonly property bool vertical: uiOrientation !== Orientation.Landscape
                                         && uiOrientation !== Orientation.LandscapeInverted

        anchors.centerIn: parent
        width: vertical ? parent.width : parent.height
        height: vertical ? parent.height : parent.width

        rotation: uiOrientation === Orientation.Landscape
                  ? 90
                  : uiOrientation === Orientation.PortraitInverted
                    ? 180
                    : uiOrientation === Orientation.LandscapeInverted
                      ? 270
                      : 0

        // No animation on the rotation: the page runs its own orientation
        // transition, and a fade that gets interrupted here would leave the
        // player invisible. It snaps, and that is the safe failure mode.
        // - Claude Generated

        // The queue layer sits above the page stack but below the player, so
        // the player's own space stays free and it keeps drawing on top.
        // - Claude Generated
        QueueOverlay {
            id: queueOverlayPanel
        }

        MiniPlayer {
            id: miniPlayerPanel
        }

        // The swipe that unfolds the player, shown after the start page's own hints.
        AppHint {
            key: "/hints/player_swipe"
            direction: TouchInteraction.Up
            text: qsTr("Swipe the player up to unfold it and see the queue")
            trigger: tidalApi.loginTrue && playlistManager.size > 0 && !miniPlayerPanel.landscape
                     && miniPlayerPanel.playerState > 0 && pageStack.depth === 1
                     && applicationWindow.mainPage && applicationWindow.mainPage.hintsDone
            gesture.startY: playerLayer.height - miniPlayerPanel.height / 2
        }
    }

    // Interaction hints (AppHint.qml): Settings -> "Show hints again" resets them.
    // - Claude Generated
    property int hintsResetCounter: 0
    readonly property var hintKeys: ["/hints/home_pull", "/hints/home_swipe", "/hints/queue_hold",
                                     "/hints/player_swipe", "/hints/playlists_pull"]
    function resetHints() {
        for (var i = 0; i < hintKeys.length; ++i) {
            var o = Qt.createQmlObject('import Nemo.Configuration 1.0; ConfigurationValue { key: "'
                                       + hintKeys[i] + '"; defaultValue: 0 }', applicationWindow, "hintReset")
            o.value = 0
            o.destroy()
        }
        hintsResetCounter++
    }



    AuthManager {
            id: authManager
        }



    BusyIndicator {
        size: BusyIndicatorSize.Large
        anchors.centerIn: parent
        running: tidalApi.loading
    }

    Connections {
        target: tidalApi
        // (TidalApi's own onOAuthSuccess already stores the tokens; doing it here too stored them twice)
        onOAuthRefresh: {
            // AuthManager.refreshTokens is now called directly from TidalApi.qml handler
            if (settings.debugLevel >= 3) {
                console.log("AUTH: OAuth refresh signal received:", token)
            } else if (settings.debugLevel >= 1) {
                console.log("AUTH: OAuth refresh signal received (length:", token.length, "chars)")
            }
        }
        onLoginSuccess: {
            // Load deferred settings immediately after successful login
            settings.recentList = recentListConfig.value
            settings.yourList = yourListConfig.value
            settings.topartistList = topartistListConfig.value
            settings.topalbumsList = topalbumsListConfig.value
            settings.toptrackList = toptrackListConfig.value
            settings.personalPlaylistList = personalPlaylistListConfig.value
            settings.dailyMixesList = dailyMixesListConfig.value
            settings.radioMixesList = radioMixesListConfig.value
            settings.topArtistsList = topArtistsListConfig.value
            
            if (settings.debugLevel >= 1) {
                console.log("LOGIN: Deferred settings loaded immediately after login")
            }
            
            // Try to restore playback immediately after login and settings load
            if (settings.resume_playback) {
                if (settings.debugLevel >= 1) {
                    console.log("RESUME: Starting resume timer after login - authenticated and ready")
                }
                resumeRestoreTimer.start()
            }
        }
        
        // The tokens are cleared and the user told by TidalApi's own onLoginFailed; doing it here
        // too cleared twice and showed two notifications with different texts.
        onLoginFailed: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Login failed")
            
            // Don't navigate if the backend has critical errors
            if (!tidalApi.criticalError) {
                safeNavigateToSettings()
            } else {
                // Backend is broken, don't push settings page
                if (settings.debugLevel >= 1) {
                    console.log("LOGIN: Skipping login failure handling - critical backend error detected")
                }
            }
        }
    }


    Connections
    {
    target: authManager
        onUpdateSettings:
        {
            token_type.value = applicationWindow.settings.token_type
            access_token.value = applicationWindow.settings.access_token
            refresh_token.value = applicationWindow.settings.refresh_token
            expiry_time.value = applicationWindow.settings.expiry_time
            mail.value = applicationWindow.settings.mail
            audioQuality.value = applicationWindow.settings.audio_quality
            resumePlayback.value = applicationWindow.settings.resume_playback
            hidePlayerOnFinished.value = applicationWindow.settings.hide_player
            autoLoadPlaylist.value = applicationWindow.settings.auto_load_playlist
            stayLoggedInConfig.value = applicationWindow.settings.stay_logged_in
            defaultPlayAction.value = applicationWindow.settings.defaultPlayAction
            autoPlayOnAppendWhenIdleConfig.value = applicationWindow.settings.autoPlayOnAppendWhenIdle
            artworkEffectsConfig.value = applicationWindow.settings.artworkEffects
            blurBackdropsConfig.value = applicationWindow.settings.blurBackdrops
            homeCoverFlowConfig.value = applicationWindow.settings.homeCoverFlow
            autoContinueConfig.value = applicationWindow.settings.autoContinue
            autoContinueWeightsConfig.value = applicationWindow.settings.autoContinueWeights
            autoContinueShuffleConfig.value = applicationWindow.settings.autoContinueShuffle
            try {
                homescreenSectionOrderConfig.value = JSON.stringify(applicationWindow.settings.homescreenSectionOrder || [])
            } catch (e) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Personal: failed to persist homescreenSectionOrder:", e)
            }

            recentListConfig.value = applicationWindow.settings.recentList
            yourListConfig.value = applicationWindow.settings.yourList
            topartistListConfig.value = applicationWindow.settings.topartistList
            topalbumsListConfig.value = applicationWindow.settings.topalbumsList
            toptrackListConfig.value = applicationWindow.settings.toptrackList
            personalPlaylistListConfig.value = applicationWindow.settings.personalPlaylistList
            dailyMixesListConfig.value = applicationWindow.settings.dailyMixesList
            radioMixesListConfig.value = applicationWindow.settings.radioMixesList
            topArtistsListConfig.value = applicationWindow.settings.topArtistsList
            enableTrackPreloadingConfig.value = applicationWindow.settings.enableTrackPreloading
            crossfadeModeConfig.value = applicationWindow.settings.crossfadeMode
            crossfadeTimeMsConfig.value = applicationWindow.settings.crossfadeTimeMs
            debugLevelConfig.value = applicationWindow.settings.debugLevel
            lastTrackUrl.value = applicationWindow.settings.last_track_url
            lastTrackId.value = applicationWindow.settings.last_track_id
            lastTrackPosition.value = applicationWindow.settings.last_track_position
            
            // Save email history
            try {
                emailHistoryConfig.value = JSON.stringify(applicationWindow.settings.emailHistory || [])
            } catch (e) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("EMAIL: Error saving history:", e)
            }
        }
    }

    // PERFORMANCE: Defer non-critical initialization
    Timer {
        id: deferredInitTimer
        interval: 100  // 100ms delay
        running: false
        repeat: false
        onTriggered: {
            // Load non-critical settings after initial UI render
            applicationWindow.settings.recentList = recentListConfig.value
            applicationWindow.settings.yourList = yourListConfig.value
            applicationWindow.settings.topartistList = topartistListConfig.value
            applicationWindow.settings.topalbumsList = topalbumsListConfig.value
            applicationWindow.settings.toptrackList = toptrackListConfig.value
            applicationWindow.settings.personalPlaylistList = personalPlaylistListConfig.value
            applicationWindow.settings.dailyMixesList = dailyMixesListConfig.value
            applicationWindow.settings.radioMixesList = radioMixesListConfig.value
            applicationWindow.settings.topArtistsList = topArtistsListConfig.value
            
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("FALLBACK: Deferred settings loaded via timer (login not completed yet)")
            }
        }
    }

    // Startup timing for real launcher starts, where no console is attached:
    // milestones as "name=ms" in the configuration (dconf read /startupTimings),
    // only at debug level 2. - Claude Generated
    property double appStartMs: Date.now()
    ConfigurationValue {
        id: startupTimingsConfig
        key: "/startupTimings"
        defaultValue: ""
    }
    function milestone(name) {
        if (!settings || settings.debugLevel < 2) return
        var cur = String(startupTimingsConfig.value || "")
        if (name !== "window" && cur.indexOf(" " + name + "=") >= 0) return
        startupTimingsConfig.value = (name === "window" ? "" : cur) + " " + name + "=" + (Date.now() - appStartMs)
    }

    Component.onCompleted:
    {
        // CRITICAL settings - load immediately
        lastTrackUrl.value = ""       // stream URLs are not kept any more; drop what older versions stored
        applicationWindow.settings.token_type = token_type.value
        applicationWindow.settings.access_token = access_token.value
        applicationWindow.settings.refresh_token = refresh_token.value
        applicationWindow.settings.expiry_time = expiry_time.value
        applicationWindow.settings.mail = mail.value
        applicationWindow.settings.audio_quality = audioQuality.value
        applicationWindow.settings.resume_playback = resumePlayback.value
        applicationWindow.settings.hide_player = hidePlayerOnFinished.value
        applicationWindow.settings.auto_load_playlist = autoLoadPlaylist.value
        applicationWindow.settings.stay_logged_in = stayLoggedInConfig.value
        applicationWindow.settings.defaultPlayAction = defaultPlayAction.value
        applicationWindow.settings.autoPlayOnAppendWhenIdle = autoPlayOnAppendWhenIdleConfig.value
        applicationWindow.settings.artworkEffects = artworkEffectsConfig.value
        applicationWindow.settings.blurBackdrops = blurBackdropsConfig.value
        applicationWindow.settings.homeCoverFlow = homeCoverFlowConfig.value
        applicationWindow.settings.autoContinue = autoContinueConfig.value
        applicationWindow.settings.autoContinueWeights = String(autoContinueWeightsConfig.value)
        applicationWindow.settings.autoContinueShuffle = autoContinueShuffleConfig.value

        try {
            // Only assign when the stored order really differs. Handing the
            // property a fresh array always emits its change signal, even with
            // identical contents - and that rebuilds every delegate of the
            // homescreen Repeater, so the sections that are already on screen
            // are torn down and built again. - Claude Generated
            var order = JSON.parse(homescreenSectionOrderConfig.value)
            if (Array.isArray(order) && order.length > 0
                    && JSON.stringify(order)
                       !== JSON.stringify(applicationWindow.settings.homescreenSectionOrder)) {
                applicationWindow.settings.homescreenSectionOrder = order
            }
        } catch (e) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Personal: invalid homescreenSectionOrder, using default:", e)
        }
        applicationWindow.settings.enableTrackPreloading = enableTrackPreloadingConfig.value
        applicationWindow.settings.crossfadeMode = crossfadeModeConfig.value
        applicationWindow.settings.crossfadeTimeMs = crossfadeTimeMsConfig.value
        applicationWindow.settings.debugLevel = debugLevelConfig.value
        applicationWindow.settings.last_track_url = lastTrackUrl.value
        applicationWindow.settings.last_track_id = lastTrackId.value
        applicationWindow.settings.last_track_position = lastTrackPosition.value
        
        // Load email history
        try {
            var historyJson = emailHistoryConfig.value
            applicationWindow.settings.emailHistory = historyJson ? JSON.parse(historyJson) : []
            if (applicationWindow.settings.debugLevel >= 2) {
                console.log("EMAIL: Loaded history with", applicationWindow.settings.emailHistory.length, "entries")
            }
        } catch (e) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("EMAIL: Error loading history, resetting:", e)
            applicationWindow.settings.emailHistory = []
        }
        tidalApi.quality = audioQuality.value

        // LOG LEVEL INFORMATION - Display current debug configuration
        var debugLevel = applicationWindow.settings.debugLevel || 0
        var debugLevelNames = ["None", "Normal", "Informative", "Verbose/Spawn"]
        var levelName = debugLevelNames[debugLevel] || ("Custom:" + debugLevel)
        console.log("STARTUP: Tidal Player initialized with debug level", debugLevel, "(" + levelName + ")")
        milestone("window")
        if (debugLevel >= 1) {
            console.log("STARTUP: Track preloading:", applicationWindow.settings.enableTrackPreloading ? "enabled" : "disabled")
            console.log("STARTUP: Crossfade mode:", applicationWindow.settings.crossfadeMode, "time:", applicationWindow.settings.crossfadeTimeMs + "ms")
        }

        // PERFORMANCE: Critical initialization first
        authManager.checkAndLogin()
        // MPRIS is now initialized in MediaHandler

        // PERFORMANCE: Defer non-critical settings loading
        deferredInitTimer.start()
    }

    Component.onDestruction:
    {
        // Save resume state before closing
        if (settings.debugLevel >= 1) {
            console.log("RESUME: App closing - saving current state")
        }
        if (settings) {
            settings.saveCurrentState()
        }
        
        // Save all settings
        token_type.value = applicationWindow.settings.token_type
        access_token.value = applicationWindow.settings.access_token
        refresh_token.value = applicationWindow.settings.refresh_token
        expiry_time.value = applicationWindow.settings.expiry_time
        mail.value = applicationWindow.settings.mail
        audioQuality.value = applicationWindow.settings.audio_quality
        resumePlayback.value = applicationWindow.settings.resume_playback
        hidePlayerOnFinished.value = applicationWindow.settings.hide_player
        autoLoadPlaylist.value = applicationWindow.settings.auto_load_playlist
        stayLoggedInConfig.value = applicationWindow.settings.stay_logged_in

        recentListConfig.value = applicationWindow.settings.recentList
        yourListConfig.value = applicationWindow.settings.yourList
        topartistListConfig.value = applicationWindow.settings.topartistList
        topalbumsListConfig.value = applicationWindow.settings.topalbumsList
        toptrackListConfig.value = applicationWindow.settings.toptrackList
        personalPlaylistListConfig.value = applicationWindow.settings.personalPlaylistList

        dailyMixesListConfig.value = applicationWindow.settings.dailyMixesList
        radioMixesListConfig.value = applicationWindow.settings.radioMixesList
        topArtistsListConfig.value = applicationWindow.settings.topArtistsList
        enableTrackPreloadingConfig.value = applicationWindow.settings.enableTrackPreloading
        crossfadeModeConfig.value = applicationWindow.settings.crossfadeMode
        crossfadeTimeMsConfig.value = applicationWindow.settings.crossfadeTimeMs
        debugLevelConfig.value = applicationWindow.settings.debugLevel
        lastTrackUrl.value = applicationWindow.settings.last_track_url
        lastTrackId.value = applicationWindow.settings.last_track_id
        lastTrackPosition.value = applicationWindow.settings.last_track_position

        // "Stay logged in" off: the login ends with the app. The address stays.
        // - Claude Generated
        if (!applicationWindow.settings.stay_logged_in) {
            token_type.value = ""
            access_token.value = ""
            refresh_token.value = ""
            expiry_time.value = 0
        }
    }

}
