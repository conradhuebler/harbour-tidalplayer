// AuthManager.qml
import QtQuick 2.0
import Nemo.Configuration 1.0

Item {
    id: root

    // Properties
    property date currentDate: new Date()
    signal updateSettings()

    // Expiry values arrive as Unix-epoch seconds from the backend; older
    // stored values and ISO strings are accepted as well. - Claude Generated
    function toEpochSeconds(expiry) {
        if (expiry === undefined || expiry === null || expiry === "")
            return 0
        if (typeof expiry === "number")
            return Math.floor(expiry)
        var text = String(expiry)
        if (/^[0-9]+$/.test(text))
            return parseInt(text, 10)
        var parsed = new Date(text)
        if (isNaN(parsed.getTime()))
            return 0
        return Math.floor(parsed.getTime() / 1000)
    }

    // Funktionen zum Token-Management
    function updateTokens(type, token, rtoken, expiry) {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Update tokens", "expiry from server:", expiry)
        
        applicationWindow.settings.token_type = type
        applicationWindow.settings.access_token = token
        applicationWindow.settings.refresh_token = rtoken
        
        var expiryTime = toEpochSeconds(expiry)
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("AUTH: token expiry:", expiry, "->", expiryTime)

        applicationWindow.settings.expiry_time = expiryTime
        updateSettings()
    }

    function refreshTokens(token, rtoken, expiry) {
        if (settings.debugLevel >= 3) {
            console.log("AUTH: Refresh tokens - new_token:", token, "new_expiry:", expiry)
        } else if (settings.debugLevel >= 1) {
            console.log("AUTH: Token refreshed (length:", token.length, "chars) expiry:", expiry)
        }
        
        applicationWindow.settings.access_token = token
        if (rtoken) applicationWindow.settings.refresh_token = rtoken
        
        var expiryTime = toEpochSeconds(expiry)
        if (expiryTime > 0)
            applicationWindow.settings.expiry_time = expiryTime
        updateSettings()
    }

    function checkAndLogin() {
        // Check if we have any authentication data at all
        if (!applicationWindow.settings.access_token || 
            !applicationWindow.settings.refresh_token ||
            applicationWindow.settings.access_token === "" ||
            applicationWindow.settings.refresh_token === "") {
            
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH: No valid tokens found, skipping auto-login")
            }
            return
        }
        
        if (isTokenValid()) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH: Token valid, attempting login")
            }
            tidalApi.loginIn(applicationWindow.settings.token_type,
                                applicationWindow.settings.access_token,
                                applicationWindow.settings.refresh_token,
                                applicationWindow.settings.expiry_time)
        } else {
            // Token abgelaufen, mit Refresh Token versuchen
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH: Token expired, attempting refresh")
            }
            tidalApi.loginIn(applicationWindow.settings.token_type,
                                applicationWindow.settings.refresh_token,  // Als access_token für refresh
                                applicationWindow.settings.refresh_token,  // Als refresh_token
                                applicationWindow.settings.expiry_time)
        }
    }

    function isTokenValid() {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Token check - expiry:", applicationWindow.settings.expiry_time, "current:", Math.floor(new Date().getTime() / 1000))
        var currentUnixTime = Math.floor(new Date().getTime() / 1000)
        // Check if expiry_time is set and valid (not -1 or 0)
        if (!applicationWindow.settings.expiry_time || applicationWindow.settings.expiry_time <= 0) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Token invalid - no expiry time set")
            return false
        }
        var isValid = applicationWindow.settings.expiry_time > currentUnixTime
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Token valid:", isValid, "expires in:", (applicationWindow.settings.expiry_time - currentUnixTime), "seconds")
        return isValid
    }

    // Renews the access token before it expires; without this it dies after
    // a few hours and every API call fails until restart. - Claude Generated
    function ensureSession() {
        if (!tidalApi.loginTrue)
            return
        if (applicationWindow.settings.debugLevel >= 2)
            console.log("AUTH: periodic session check")
        tidalApi.checkSession(900)
    }

    Timer {
        id: sessionRenewTimer
        interval: 5 * 60 * 1000
        repeat: true
        running: tidalApi.loginTrue
        onTriggered: root.ensureSession()
    }

    function clearTokens() {
        // Check if user wants to stay logged in
        if (applicationWindow.settings.stay_logged_in) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH: Stay logged in is enabled - not clearing tokens")
            }
            return
        }
        
        _performTokenClear("automatic logout")
    }
    
    function forceLogout() {
        // Force logout regardless of stay_logged_in setting
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("AUTH: Force logout - ignoring stay_logged_in setting")
        }
        _performTokenClear("manual logout")
    }
    
    function _performTokenClear(reason) {
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("AUTH: Clearing authentication tokens (" + reason + ")")
        }
        
        // Show logout notification
        if (reason === "manual logout") {
            applicationWindow.showSuccessNotification(qsTr("Logged out"), qsTr("You have been logged out."))
        } else if (reason === "token expired") {
            applicationWindow.showWarningNotification(qsTr("Session expired"), qsTr("Your session has expired. Please log in again."))
        }
        
        // Clear QML settings (but keep email for easy re-login)
        applicationWindow.settings.token_type = ""
        applicationWindow.settings.access_token = ""
        applicationWindow.settings.refresh_token = ""
        applicationWindow.settings.expiry_time = 0
        
        // Clear loginTrue flag
        tidalApi.loginTrue = false
        
        // Stop current playback completely
        try {
            if (mediaController) {
                mediaController.stop()
                mediaController.setSource("")  // Clear source
                // Drop MPRIS / track metadata of the previous user. - Claude Generated
                if (typeof mediaController.clearTrackInfo === "function")
                    mediaController.clearTrackInfo()
                if (applicationWindow.settings.debugLevel >= 2) {
                    console.log("AUTH: Media playback stopped and source cleared")
                }
            }
            
            // Clear queue
            if (playlistManager) {
                playlistManager.clearPlayList()
                if (applicationWindow.settings.debugLevel >= 2) {
                    console.log("AUTH: Queue cleared")
                }
            }
        } catch (e) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH: Warning - could not stop playback:", e)
            }
        }
        
        // Clear resume playback data (user-specific)
        applicationWindow.settings.last_track_url = ""
        applicationWindow.settings.last_track_id = ""
        applicationWindow.settings.last_track_position = 0.0
        
        // Clear cache (user-specific data): track/album/... metadata, the
        // home-screen section cache and the favorite states. - Claude Generated
        try {
            if (cacheManager && typeof cacheManager.clearCache === "function") {
                cacheManager.clearCache()
                if (applicationWindow.settings.debugLevel >= 2)
                    console.log("AUTH: Cache cleared")
            }
            if (applicationWindow.personalPage && typeof applicationWindow.personalPage.clearCache === "function")
                applicationWindow.personalPage.clearCache()
            if (typeof favManager !== "undefined" && favManager)
                favManager.favoritesCache = ({})
        } catch (e) {
            if (applicationWindow.settings.debugLevel >= 1)
                console.log("AUTH: Warning - could not clear cache:", e)
        }

        // Notify Python backend to clear session
        if (tidalApi && tidalApi.pythonTidal) {
            try {
                tidalApi.pythonTidal.call('tidal.Tidaler.clearSession', [])
                if (applicationWindow.settings.debugLevel >= 2) {
                    console.log("AUTH: Notified Python backend to clear session")
                }
            } catch (e) {
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("AUTH: Warning - could not notify Python backend:", e)
                }
            }
        }
        
        // Force settings update to persist cleared values
        updateSettings()
        
        // Double-check: Force clear resume data in persistent storage
        try {
            if (typeof lastTrackUrl !== "undefined") lastTrackUrl.value = ""
            if (typeof lastTrackId !== "undefined") lastTrackId.value = ""
            if (typeof lastTrackPosition !== "undefined") lastTrackPosition.value = 0.0
            
            if (applicationWindow.settings.debugLevel >= 2) {
                console.log("AUTH: Forced clear of persistent resume data")
            }
        } catch (e) {
            if (applicationWindow.settings.debugLevel >= 1) {
                console.log("AUTH: Warning - could not force clear resume data:", e)
            }
        }
        
        if (applicationWindow.settings.debugLevel >= 1) {
            console.log("AUTH: Token clearing completed")
        }
    }
}
