import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/continueweights.js" as CW
import Nemo.Configuration 1.0

import "../components/"

Page {
    id: page
    allowedOrientations: Orientation.All

    // The state the player panel had before the start page folded it to
    // make room for this page; put back when the page is left.
    // - Claude Generated
    property int restorePlayerState: -1

    Component.onDestruction: {
        if (restorePlayerState >= 0 && typeof miniPlayerPanel !== "undefined" && miniPlayerPanel)
            miniPlayerPanel.playerState = restorePlayerState
    }

    // Configuration values - Claude Generated
    ConfigurationValue {
        id: qualityConfig
        key: "/audioQuality"
        defaultValue: ""
    }

    ConfigurationValue {
        id: artworkEffectsConfig
        key: "/artworkEffects"
        defaultValue: true
    }

    ConfigurationValue {
        id: blurBackdropsConfig
        key: "/blurBackdrops"
        defaultValue: true
    }

    ConfigurationValue {
        id: homeCoverFlowConfig
        key: "/homeCoverFlow"
        defaultValue: false
    }

    ConfigurationValue {
        id: autoContinueConfig
        key: "/autoContinue"
        defaultValue: false
    }

    ConfigurationValue {
        id: autoContinueShuffleConfig
        key: "/autoContinueShuffle"
        defaultValue: true
    }

    ContinueNames { id: continueNames }

    // "Similar tracks 60 %, Similar artists 40 %" - for the line under the button
    function continueSummary(text) {
        var w = CW.parse(text), keys = CW.active(w), out = []
        for (var i = 0; i < keys.length; ++i)
            out.push(continueNames.label(keys[i]) + " " + w[keys[i]] + " %")
        return out.join(", ")
    }

    SilicaFlickable {
        anchors.fill: parent
        // Keep the player's column clear in landscape. - Claude Generated
        anchors.rightMargin: minPlayerPanel.reservedRight
        anchors.bottomMargin: minPlayerPanel.reservedBottom
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            PageHeader {
                title: qsTr("Settings")
            }

            // Not logged in: the way in stays on top.
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Not logged in")
                color: Theme.secondaryColor
                visible: !tidalApi.loginTrue
            }

            // Can be entered before logging in.
            TextField {
                id: mailFieldLoggedOut
                visible: !tidalApi.loginTrue
                width: parent.width
                label: qsTr("Email address") + " ✎"
                placeholderText: qsTr("Email address")
                inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoPredictiveText
                text: applicationWindow.settings.mail || ""
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
                onActiveFocusChanged: {
                    if (!activeFocus && text !== (applicationWindow.settings.mail || "")) {
                        applicationWindow.settings.mail = text
                        authManager.updateSettings()
                    }
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Log in with Tidal")
                icon.source: "image://theme/icon-m-enter-accept"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                visible: !tidalApi.loginTrue
                preferredWidth: Theme.buttonWidthMedium
                onClicked: pageStack.push(Qt.resolvedUrl("../dialogs/OAuth.qml"))
            }

            // PLAYBACK
            SectionHeader {
                text: qsTr("Playback")
                visible: tidalApi.loginTrue
            }

            ComboBox {
                id: audioQuality
                visible: tidalApi.loginTrue
                label: qsTr("Audio quality")
                description: qsTr("Applies to the next track")
                property var qualities: ["LOW", "HIGH", "LOSSLESS", "HI_RES"]
                // ignore the index changes of the initial setup
                property bool ready: false
                menu: ContextMenu {
                    MenuItem { text: qsTr("Low (96 kbps)") }
                    MenuItem { text: qsTr("High (320 kbps)") }
                    MenuItem { text: qsTr("Lossless (FLAC)") }
                    MenuItem { text: qsTr("Hi-Res (FLAC, up to 24 bit)") }
                }
                onCurrentIndexChanged: {
                    if (!ready) return
                    if (currentIndex >= 0 && currentIndex < qualities.length) {
                        var quality = qualities[currentIndex]
                        if (applicationWindow.settings.audio_quality === quality) return
                        applicationWindow.settings.audio_quality = quality
                        qualityConfig.value = quality
                        // the backend reads the quality once per session: start a new one
                        tidalApi.quality = quality
                        tidalApi.reInit()
                    }
                }
            }

            TextSwitch {
                id: resumePlayback
                visible: tidalApi.loginTrue
                text: qsTr("Resume playback on startup")
                description: qsTr("Continue the last track when the app starts")
                checked: applicationWindow.settings.resume_playback
                onClicked: {
                    applicationWindow.settings.resume_playback = resumePlayback.checked
                }
            }

            TextSwitch {
                id: autoLoadPlaylist
                visible: tidalApi.loginTrue
                text: qsTr("Restore the last queue on startup")
                checked: applicationWindow.settings.auto_load_playlist
                onClicked: {
                    applicationWindow.settings.auto_load_playlist = autoLoadPlaylist.checked
                }
            }

            TextSwitch {
                id: enableTrackPreloading
                visible: tidalApi.loginTrue
                text: qsTr("Preload the next track")
                description: qsTr("Loads the next track in the background for smooth transitions (experimental)")
                checked: applicationWindow.settings.enableTrackPreloading || false
                onClicked: {
                    applicationWindow.settings.enableTrackPreloading = enableTrackPreloading.checked
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("Settings: Track preloading", enableTrackPreloading.checked ? "enabled" : "disabled")
                }
            }

            ComboBox {
                id: crossfadeMode
                visible: tidalApi.loginTrue && (applicationWindow.settings.enableTrackPreloading || false)
                label: qsTr("Transition")
                description: qsTr("How one track changes into the next")

                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("None")
                        property int value: 0
                    }
                    MenuItem {
                        text: qsTr("Fade out")
                        property int value: 1
                    }
                    MenuItem {
                        text: qsTr("Crossfade, follows buffering")
                        property int value: 2
                    }
                    MenuItem {
                        text: qsTr("Fade out, follows buffering")
                        property int value: 3
                    }
                }

                currentIndex: {
                    var mode = applicationWindow.settings.crossfadeMode
                    return (mode === undefined || mode < 0 || mode > 3) ? 1 : mode
                }

                onCurrentItemChanged: {
                    if (currentItem) {
                        applicationWindow.settings.crossfadeMode = currentItem.value
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("Settings: Transition mode changed to:", currentItem.value)
                    }
                }
            }

            Slider {
                id: crossfadeTime
                visible: tidalApi.loginTrue && (applicationWindow.settings.enableTrackPreloading || false)
                         && (applicationWindow.settings.crossfadeMode === 1)
                width: parent.width
                label: qsTr("Fade duration")
                minimumValue: 200
                maximumValue: 5000
                stepSize: 100
                value: applicationWindow.settings.crossfadeTimeMs || 1000
                valueText: qsTr("%1 s").arg((value / 1000).toFixed(1))

                onValueChanged: {
                    applicationWindow.settings.crossfadeTimeMs = value
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("Settings: Fade duration changed to:", value + "ms")
                }
            }

            // QUEUE
            SectionHeader {
                text: qsTr("Queue")
                visible: tidalApi.loginTrue
            }

            TextSwitch {
                id: autoPlayOnAppendWhenIdle
                visible: tidalApi.loginTrue
                text: qsTr("Start playing when adding to an empty queue")
                description: qsTr("If nothing is playing, “Add to queue” starts the first added track")
                checked: applicationWindow.settings.autoPlayOnAppendWhenIdle || false
                onClicked: {
                    applicationWindow.settings.autoPlayOnAppendWhenIdle = autoPlayOnAppendWhenIdle.checked
                    autoPlayOnAppendWhenIdleConfig.value = autoPlayOnAppendWhenIdle.checked
                }
            }

            TextSwitch {
                id: hidePlayerOnFinished
                visible: tidalApi.loginTrue
                text: qsTr("Fold the player when the queue ends")
                checked: applicationWindow.settings.hide_player
                onClicked: {
                    applicationWindow.settings.hide_player = hidePlayerOnFinished.checked
                }
            }

            TextSwitch {
                id: autoContinue
                visible: tidalApi.loginTrue
                text: qsTr("Keep playing")
                description: qsTr("When the last track starts, add similar music so the queue does not run dry. Off: playback stops at the end of the queue.")
                checked: applicationWindow.settings.autoContinue
                onClicked: {
                    applicationWindow.settings.autoContinue = autoContinue.checked
                    autoContinueConfig.value = autoContinue.checked
                }
            }

            Label {
                visible: tidalApi.loginTrue && autoContinue.checked
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("Each time, one source is picked at random, the more share it has the more often.")
            }

            ValueButton {
                id: continueSourcesButton
                visible: tidalApi.loginTrue && autoContinue.checked
                label: qsTr("Sources and shares")
                value: page.continueSummary(applicationWindow.settings.autoContinueWeights)
                onClicked: pageStack.push(Qt.resolvedUrl("../dialogs/ContinueSourcesDialog.qml"))
            }

            TextSwitch {
                visible: tidalApi.loginTrue && autoContinue.checked
                text: qsTr("Shuffle the added tracks")
                checked: applicationWindow.settings.autoContinueShuffle
                onClicked: {
                    applicationWindow.settings.autoContinueShuffle = checked
                    autoContinueShuffleConfig.value = checked
                }
            }

            // APPEARANCE
            SectionHeader {
                text: qsTr("Appearance")
            }

            TextSwitch {
                id: artworkEffects
                text: qsTr("Artwork effects")
                description: qsTr("Rounded covers with a soft shadow and a reflection. Turn off if scrolling stutters.")
                checked: applicationWindow.settings.artworkEffects
                onClicked: {
                    applicationWindow.settings.artworkEffects = artworkEffects.checked
                    artworkEffectsConfig.value = artworkEffects.checked
                }
            }

            TextSwitch {
                id: blurBackdrops
                text: qsTr("Blurred backdrops")
                description: qsTr("Blur the cover art behind detail page headers and the player")
                checked: applicationWindow.settings.blurBackdrops
                onClicked: {
                    applicationWindow.settings.blurBackdrops = blurBackdrops.checked
                    blurBackdropsConfig.value = blurBackdrops.checked
                }
            }

            TextSwitch {
                id: homeCoverFlow
                text: qsTr("Home screen as cover flow")
                description: qsTr("Show the home screen sections as a turning cover flow instead of a row of covers")
                checked: applicationWindow.settings.homeCoverFlow
                onClicked: {
                    applicationWindow.settings.homeCoverFlow = homeCoverFlow.checked
                    homeCoverFlowConfig.value = homeCoverFlow.checked
                }
            }

            // HOME SCREEN (the on/off switches of the sections live on the layout page)
            SectionHeader {
                text: qsTr("Home screen")
                visible: tidalApi.loginTrue
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Arrange home screen…")
                icon.source: "image://theme/icon-m-edit"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                visible: tidalApi.loginTrue
                onClicked: pageStack.push(Qt.resolvedUrl("HomescreenLayout.qml"))
            }

            // ACCOUNT (logged in): further down, it is not what one opens Settings for
            SectionHeader {
                text: qsTr("Account")
                visible: tidalApi.loginTrue
            }

            // Filled in from Tidal after the login; can be typed or corrected here.
            TextField {
                id: mailField
                visible: tidalApi.loginTrue
                width: parent.width
                label: qsTr("Email address") + " ✎"
                placeholderText: qsTr("Email address")
                inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoPredictiveText
                text: applicationWindow.settings.mail || ""
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
                onActiveFocusChanged: {
                    if (!activeFocus && text !== (applicationWindow.settings.mail || "")) {
                        applicationWindow.settings.mail = text
                        authManager.updateSettings()
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                visible: tidalApi.loginTrue
                text: qsTr("Tap the address to edit it.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                wrapMode: Text.Wrap
            }

            TextSwitch {
                id: stayLoggedIn
                visible: tidalApi.loginTrue
                text: qsTr("Stay logged in")
                description: qsTr("Stay signed in to Tidal after the app is closed. Off: you sign in again at the next start.")
                checked: applicationWindow.settings.stay_logged_in
                onClicked: {
                    applicationWindow.settings.stay_logged_in = stayLoggedIn.checked
                    if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                        console.log("Stay logged in setting:", stayLoggedIn.checked)
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Log out")
                icon.source: "image://theme/icon-m-cancel"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                visible: tidalApi.loginTrue
                color: Theme.errorColor
                onClicked: {
                    var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/ConfirmationDialog.qml"), {
                        title: qsTr("Log out"),
                        message: qsTr("Are you sure you want to log out? This will clear your stored credentials."),
                        acceptText: qsTr("Log out"),
                        cancelText: qsTr("Cancel")
                    })

                    if (dialog && dialog.accepted) {
                        dialog.accepted.connect(function() {
                            if (applicationWindow.settings.debugLevel >= 1) {
                                console.log("SETTINGS: User confirmed logout")
                            }
                            authManager.forceLogout()
                        })
                    } else {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("Warning: ConfirmationDialog or accepted signal not available")
                        // Fallback - log out directly if the dialog fails
                        authManager.forceLogout()
                    }
                }
            }

            // HINTS
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Show hints again")
                icon.source: "image://theme/icon-m-question"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                onClicked: {
                    applicationWindow.resetHints()
                    applicationWindow.showNotice(qsTr("Hints"), qsTr("The hints will show again"))
                }
            }

            // TROUBLESHOOTING
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Troubleshooting…")
                icon.source: "image://theme/icon-m-diagnostic"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                onClicked: pageStack.push(Qt.resolvedUrl("TroubleshootingPage.qml"))
            }
        }

        VerticalScrollDecorator {}
    }

    Component.onCompleted: {
        var savedQuality = applicationWindow.settings.audio_quality
        var idx = audioQuality.qualities.indexOf(savedQuality)
        // default to HIGH (index 1) if the stored value is unknown
        audioQuality.currentIndex = idx >= 0 ? idx : 1
        audioQuality.ready = true
    }
}
