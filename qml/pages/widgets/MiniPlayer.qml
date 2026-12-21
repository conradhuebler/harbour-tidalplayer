import QtQuick 2.0
import Sailfish.Silica 1.0
import QtMultimedia 5.6
// import org.nemomobile.mpris 1.0
import Amber.Mpris 1.0

DockedPanel {
    id: miniPlayerPanel
    open: tidalApi.loginTrue
    property bool isFav: false

    // DockedPanel writes `open` itself when the panel is dragged past its
    // threshold - and that write drops the binding above for good, which is how
    // the player used to leave the screen with no way back. Fold down to the
    // peek strip instead, and drive `open` from the login state explicitly from
    // here on, because the binding is gone the first time this fires.
    // - Claude Generated
    onOpenChanged: {
        if (!open && tidalApi.loginTrue) {
            stateTouched = true         // the user folded it on purpose
            playerState = 0
            open = true
        }
    }

    // Brings the queue up without discarding the page stack: the queue tab on
    // the start page, the cover-flow queue page everywhere else.
    // - Claude Generated
    function showQueue() {
        var page = pageStack.currentPage
        if (page === applicationWindow.mainPage) {
            applicationWindow.mainPage.showPlaylist()
        } else if (!page || String(page).indexOf("QueueCoverFlowPage") !== 0) {
            pageStack.push(Qt.resolvedUrl("../QueueCoverFlowPage.qml"))
        }
    }

    // The queue button: each tap shows the queue the other way - first the
    // list on the start page, a second tap the cover flow, a third the list
    // again. From any other page it starts with the list. - Claude Generated
    function toggleQueue() {
        var page = pageStack.currentPage
        var main = applicationWindow.mainPage
        if (page && String(page).indexOf("QueueCoverFlowPage") === 0) {
            pageStack.pop(main)
            main.showPlaylist()
        } else if (page === main && main.queueTabShown) {
            pageStack.push(Qt.resolvedUrl("../QueueCoverFlowPage.qml"))
        } else {
            pageStack.pop(main)
            main.showPlaylist()
        }
    }

    Connections {
        target: tidalApi
        onLoginTrueChanged: miniPlayerPanel.open = tidalApi.loginTrue
    }

    // Landscape/tablet: the player leaves the bottom edge and becomes a
    // full-height column on the right, where a wide screen has room to spare.
    // The panel's parent is the pageStack, which fills the window's rotating
    // item - so its width/height already follow the orientation and comparing
    // them is enough. - Claude Generated
    readonly property bool landscape: parent ? parent.width > parent.height : false
    readonly property real landscapeWidth:
        parent ? Math.min(parent.width * 0.35, Theme.itemSizeExtraLarge * 2.5) : 0

    dock: landscape ? Dock.Right : Dock.Bottom
    width: landscape ? landscapeWidth : parent.width
    height: landscape ? parent.height : getPlayerHeight()

    // What a page has to keep free. DockedPanel only offers `visibleSize`,
    // which says nothing about the edge the panel sits on; it is 0 while the
    // panel is closed and follows the open/close animation. - Claude Generated
    readonly property real reservedBottom: landscape ? 0 : visibleSize
    readonly property real reservedRight: landscape ? visibleSize : 0

    // Three-state MiniPlayer system - Claude Generated
    // 0=Peek (only the chevron strip), 1=Mini, 2=Normal. Peek replaces the old
    // "hidden" state: closing the panel outright left the pulley menu as the
    // only way back, and every imperative write to `open` also killed its
    // binding to the login state. - Claude Generated
    // Starts folded: with nothing queued a large panel full of disabled
    // buttons is noise. It opens by itself when the first track is queued
    // (see _autoExpand), unless the user has chosen a state.
    property int playerState: 0
    property bool stateTouched: false
    property int _lastQueueSize: 0
    // The queue ran out and the player was asked to hide: title and cover blank
    property bool finishedHidden: false
    // bumped when track metadata arrives, so the info label looks again
    property int infoRevision: 0

    function _autoExpand() {
        var size = playlistManager.size
        if (size === 0) {
            stateTouched = false
        } else if (_lastQueueSize === 0 && !stateTouched) {
            playerState = 2
        }
        _lastQueueSize = size
    }
    Component.onCompleted: _autoExpand()
    property real hiddenHeight: toggleStrip.height + Theme.paddingSmall * 2
    // Mini shows the toggle strip, the transport row and the title - plus the
    // hairline progress at the panel's bottom edge, which costs no layout
    // height. Derived instead of a magic multiple so the state cannot end up
    // taller than the panel it has to fit in. - Claude Generated
    property real miniHeight: Theme.paddingSmall * 4
                              + toggleStrip.height
                              + Theme.itemSizeMedium
                              + titleContainer.height
    // Normal = Mini plus the progress slider and the info row.
    property real normalHeight: miniHeight + progressContainer.height + infoRow.height
                                + 2 * Theme.paddingSmall
    
    function getPlayerHeight() {
        switch(playerState) {
            case 0: return hiddenHeight
            case 1: return miniHeight
            case 2: return normalHeight
            default: return normalHeight
        }
    }
    
    // Smooth height transitions
    Behavior on height {
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutCubic
        }
    }

    // Landscape: the column is calm until it is touched. The buttons, the
    // slider and the info row fade in on any touch and out again a few
    // seconds after the last one. In portrait they are simply always there.
    // - Claude Generated
    property bool overlayRequested: false
    readonly property bool controlsAwake: !landscape || overlayRequested
    readonly property bool touching: progressSlider.pressed || favButton.pressed
                                     || prevButton.pressed || playButton.pressed
                                     || nextButton.pressed || queueButton.pressed
                                     || lyricsButton.pressed || timerButton.pressed
    Timer {
        interval: 4000
        running: miniPlayerPanel.landscape && miniPlayerPanel.overlayRequested && !miniPlayerPanel.touching
        onTriggered: miniPlayerPanel.overlayRequested = false
    }

    MouseArea {
        id: swipeArea
        anchors.fill: parent
        z: 0  // Same level as background image
        
        property real startY: 0
        property real startX: 0
        property real swipeThreshold: 100
        
        preventStealing: true
        propagateComposedEvents: false

        // contains() takes coordinates in the item's own space, so the point
        // has to be mapped there first - the controls sit inside a margined
        // Column, not at the panel's origin. - Claude Generated
        function touchInside(item, x, y) {
            if (!item || !item.visible || item.opacity < 0.5)
                return false
            var p = swipeArea.mapToItem(item, x, y)
            return p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height
        }

        onPressed: {
            startY = mouse.y
            startX = mouse.x
            miniPlayerPanel.overlayRequested = true
            // Check if touch is on interactive controls - exclude them from swipe handling
            var touchOnControls = touchInside(controlsContainer, mouse.x, mouse.y)
            var touchOnProgressArea = touchInside(progressContainer, mouse.x, mouse.y)
            var touchOnInfoButtons = touchInside(lyricsButton, mouse.x, mouse.y) || touchInside(timerButton, mouse.x, mouse.y)

            mouse.accepted = !touchOnControls && !touchOnProgressArea && !touchOnInfoButtons

            if (applicationWindow.settings.debugLevel >= 3) {
                console.log("SWIPE: Touch at", mouse.x, mouse.y, "controls:", touchOnControls, "progress:", touchOnProgressArea, "accepted:", mouse.accepted)
            }
        }
        
        onMouseYChanged: {
            if (Math.abs(mouse.y - startY) > Theme.paddingMedium) {
                mouse.accepted = true
            }
        }

        onReleased: {
            var delta = startY - mouse.y
            if (miniPlayerPanel.landscape) return   // no fold states in the column; a touch only wakes the buttons
            var st = miniPlayerPanel.playerState

            // Swipe up unfolds one step (Peek -> Mini -> Normal); from Normal it
            // shows the queue, without popping any page. Swipe down folds one
            // step (Normal -> Mini -> Peek). - Claude Generated
            if (delta > swipeThreshold) {
                if (st < 2) {
                    miniPlayerPanel.playerState = st + 1
                    miniPlayerPanel.stateTouched = true
                } else {
                    miniPlayerPanel.showQueue()
                }
            } else if (delta < -swipeThreshold && st > 0) {
                miniPlayerPanel.playerState = st - 1
                miniPlayerPanel.stateTouched = true
            }
            // A tap elsewhere on the panel does nothing on purpose: collapsing used to be
            // bound to it, which is invisible, easy to trigger by missing a
            // button, and near impossible to undo once collapsed - the free
            // area it needs is exactly what collapsing takes away. The chevron
            // at the top of the panel does it instead. - Claude Generated
        }

        onCanceled: {}
    }    

    // Hintergrundbild: das Artwork des laufenden Tracks, weichgezeichnet.
    // - Claude Generated
    BlurBackdrop {
        id: bgImage
        anchors.fill: parent
        source: miniPlayerPanel.finishedHidden ? "" : mediaController.current_track_image
        dim: 0.35
        fadeOut: false
        z: 0 // Hinter allen anderen Elementen
    }


    Rectangle {
        anchors.fill: parent
        // Der Scrim liegt in der Farbe, nicht in der Opazitaet des Items -
        // sonst wuerden die Bedienelemente mit ausgeblendet. - Claude Generated
        color: Theme.rgba(Theme.overlayBackgroundColor, 0.55)

        // Collapsed state: the progress as a hairline on the panel's bottom
        // edge. It carries the information the full slider would, without
        // taking the height that collapsing is supposed to give back.
        // - Claude Generated
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: Math.max(2, Math.round(Theme.paddingSmall / 3))
            color: Theme.rgba(Theme.primaryColor, 0.2)
            visible: !miniPlayerPanel.landscape
                     && miniPlayerPanel.playerState <= 1
                     && mediaController.duration > 0
            z: 2

            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: parent.width * (mediaController.duration > 0
                                       ? mediaController.position / mediaController.duration : 0)
                color: Theme.highlightColor
            }
        }

        // Neu strukturierter Hauptcontainer - Claude Generated
        Column {
            anchors.fill: parent
            anchors.margins: miniPlayerPanel.landscape ? 0 : Theme.paddingSmall
            spacing: Theme.paddingSmall
            z: 1 // Über dem Hintergrundbild

            // 0. Collapse / expand. An explicit target instead of the old
            //    tap-anywhere gesture: it says which way it goes, it is
            //    reachable in both states, and it does not compete with the
            //    transport buttons. Drawn rather than themed so it cannot
            //    depend on an icon name. - Claude Generated
            Item {
                id: toggleStrip
                width: parent.width
                // Thin while the panel has other content, but a proper touch
                // target when it is all that is left. - Claude Generated
                height: !visible ? 0
                        : (miniPlayerPanel.playerState === 0
                           ? Theme.itemSizeExtraSmall
                           : Math.round(Theme.paddingLarge * 1.5))
                // Landscape fills the height anyway - nothing to collapse.
                visible: !miniPlayerPanel.landscape

                Item {
                    id: chevron
                    anchors.centerIn: parent
                    width: Theme.iconSizeSmall
                    height: parent.height

                    // Down while there is something to fold away (Normal), up
                    // when a tap unfolds the panel (Mini, Peek). - Claude Generated
                    readonly property bool pointsUp: miniPlayerPanel.playerState < 2
                    readonly property real thickness: Math.max(2, Math.round(Theme.paddingSmall / 3))
                    readonly property real arm: width / 2
                    readonly property color armColor:
                        toggleArea.pressed ? Theme.highlightColor
                                           : Theme.rgba(Theme.primaryColor, 0.5)

                    Rectangle {
                        x: 0
                        y: (chevron.height - height) / 2
                        width: chevron.arm
                        height: chevron.thickness
                        radius: height / 2
                        color: chevron.armColor
                        transformOrigin: Item.Right
                        rotation: chevron.pointsUp ? -20 : 20
                        Behavior on rotation { NumberAnimation { duration: 150 } }
                    }
                    Rectangle {
                        x: chevron.arm
                        y: (chevron.height - height) / 2
                        width: chevron.arm
                        height: chevron.thickness
                        radius: height / 2
                        color: chevron.armColor
                        transformOrigin: Item.Left
                        rotation: chevron.pointsUp ? 20 : -20
                        Behavior on rotation { NumberAnimation { duration: 150 } }
                    }
                }

                MouseArea {
                    id: toggleArea
                    // Bigger than the thin strip it sits on: reaches into the
                    // column's margin above and a little over the row below
                    // (that row is declared later and wins where they overlap).
                    // The strip's own height - and so the layout - is unchanged.
                    anchors.fill: parent
                    anchors.topMargin: -Theme.paddingSmall
                    anchors.bottomMargin: -Theme.paddingMedium
                    onClicked: {
                        // Normal <-> Mini; from Peek straight to Normal.
                        // Peek itself is reached by dragging the panel down.
                        miniPlayerPanel.stateTouched = true
                        miniPlayerPanel.playerState =
                            miniPlayerPanel.playerState === 2 ? 1 : 2
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("PLAYER: state ->", miniPlayerPanel.playerState)
                    }
                }
            }

            // 1. Cover art, landscape only: the cover fills the column's full
            //    width, edge to edge. The buttons below are only there while
            //    the screen is being touched (see controlsAwake); the title
            //    stays. A tap on the cover wakes them. - Claude Generated
            Item {
                width: parent.width
                height: miniPlayerPanel.landscape ? width : 0
                visible: miniPlayerPanel.landscape

                CoverArt {
                    id: coverArt
                    anchors.fill: parent
                    source: bgImage.source
                    radius: 0
                    elevation: 0
                    reflection: 0
                }
            }

            // 1. Transport: heart, previous, play, next, queue - evenly spaced
            //    with play in the exact middle. - Claude Generated
            Item {
                id: controlsContainer
                enabled: miniPlayerPanel.controlsAwake
                opacity: miniPlayerPanel.controlsAwake ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                width: parent.width
                height: Theme.itemSizeMedium
                visible: miniPlayerPanel.landscape || playerState >= 1

                readonly property real slot: width / 5

                IconButton {
                    id: favButton
                    x: 0
                    width: controlsContainer.slot
                    height: parent.height
                    // outline vs filled, both at full opacity; the track
                    // that is playing, not the last one anyone asked about
                    icon.source: miniPlayerPanel.isFav ? "image://theme/icon-m-favorite-selected"
                                                       : "image://theme/icon-m-favorite"
                    highlighted: miniPlayerPanel.isFav
                    enabled: mediaController.track_id !== ""
                    onClicked: favManager.setTrackFavoriteInfo(mediaController.track_id, !miniPlayerPanel.isFav)
                }

                IconButton {
                    id: prevButton
                    x: controlsContainer.slot
                    width: controlsContainer.slot
                    height: parent.height
                    icon.source: "image://theme/icon-m-previous"
                    enabled: playlistManager.canPrev
                    onClicked: {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("prev button pressed")
                        playlistManager.previousTrackClicked()
                    }
                }

                IconButton {
                    id: playButton
                    x: controlsContainer.slot * 2
                    width: controlsContainer.slot
                    height: parent.height
                    icon.source: mediaController.isPlaying ? "image://theme/icon-m-pause" : "image://theme/icon-m-play"
                    onClicked: {
                        if (mediaController.isPlaying) {
                            mediaController.pause()
                        } else {
                            mediaController.play()
                        }
                    }
                }

                IconButton {
                    id: nextButton
                    x: controlsContainer.slot * 3
                    width: controlsContainer.slot
                    height: parent.height
                    icon.source: "image://theme/icon-m-next"
                    enabled: playlistManager.canNext
                    onClicked: {
                        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                            console.log("next button pressed")
                        playlistManager.nextTrackClicked()
                    }
                }

                IconButton {
                    id: queueButton
                    x: controlsContainer.slot * 4
                    width: controlsContainer.slot
                    height: parent.height
                    icon.source: "image://theme/icon-m-media-playlists"
                    onClicked: miniPlayerPanel.toggleQueue()
                }
            }

            // 2. Title and artist on two centred lines, elided. (An endless
            //    marquee repainted all the time and was hard to read.)
            Item {
                id: titleContainer
                width: parent.width
                height: mediaTitle.implicitHeight + mediaArtist.implicitHeight + Theme.paddingSmall
                visible: miniPlayerPanel.landscape || playerState >= 1

                Label {
                    id: mediaTitle
                    anchors { left: parent.left; right: parent.right; top: parent.top
                              leftMargin: Theme.paddingMedium; rightMargin: Theme.paddingMedium }
                    font.pixelSize: Theme.fontSizeMedium
                    font.bold: true
                    horizontalAlignment: Text.AlignHCenter
                    truncationMode: TruncationMode.Elide
                    text: miniPlayerPanel.finishedHidden ? "" : mediaController.current_track_title
                }

                Label {
                    id: mediaArtist
                    anchors { left: parent.left; right: parent.right; top: mediaTitle.bottom
                              leftMargin: Theme.paddingMedium; rightMargin: Theme.paddingMedium }
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    horizontalAlignment: Text.AlignHCenter
                    truncationMode: TruncationMode.Elide
                    text: miniPlayerPanel.finishedHidden ? "" : mediaController.current_track_artist
                }
            }

            // 3. Progress Slider mit inline Zeit - Nur in Normal mode
            Item {
                id: progressContainer
                enabled: miniPlayerPanel.controlsAwake
                opacity: miniPlayerPanel.controlsAwake ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                width: parent.width
                // Landscape stacks the times under the slider, so the slider
                // itself gets the panel's full width. - Claude Generated
                height: miniPlayerPanel.landscape
                        ? sliderRow.height + timeRow.height
                        : Math.max(Theme.fontSizeExtraSmall, Theme.paddingMedium) + Theme.paddingSmall
                visible: miniPlayerPanel.landscape || playerState === 2

                // Target time (visible when dragging) - Moved above the row
                Label {
                    id: targetTime
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: miniPlayerPanel.landscape ? sliderRow.top : sliderRow.bottom
                    anchors.bottomMargin: Theme.paddingSmall
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    visible: progressSlider.pressed
                    text: {
                        if (progressSlider.pressed && mediaController.duration > 0) {
                            var targetSeconds = (progressSlider.value / 100) * (mediaController.duration / 1000)
                            return "→ " + (targetSeconds > 3599 ? 
                                Format.formatDuration(targetSeconds, Formatter.DurationLong) :
                                Format.formatDuration(targetSeconds, Formatter.DurationShort))
                        }
                        return ""
                    }
                }

                // Row with aligned slider and time labels
                Row {
                    id: sliderRow
                    // Portrait keeps the times beside the slider and the row
                    // centred; landscape puts the row at the top and the times
                    // below it. - Claude Generated
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: miniPlayerPanel.landscape ? undefined : parent.verticalCenter
                    anchors.top: miniPlayerPanel.landscape ? parent.top : undefined
                    width: parent.width
                    spacing: Theme.paddingMedium

                    // Current time links
                    Label {
                        id: currentTime
                        visible: !miniPlayerPanel.landscape
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: {
                            var pos = mediaController.position / 1000
                            return pos > 3599 ? 
                                Format.formatDuration(pos, Formatter.DurationLong) :
                                Format.formatDuration(pos, Formatter.DurationShort)
                        }
                    }

                    Slider {
                        id: progressSlider
                        width: miniPlayerPanel.landscape
                               ? sliderRow.width
                               : sliderRow.width - currentTime.width - totalTime.width - sliderRow.spacing * 2
                        // Silica's default dead margins are Screen.width/8 on
                        // each side - meant for a full-width settings slider.
                        // In this panel they eat most of the groove.
                        // - Claude Generated
                        leftMargin: Theme.paddingLarge
                        rightMargin: Theme.paddingLarge
                        anchors.verticalCenter: parent.verticalCenter
                        minimumValue: 0
                        maximumValue: 100
                        enabled: mediaController.duration > 0
                        visible: mediaController.duration > 0
                        //height: Theme.paddingMedium
                        z: 10

                        onPressedChanged: {
                            if (applicationWindow.settings.debugLevel >= 2) {
                                console.log("SLIDER: Pressed state changed to", pressed)
                            }
                        }
                    }

                    // Total time rechts
                    Label {
                        id: totalTime
                        visible: !miniPlayerPanel.landscape
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: {
                            var dur = mediaController.duration / 1000
                            return dur > 3599 ? 
                                Format.formatDuration(dur, Formatter.DurationLong) :
                                Format.formatDuration(dur, Formatter.DurationShort)
                        }
                    }
                }

                // Landscape: the times take the line under the slider. They
                // reuse the labels above, which keep their bindings while
                // hidden. - Claude Generated
                Item {
                    id: timeRow
                    anchors.top: sliderRow.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: miniPlayerPanel.landscape
                            ? Math.round(Theme.fontSizeExtraSmall * 1.6) : 0
                    visible: miniPlayerPanel.landscape

                    Label {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: currentTime.text
                    }
                    Label {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: totalTime.text
                    }
                }
            }

            // 4. Info row (Normal and landscape): lyrics, where we are in the
            //    queue and what comes next, the sleep timer. - Claude Generated
            Item {
                id: infoRow
                enabled: miniPlayerPanel.controlsAwake
                opacity: miniPlayerPanel.controlsAwake ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                width: parent.width
                height: Theme.itemSizeSmall
                visible: miniPlayerPanel.landscape || playerState === 2

                IconButton {
                    id: lyricsButton
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    width: Theme.itemSizeSmall
                    height: Theme.itemSizeSmall
                    icon.source: "image://theme/icon-m-note"
                    enabled: mediaController.track_id !== ""
                    onClicked: {
                        var page = pageStack.currentPage
                        if (!page || String(page).indexOf("LyricsPage") !== 0)
                            pageStack.push(Qt.resolvedUrl("../LyricsPage.qml"))
                    }
                }

                IconButton {
                    id: timerButton
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: Theme.itemSizeSmall
                    height: Theme.itemSizeSmall
                    icon.source: "image://theme/icon-m-timer"
                    highlighted: applicationWindow.remainingSeconds > 0
                    onClicked: pageStack.push(Qt.resolvedUrl("../../dialogs/SleepTimerDialog.qml"))

                    Label {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom
                                  bottomMargin: Theme.paddingSmall }
                        visible: applicationWindow.remainingSeconds > 0
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.highlightColor
                        text: applicationWindow.formatTimerDuration(applicationWindow.remainingMinutes)
                    }
                }

                Label {
                    id: playlistInfo
                    anchors { left: lyricsButton.right; right: timerButton.left; verticalCenter: parent.verticalCenter }
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    truncationMode: TruncationMode.Elide

                    text: {
                        var infoText = ""
                        var rev = miniPlayerPanel.infoRevision   // re-evaluate when metadata arrives
                        if (playlistManager.totalTracks > 0) {
                            infoText = playlistManager.playlistProgress + " • " + playlistManager.totalDurationFormatted

                            // Next Track Info
                            var nextIndex = playlistManager.currentIndex + 1
                            if (nextIndex < playlistManager.totalTracks) {
                                // pure lookups: no request, no state change
                                var nextTrackId = playlistManager.requestPlaylistItem(nextIndex)
                                var nextTrackInfo = nextTrackId ? cacheManager.peekTrack(nextTrackId) : null
                                if (nextTrackInfo) {
                                    infoText += "\n" + qsTr("Next: %1 - %2").arg(nextTrackInfo.artist).arg(nextTrackInfo.title)
                                }
                            }
                        }
                        return infoText
                    }
                }
            }
        }

    }

    // Connections bleiben unverändert


    Connections {
        target: mediaController

        onPositionChanged: {
            if (!progressSlider.pressed && mediaController.duration > 0) {
                progressSlider.value = (mediaController.position / mediaController.duration) * 100
            }
        }
    }

    Connections {
        target: progressSlider
        onReleased: {
            if (mediaController.duration > 0) {
                var seekPosition = (progressSlider.value / 100) * mediaController.duration
                if (applicationWindow.settings.debugLevel >= 1) {
                    console.log("SLIDER: Seeking to position", seekPosition, "ms (", Math.round(seekPosition/1000), "s )")
                }
                // Use DualAudioManager's seek function instead of MediaController's
                mediaController.dualAudioManager.seek(seekPosition)
            }
        }
    }

    Connections {
        target: mediaController
        onCurrentTrackChanged: {
            if (miniPlayerPanel.finishedHidden) {
                // playback resumed after the queue had run out and the player
                // had folded itself away
                miniPlayerPanel.finishedHidden = false
                if (!miniPlayerPanel.stateTouched && miniPlayerPanel.playerState === 0)
                    miniPlayerPanel.playerState = 2
            }
            miniPlayerPanel.isFav = favManager.isFavorite(trackInfo.trackid)
        }
    }

    Connections {
        target: playlistManager
        onPlaylistFinished: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Playlist finished, hide player: " + applicationWindow.settings.hide_player)
            if (applicationWindow.settings.hide_player) {
                miniPlayerPanel.finishedHidden = true
                // Fold down to the strip instead of closing the panel: hide()
                // writes `open`, which drops its binding to the login state,
                // and a closed panel has nothing left to grab. The slider's
                // own `visible` binding already follows the duration - writing
                // it here used to replace that binding for good.
                // - Claude Generated
                miniPlayerPanel.playerState = 0
            }
        }
        // next/prev `enabled` are bindings on canNext/canPrev - never assign them
        onListChanged: {
            miniPlayerPanel._autoExpand()
            // ask for the next track's metadata once, for the info label
            var nextId = playlistManager.requestPlaylistItem(playlistManager.currentIndex + 1)
            if (nextId)
                cacheManager.requestTrackOnce(nextId)
        }
        onCurrentIndexChanged: {
            var nextId = playlistManager.requestPlaylistItem(playlistManager.currentIndex + 1)
            if (nextId)
                cacheManager.requestTrackOnce(nextId)
        }
    }

    Connections {
        target: tidalApi
        onCacheTrack: miniPlayerPanel.infoRevision++
    }

    Connections {
        target: favManager

        onUpdateFavorite: {
            if (String(id) === String(mediaController.track_id))
                isFav = status
        }
    }
}
