// Claude Generated
//
// One page for every kind of playlist, so they handle the same way:
//   Tidal only      playlistId set, localName empty
//   this device     localName set, playlistId empty
//   linked          both set: the device copy and the Tidal playlist are kept in step
// Where it lives is told in the header and by the settings page; the tracks, Play All,
// renaming and removing tracks work alike.
import QtQuick 2.0
import Sailfish.Silica 1.0
import "widgets"

Page {
    id: page
    allowedOrientations: Orientation.All

    property string playlistId: ""      // Tidal uuid ("" = only on this device)
    property string playlistTitle: ""
    property string localName: ""       // name on the device ("" = only on Tidal)
    // Artwork for the hero header; empty falls back to a plain PageHeader.
    property url playlistImage: ""
    property string type // or alias ?

    property var entry: null            // storage row of the device playlist
    property bool ownPlaylist: false    // Tidal side: it is the user's own
    property bool isPublic: false

    // Where to go when the playlist is gone. Popping while a dialog or a page transition is
    // still on top hits the wrong page, so a leave is only done once this page is the active
    // one again (the dialog is closed), and then straight to the page below the playlist page.
    property var backPage: null
    property bool leaveRequested: false
    Timer {
        id: leaveTimer
        interval: 50
        onTriggered: {
            if (pageStack.busy) { restart(); return }      // a pop during a transition is ignored
            var target = page.backPage || pageStack.previousPage(page)
            page.leaveRequested = false
            if (target) pageStack.pop(target); else pageStack.pop()
        }
    }
    function leave() {
        leaveRequested = true
        if (status === PageStatus.Active) leaveTimer.start()
    }
    onStatusChanged: if (leaveRequested && status === PageStatus.Active) leaveTimer.start()

    readonly property bool onDevice: localName !== ""
    readonly property bool onTidal: playlistId !== ""
    readonly property bool linked: onDevice && onTidal
    readonly property bool canEditTracks: onDevice || (onTidal && ownPlaylist)

    function refreshEntry() {
        // a device copy may have appeared since (kept or copied from this Tidal playlist)
        if (!onDevice && onTidal) {
            var known = playlistStorage.findByTidalId(playlistId)
            if (known !== "") localName = known
        }
        entry = onDevice ? playlistStorage.getEntry(localName) : null
        if (onDevice && entry === null) {            // deleted from outside
            localName = ""
            if (!onTidal) { leave(); return }
        }
        if (entry) {
            if (entry.tidalId !== playlistId) playlistId = entry.tidalId   // linked or unlinked meanwhile
            if (playlistTitle === "") playlistTitle = entry.name
        }
    }

    function agoText(ms) {
        return ms > 0 ? Format.formatDate(new Date(ms), Formatter.DurationElapsed) : qsTr("never")
    }

    // What the header says about where this playlist lives.
    readonly property bool busyHere: playlistSync.busy && onDevice && playlistSync.statusText === localName
    readonly property string locationText: {
        if (busyHere) return qsTr("Synchronizing…")
        if (linked) {
            var s = qsTr("Synchronized with Tidal")
            if (entry) {
                var pending = playlistSync.pendingChanges(entry)
                if (pending > 0) s += " · " + qsTr("%n change(s) waiting", "", pending)
                else if (entry.syncedAt > 0) s += " · " + agoText(entry.syncedAt)
                else s += " · " + qsTr("not synchronized yet")
                if (entry.autoSync) s += " · " + qsTr("checks automatically")
            }
            return s
        }
        return onTidal ? qsTr("On Tidal") : qsTr("On this device")
    }

    // The first action of the pull-down depends on where the playlist lives, and says what it does.
    function primaryAction() {
        if (linked) {
            playlistSync.sync(localName)
        } else if (onDevice) {
            var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/ConfirmationDialog.qml"), {
                title: qsTr("Synchronize with Tidal"),
                message: qsTr("Creates “%1” in your Tidal account and keeps both in step: changes on either side are copied to the other.").arg(playlistTitle),
                acceptText: qsTr("Synchronize") })
            dlg.accepted.connect(function() { playlistSync.upload(localName, false) })
        } else if (ownPlaylist) {
            playlistSync.download(playlistId, playlistTitle, true, false)
        } else {
            playlistSync.download(playlistId, playlistTitle, false, false)
        }
    }

    function playAll() {
        if (onDevice) playlistManager.loadSavedPlaylist(localName)
        else playlistManager.replaceWithPlaylist(playlistId)
    }

    function openSettings() {
        pageStack.push(Qt.resolvedUrl("PlaylistSettingsPage.qml"), {
            localName: page.localName, playlistId: page.playlistId, playlistTitle: page.playlistTitle,
            ownPlaylist: page.ownPlaylist, isPublic: page.isPublic,
            backPage: page.backPage || pageStack.previousPage(page) })
    }

    // The page shows what Tidal says about the playlist (owner, public) as soon as it is known.
    Connections {
        target: tidalApi

        onCachePlaylist: {
            if (playlist_info.playlistid !== page.playlistId) return
            page.ownPlaylist = playlist_info.own === true
            page.isPublic = playlist_info.isPublic === true
        }

        onPlaylistChanged: if (playlistId === page.playlistId) tidalApi.requestPlaylistInfo(page.playlistId)

        onPlaylistDeleted: {
            if (playlistId !== page.playlistId) return
            // gone from Tidal: a device copy stays as a plain device playlist
            if (page.onDevice) {
                playlistStorage.unlinkPlaylist(page.localName)
                page.playlistId = ""
                page.refreshEntry()
            } else {
                applicationWindow.showInfoNotification(qsTr("Playlist"), qsTr("Playlist deleted"))
                page.leave()
            }
        }
    }

    Connections {
        target: playlistStorage
        onPlaylistEdited: if (!page.onDevice || name === page.localName || name === page.playlistTitle) page.refreshEntry()
        onPlaylistRenamed: {
            if (oldName !== page.localName) return
            if (page.playlistTitle === oldName) page.playlistTitle = newName
            page.localName = newName
            page.refreshEntry()
        }
        onPlaylistDeleted: {
            if (name !== page.localName) return
            page.localName = ""
            page.entry = null
            if (!page.onTidal) page.leave()
        }
    }

    Component.onCompleted: {
        // opened from a Tidal list (shelf, search) but also kept on this device: refreshEntry shows it as one
        refreshEntry()
        if (onTidal) tidalApi.requestPlaylistInfo(page.playlistId)
        // what is shown is the device copy: look at Tidal quietly, one request
        if (linked && tidalApi.loginTrue) playlistSync.syncQuiet(localName)
    }

    SilicaFlickable {
        id: flickable
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
        }
        contentHeight: flickable.height //trackList.height + Theme.paddingLarge + getBottomOffset()
        height: parent.height + miniPlayerPanel.height + getBottomOffset()

        PullDownMenu {
            busy: page.busyHere
            MenuItem {
                text: qsTr("Playlist settings…")
                onClicked: page.openSettings()
            }
            MenuItem {
                visible: tidalApi.loginTrue
                enabled: !playlistSync.busy
                text: page.linked ? qsTr("Synchronize now")
                      : page.onDevice ? qsTr("Synchronize with Tidal…")
                      : page.ownPlaylist ? qsTr("Synchronize with this device")
                      : qsTr("Copy to this device")
                onClicked: page.primaryAction()
            }
            MenuItem {
                text: qsTr("Play all")
                onClicked: page.playAll()
            }
        }

        function getBottomOffset()
        {
            // Landscape: the player sits on the right edge, not below. - Claude Generated
            if (minPlayerPanel.landscape) return 0
            if (minPlayerPanel.open) return ( 0.6 * minPlayerPanel.height )
            return minPlayerPanel.height * 0.2
        }

        TrackList {
            id: trackList
            anchors {
                fill: parent
                bottomMargin: getBottomOffset()
            }
            height: parent.height - getBottomOffset()
            title: page.playlistTitle
            type: "playlist"
            playlistId: page.playlistId
            trackIds: page.onDevice && page.entry ? page.entry.tracks : null
            headerImage: page.playlistImage
            headerFallbackIcon: "image://theme/icon-m-media-playlists"
            showMenu: false
            headerSubtitle: page.locationText
            headerPlayVisible: true
            editable: page.canEditTracks
            onHeaderPlayClicked: page.playAll()

            onRemoveRequested: {
                if (page.onDevice && page.entry) {
                    var rest = page.entry.tracks.filter(function(id) { return String(id) !== trackId })
                    playlistStorage.setTracks(page.localName, rest)
                    // an explicit edit of a linked playlist goes to Tidal right away (quietly)
                    if (page.linked) playlistSync.syncQuiet(page.localName)
                } else {
                    trackList.removeFromTidalPlaylist(trackId)
                }
            }

            function getBottomOffset()
            {
                if (minPlayerPanel.landscape) return 0
                if (minPlayerPanel.open) return ( 0.6 * minPlayerPanel.height )
                return 0
            }
        }
    }
}
