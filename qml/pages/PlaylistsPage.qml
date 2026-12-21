// Claude Generated
//
// All the user's playlists in one list, grouped by where they live:
//   Synchronized with Tidal   on this device and on Tidal, kept in step
//   On Tidal                  only in the Tidal account
//   On this device            only on this phone
// A leading icon and a line of text say the same thing again on every row.
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    allowedOrientations: Orientation.All

    property var remoteOwn: []          // the user's own playlists on Tidal, as delivered
    property bool remoteLoaded: false

    readonly property string groupLinked: qsTr("Synchronized with Tidal")
    readonly property string groupTidal: qsTr("On Tidal")
    readonly property string groupDevice: qsTr("On this device")

    ListModel { id: playlistModel }

    function iconFor(kind) {
        return kind === "linked" ? "image://theme/icon-m-sync"
             : kind === "tidal" ? "image://theme/icon-m-cloud-download"
             : "image://theme/icon-m-device"
    }

    function subtitleFor(row) {
        var tracks = qsTr("%n track(s)", "", row.trackCount)
        if (row.kind !== "linked") return tracks
        if (row.pending > 0) return qsTr("%n change(s) waiting", "", row.pending) + " · " + tracks
        if (row.syncedAt <= 0) return qsTr("not synchronized yet") + " · " + tracks
        return tracks + " · " + qsTr("synchronized %1").arg(Format.formatDate(new Date(row.syncedAt), Formatter.DurationElapsed))
    }

    // what the primary action of a row is called, and does
    function primaryText(row) {
        return row.kind === "linked" ? qsTr("Synchronize now")
             : row.kind === "device" ? qsTr("Synchronize with Tidal…")
             : qsTr("Synchronize with this device")
    }
    function primaryAction(row) {
        if (row.kind === "linked") {
            playlistSync.sync(row.localName)
        } else if (row.kind === "device") {
            var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/ConfirmationDialog.qml"), {
                title: qsTr("Synchronize with Tidal"),
                message: qsTr("Creates “%1” in your Tidal account and keeps both in step: changes on either side are copied to the other.").arg(row.title),
                acceptText: qsTr("Synchronize") })
            dlg.accepted.connect(function() { playlistSync.upload(row.localName, false) })
        } else {
            playlistSync.download(row.playlistId, row.title, true, false)
        }
    }

    property bool hasLinked: false

    function rebuild() {
        var rows = []
        var linkedIds = {}
        var local = playlistStorage.listForUi()
        for (var i = 0; i < local.length; i++) {
            var e = local[i]
            var isLinked = e.tidalId !== ""
            if (isLinked) linkedIds[e.tidalId] = true
            rows.push({ kind: isLinked ? "linked" : "device",
                        group: isLinked ? groupLinked : groupDevice, order: isLinked ? 0 : 2,
                        title: e.name, localName: e.name, playlistId: e.tidalId,
                        trackCount: e.trackCount, syncedAt: e.syncedAt,
                        pending: playlistSync.pendingChanges(e), autoSync: e.autoSync, image: "" })
        }
        for (var j = 0; j < remoteOwn.length; j++) {
            var r = remoteOwn[j]
            if (linkedIds[r.playlistid]) continue
            rows.push({ kind: "tidal", group: groupTidal, order: 1,
                        title: r.title, localName: "", playlistId: r.playlistid,
                        trackCount: r.num_tracks || 0, syncedAt: 0, pending: 0, autoSync: false,
                        image: r.image || "" })
        }
        rows.sort(function(a, b) {
            if (a.order !== b.order) return a.order - b.order
            var x = a.title.toLowerCase(), y = b.title.toLowerCase()
            return x < y ? -1 : x > y ? 1 : 0
        })
        var anyLinked = false
        for (var q = 0; q < rows.length; q++) if (rows[q].kind === "linked") anyLinked = true
        hasLinked = anyLinked
        playlistModel.clear()
        for (var k = 0; k < rows.length; k++) playlistModel.append(rows[k])
    }

    Timer { id: rebuildTimer; interval: 150; onTriggered: page.rebuild() }

    function loadRemote() {
        if (!tidalApi.loginTrue) { remoteLoaded = true; return }
        remoteOwn = []
        tidalApi.getPersonalPlaylists()
    }

    function openRow(row) {
        pageStack.push(Qt.resolvedUrl("SavedPlaylistPage.qml"), {
            playlistId: row.playlistId, localName: row.localName,
            playlistTitle: row.title, playlistImage: row.image })
    }

    function playRow(row) {
        if (row.localName !== "") playlistManager.loadSavedPlaylist(row.localName)
        else playlistManager.replaceWithPlaylist(row.playlistId)
    }

    Component.onCompleted: {
        rebuild()
        loadRemote()
        loadedTimer.start()
    }
    Timer { id: loadedTimer; interval: 4000; onTriggered: page.remoteLoaded = true }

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
        onPlaylistCreated: page.loadRemote()
        onPlaylistDeleted: {
            page.remoteOwn = page.remoteOwn.filter(function(p) { return p.playlistid !== playlistId })
            rebuildTimer.restart()
        }
        onLoginTrueChanged: if (tidalApi.loginTrue) page.loadRemote()
    }

    Connections {
        target: playlistStorage
        onPlaylistsChanged: rebuildTimer.restart()
        onPlaylistEdited: rebuildTimer.restart()
    }

    Connections {
        target: playlistSync
        onFinished: rebuildTimer.restart()
        onFailed: rebuildTimer.restart()
    }

    SilicaListView {
        id: listView
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: minPlayerPanel.reservedBottom
        }
        model: playlistModel

        header: PageHeader {
            title: qsTr("Playlists")
            description: playlistSync.busy ? qsTr("Synchronizing “%1”…").arg(playlistSync.statusText) : ""
        }

        section.property: "group"
        section.criteria: ViewSection.FullString
        section.delegate: SectionHeader { text: section }

        PullDownMenu {
            MenuItem {
                text: qsTr("Synchronize all")
                visible: tidalApi.loginTrue && page.hasLinked
                enabled: !playlistSync.busy
                onClicked: playlistSync.syncAll(false)
            }
            MenuItem {
                text: qsTr("Save queue as playlist…")
                enabled: playlistManager.size > 0
                onClicked: {
                    var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/PlaylistNameDialog.qml"),
                                             { dialogTitle: qsTr("Save queue as playlist"), askLocation: true, acceptLabel: qsTr("Save") })
                    dlg.accepted.connect(function() {
                        if (dlg.location === 1) {
                            playlistSync.createRemote(dlg.name, playlistManager.playlist.slice())
                        } else if (playlistStorage.getEntry(dlg.name)) {
                            applicationWindow.showInfoNotification(qsTr("Playlist"),
                                qsTr("There is already a playlist called “%1” on this device").arg(dlg.name))
                        } else {
                            playlistManager.saveCurrentPlaylist(dlg.name)
                            if (dlg.location === 2) playlistSync.upload(dlg.name, true)
                        }
                    })
                }
            }
            MenuItem {
                text: qsTr("New playlist…")
                onClicked: {
                    var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/PlaylistNameDialog.qml"),
                                             { dialogTitle: qsTr("New playlist"), askLocation: true })
                    dlg.accepted.connect(function() { applicationWindow.createPlaylistFrom(dlg.name, dlg.location, [], 0) })
                }
            }
        }

        delegate: ListItem {
            id: item
            width: listView.width
            contentHeight: Theme.itemSizeMedium
            onClicked: page.openRow(model)

            Icon {
                id: kindIcon
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                source: page.iconFor(model.kind)
                color: Theme.primaryColor
                highlighted: item.highlighted
            }

            // the right edge: a warning while changes wait, a spinner while this one synchronizes
            Icon {
                id: waitingIcon
                visible: model.pending > 0 && !spinner.running
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                source: "image://theme/icon-s-warning"
                color: Theme.highlightColor
                highlighted: item.highlighted
            }
            BusyIndicator {
                id: spinner
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                size: BusyIndicatorSize.Small
                running: playlistSync.busy && playlistSync.statusText === model.localName && model.localName !== ""
            }

            Column {
                anchors {
                    left: kindIcon.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin + Theme.iconSizeSmall
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width
                    text: model.title
                    truncationMode: TruncationMode.Elide
                    color: item.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    width: parent.width
                    text: page.subtitleFor(model)
                    truncationMode: TruncationMode.Elide
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: item.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                }
            }

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Play")
                    onClicked: page.playRow(model)
                }
                MenuItem {
                    visible: tidalApi.loginTrue
                    enabled: !playlistSync.busy
                    text: page.primaryText(model)
                    onClicked: page.primaryAction(model)
                }
                MenuItem {
                    text: qsTr("Playlist settings…")
                    onClicked: pageStack.push(Qt.resolvedUrl("PlaylistSettingsPage.qml"), {
                        localName: model.localName, playlistId: model.playlistId, playlistTitle: model.title,
                        ownPlaylist: model.kind !== "device" })
                }
            }
        }

        footer: Label {
            visible: !tidalApi.loginTrue || !page.remoteLoaded
            x: Theme.horizontalPageMargin
            width: listView.width - 2 * x
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
            text: !tidalApi.loginTrue ? qsTr("Log in to see your playlists on Tidal")
                                      : qsTr("Loading playlists from Tidal…")
        }

        ViewPlaceholder {
            enabled: playlistModel.count === 0 && page.remoteLoaded
            text: qsTr("No playlists yet")
            hintText: qsTr("Pull down to create one or to save the queue")
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: playlistModel.count === 0 && !page.remoteLoaded
    }

    AppHint {
        key: "/hints/playlists_pull"
        direction: TouchInteraction.Down
        interactionMode: TouchInteraction.Pull
        invert: true
        text: qsTr("Pull down to create or synchronize playlists")
        trigger: page.status === PageStatus.Active
    }
}
