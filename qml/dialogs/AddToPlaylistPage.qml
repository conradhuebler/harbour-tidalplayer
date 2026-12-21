// Claude Generated
// Pick the playlist for the given tracks: one that lives on this device, one on
// Tidal, or one that is both (synchronized). Or create a new one, wherever it
// should live. Tracks already in a playlist are skipped.
import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    property var trackIds: []          // ids as strings
    property string trackTitle: ""

    property bool busy: false
    property bool loaded: false
    property string targetId: ""       // Tidal playlist the tracks are being added to
    property string targetTitle: ""
    property var remoteOwn: []         // the user's own Tidal playlists

    readonly property string groupLinked: qsTr("Synchronized with Tidal")
    readonly property string groupTidal: qsTr("On Tidal")
    readonly property string groupDevice: qsTr("On this device")

    allowedOrientations: Orientation.All

    // Leave once this page is the active one again (the name dialog above it is closed):
    // a pop while the dialog is still on top would close the dialog's page instead.
    property bool leaveRequested: false
    Timer {
        id: leaveTimer
        interval: 50
        onTriggered: {
            if (pageStack.busy) { restart(); return }      // a pop during a transition is ignored
            page.leaveRequested = false
            pageStack.pop(pageStack.previousPage(page))
        }
    }
    function leave() {
        leaveRequested = true
        if (status === PageStatus.Active) leaveTimer.start()
    }
    onStatusChanged: if (leaveRequested && status === PageStatus.Active) leaveTimer.start()

    ListModel { id: playlistModel }

    function rebuild() {
        var rows = []
        var linkedIds = {}
        var local = playlistStorage.listForUi()
        for (var i = 0; i < local.length; i++) {
            var e = local[i]
            if (e.tidalId !== "") linkedIds[e.tidalId] = true
            rows.push({ kind: e.tidalId !== "" ? "linked" : "device",
                        group: e.tidalId !== "" ? groupLinked : groupDevice, order: e.tidalId !== "" ? 0 : 1,
                        title: e.name, localName: e.name, playlistId: e.tidalId, trackCount: e.trackCount })
        }
        for (var j = 0; j < remoteOwn.length; j++) {
            var r = remoteOwn[j]
            if (linkedIds[r.playlistid]) continue
            rows.push({ kind: "tidal", group: groupTidal, order: 2, title: r.title, localName: "",
                        playlistId: r.playlistid, trackCount: r.num_tracks || 0 })
        }
        rows.sort(function(a, b) {
            if (a.order !== b.order) return a.order - b.order
            var x = a.title.toLowerCase(), y = b.title.toLowerCase()
            return x < y ? -1 : x > y ? 1 : 0
        })
        playlistModel.clear()
        for (var k = 0; k < rows.length; k++) playlistModel.append(rows[k])
    }

    Timer { id: rebuildTimer; interval: 150; onTriggered: page.rebuild() }

    // A request that fails answers with the `error` signal only; do not spin forever.
    Timer {
        id: busyTimeout
        interval: 20000
        onTriggered: page.busy = false
    }
    Timer { id: loadedTimer; interval: 4000; onTriggered: page.loaded = true }

    function addToDevicePlaylist(row) {
        var entry = playlistStorage.getEntry(row.localName)
        if (!entry) return
        var have = {}
        for (var i = 0; i < entry.tracks.length; i++) have[String(entry.tracks[i])] = true
        var ids = entry.tracks.slice()
        var added = 0
        for (var j = 0; j < trackIds.length; j++) {
            var id = String(trackIds[j])
            if (!have[id]) { ids.push(id); have[id] = true; added++ }
        }
        if (added === 0) {
            applicationWindow.showInfoNotification(qsTr("Playlist"), qsTr("Already in “%1”").arg(row.title))
        } else {
            playlistStorage.setTracks(row.localName, ids)
            applicationWindow.showInfoNotification(qsTr("Playlist"), qsTr("Added to “%1”").arg(row.title))
            // a synchronized playlist follows on Tidal right away (quietly; it stays waiting if that fails)
            if (row.kind === "linked") playlistSync.syncQuiet(row.localName)
        }
        pageStack.pop()
    }

    function addToTidalPlaylist(row) {
        busy = true
        targetId = row.playlistId
        targetTitle = row.title
        busyTimeout.restart()
        tidalApi.addTracksToPlaylist(row.playlistId, trackIds)
    }

    SilicaListView {
        id: listView
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: minPlayerPanel.reservedBottom
        }
        model: playlistModel
        enabled: !page.busy

        header: PageHeader {
            title: qsTr("Add to playlist")
            description: page.trackIds.length > 1
                         ? qsTr("%n track(s)", "", page.trackIds.length)
                         : page.trackTitle
        }

        section.property: "group"
        section.criteria: ViewSection.FullString
        section.delegate: SectionHeader { text: section }

        PullDownMenu {
            MenuItem {
                text: qsTr("New playlist…")
                onClicked: {
                    var dlg = pageStack.push(Qt.resolvedUrl("PlaylistNameDialog.qml"),
                                             { dialogTitle: qsTr("New playlist"), askLocation: true })
                    dlg.accepted.connect(function() {
                        if (applicationWindow.createPlaylistFrom(dlg.name, dlg.location, page.trackIds.slice(), 0))
                            page.leave()
                    })
                }
            }
        }

        delegate: ListItem {
            id: rowItem
            width: listView.width
            contentHeight: Theme.itemSizeMedium
            onClicked: {
                if (model.kind === "tidal") page.addToTidalPlaylist(model)
                else page.addToDevicePlaylist(model)
            }

            Icon {
                id: kindIcon
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                source: model.kind === "linked" ? "image://theme/icon-m-sync"
                        : model.kind === "tidal" ? "image://theme/icon-m-cloud-download" : "image://theme/icon-m-device"
                color: model.kind === "linked" ? Theme.highlightColor
                       : model.kind === "tidal" ? Theme.primaryColor : Theme.secondaryColor
                highlighted: rowItem.highlighted
            }

            Column {
                anchors {
                    left: kindIcon.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: model.title
                    truncationMode: TruncationMode.Elide
                    color: rowItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: qsTr("%n track(s)", "", model.trackCount)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: rowItem.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }
        }

        ViewPlaceholder {
            enabled: playlistModel.count === 0 && page.loaded && !page.busy
            text: qsTr("No playlists yet")
            hintText: qsTr("Pull down to create one")
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.busy || (playlistModel.count === 0 && !page.loaded)
    }

    Connections {
        target: tidalApi

        onPersonalPlaylistAdded: {
            if (playlist_info.own === false) return
            var list = page.remoteOwn
            for (var i = 0; i < list.length; i++)
                if (list[i].playlistid === playlist_info.playlistid) return
            list.push(playlist_info)
            page.remoteOwn = list
            rebuildTimer.restart()
        }

        onPlaylistTracksAdded: {
            if (playlistId !== page.targetId) return
            busyTimeout.stop()
            page.busy = false
            if (added === 0)
                applicationWindow.showInfoNotification(qsTr("Playlist"),
                    qsTr("Already in “%1”").arg(page.targetTitle))
            else if (added < requested)
                applicationWindow.showInfoNotification(qsTr("Playlist"),
                    qsTr("%1 of %2 added to “%3”").arg(added).arg(requested).arg(page.targetTitle))
            else
                applicationWindow.showInfoNotification(qsTr("Playlist"),
                    qsTr("Added to “%1”").arg(page.targetTitle))
            pageStack.pop()
        }
    }

    Component.onCompleted: {
        rebuild()
        loadedTimer.start()
        if (tidalApi.loginTrue) tidalApi.getPersonalPlaylists()
    }
}
