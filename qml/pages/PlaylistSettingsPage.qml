// Claude Generated
// Everything about where a playlist lives and how it is kept in step.
import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    property string localName: ""
    property string playlistId: ""
    property string playlistTitle: ""
    property bool ownPlaylist: false
    property bool isPublic: false

    property var entry: null
    property bool uploadAuto: false          // wish for the upload below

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

    function refresh() {
        if (!onDevice && onTidal) {
            var known = playlistStorage.findByTidalId(playlistId)
            if (known !== "") localName = known
        }
        entry = onDevice ? playlistStorage.getEntry(localName) : null
        if (onDevice && entry === null) { localName = ""; if (!onTidal) { leave(); return } }
        if (entry) playlistId = entry.tidalId
    }

    function confirm(title, message, acceptText, action) {
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/ConfirmationDialog.qml"),
                                 { title: title, message: message, acceptText: acceptText })
        dlg.accepted.connect(action)
    }

    Component.onCompleted: {
        refresh()
    }

    Connections {
        target: playlistStorage
        onPlaylistEdited: page.refresh()
        onPlaylistDeleted: page.refresh()
        onPlaylistRenamed: {
            if (oldName !== page.localName) return
            if (page.playlistTitle === oldName) page.playlistTitle = newName
            page.localName = newName
            page.refresh()
        }
    }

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
            if (page.onDevice) { playlistStorage.unlinkPlaylist(page.localName); page.playlistId = ""; page.refresh() }
            else page.leave()
        }
    }

    readonly property int pendingChanges: entry ? playlistSync.pendingChanges(entry) : 0

    readonly property bool canDelete: onDevice || (onTidal && ownPlaylist)
    readonly property bool canRename: onDevice || ownPlaylist
    readonly property string stateText: linked ? qsTr("Synchronized with Tidal")
                                        : onTidal ? qsTr("On Tidal") : qsTr("On this device")

    // The rarely needed actions live in the pull-down menu, the page itself
    // shows where the playlist is and what keeps it in step. - Claude Generated
    function rename() {
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/PlaylistNameDialog.qml"),
                                 { dialogTitle: qsTr("Rename playlist"), initialName: page.playlistTitle,
                                   acceptLabel: qsTr("Rename"), checkDeviceNames: page.onDevice })
        dlg.accepted.connect(function() {
            var newName = dlg.name
            if (page.onDevice && !playlistStorage.renamePlaylist(page.localName, newName)) {
                applicationWindow.showInfoNotification(qsTr("Playlist"),
                    qsTr("There is already a playlist called “%1” on this device").arg(newName))
                return
            }
            if (page.onTidal && page.ownPlaylist) tidalApi.editPlaylist(page.playlistId, newName)
            page.playlistTitle = newName
        })
    }

    function stopSynchronizing() {
        confirm(qsTr("Stop synchronizing"),
            qsTr("“%1” stays on Tidal and on this device as two separate playlists. Changes are no longer copied.").arg(page.playlistTitle)
            + (page.pendingChanges > 0 ? " " + qsTr("%n change(s) on this device have not been sent to Tidal.", "", page.pendingChanges) : ""),
            qsTr("Stop"), function() { playlistStorage.unlinkPlaylist(page.localName) })
    }

    function deletePlaylist() {
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/DeletePlaylistDialog.qml"), {
            playlistTitle: page.playlistTitle, onDevice: page.onDevice,
            onTidal: page.onTidal && page.ownPlaylist, pending: page.pendingChanges })
        dlg.accepted.connect(function() {
            var scope = dlg.scope
            // the device side first: the page turns into the Tidal one, and is left when that is gone too
            if (scope === 0 || scope === 2) playlistManager.deleteSavedPlaylist(page.localName)
            if (scope === 1 || scope === 2) tidalApi.deletePlaylist(page.playlistId)
        })
    }

    SilicaFlickable {
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: minPlayerPanel.reservedBottom
        }
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Delete…")
                visible: page.canDelete
                onClicked: page.deletePlaylist()
            }
            MenuItem {
                text: qsTr("Stop synchronizing")
                visible: page.linked
                onClicked: page.stopSynchronizing()
            }
            MenuItem {
                text: qsTr("Rename…")
                visible: page.canRename
                onClicked: page.rename()
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: page.playlistTitle
                description: page.stateText
            }

            // ---- synchronized ---------------------------------------------------------------------------
            DetailItem {
                visible: page.linked && page.entry !== null
                label: qsTr("Last synchronized")
                value: page.entry && page.entry.syncedAt > 0
                       ? Format.formatDate(new Date(page.entry.syncedAt), Formatter.DurationElapsed)
                       : qsTr("not yet")
            }
            DetailItem {
                visible: page.linked && page.pendingChanges > 0
                label: qsTr("Waiting to be sent")
                value: qsTr("%n change(s)", "", page.pendingChanges)
            }

            Label {
                visible: page.linked
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("Tracks added on one side are added on the other, removed tracks are removed on both. The order from Tidal is kept; new tracks from this device go to the end.")
            }

            Button {
                visible: page.linked
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: playlistSync.busy ? qsTr("Synchronizing…") : qsTr("Synchronize now")
                icon.source: "image://theme/icon-m-sync"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: !playlistSync.busy && tidalApi.loginTrue
                onClicked: playlistSync.sync(page.localName)
            }

            TextSwitch {
                visible: page.linked
                text: qsTr("Check Tidal automatically")
                description: qsTr("At app start and every ten minutes while it is open. Your own changes are always sent at once. If more than half of the playlist would be removed, the app asks first.")
                checked: page.entry ? page.entry.autoSync : false
                automaticCheck: false
                onClicked: playlistStorage.setAutoSync(page.localName, !checked)
            }

            // ---- device only: put it on Tidal ----------------------------------------------------------
            Label {
                visible: page.onDevice && !page.onTidal
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("This playlist exists only on this device. Put it on Tidal to use it elsewhere.")
            }

            Button {
                visible: page.onDevice && !page.onTidal
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Synchronize with Tidal")
                icon.source: "image://theme/icon-m-sync"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: !playlistSync.busy && tidalApi.loginTrue
                onClicked: playlistSync.upload(page.localName, page.uploadAuto)
            }

            TextSwitch {
                visible: page.onDevice && !page.onTidal
                text: qsTr("Check Tidal automatically")
                description: qsTr("Keeps both copies in step: changes on either side are copied to the other.")
                checked: page.uploadAuto
                onClicked: page.uploadAuto = checked
            }

            Button {
                visible: page.onDevice && !page.onTidal
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Copy to Tidal once")
                icon.source: "image://theme/icon-m-cloud-upload"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: !playlistSync.busy && tidalApi.loginTrue && page.entry !== null
                onClicked: playlistSync.createRemote(page.playlistTitle, page.entry.tracks)
            }

            // ---- Tidal only: bring it to the device -------------------------------------------------------
            Label {
                visible: page.onTidal && !page.onDevice
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: page.ownPlaylist
                      ? qsTr("This playlist is on Tidal only. Bring it to this device to use it offline in the queue and edit it here.")
                      : qsTr("This playlist belongs to someone else. You can copy it to this device, but it cannot be kept in step.")
            }

            // only the user's own playlists can be written back, so only those can be synchronized
            Button {
                visible: page.onTidal && !page.onDevice && page.ownPlaylist
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Synchronize with this device")
                icon.source: "image://theme/icon-m-sync"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: !playlistSync.busy && tidalApi.loginTrue
                onClicked: playlistSync.download(page.playlistId, page.playlistTitle, true, page.uploadAuto)
            }

            TextSwitch {
                visible: page.onTidal && !page.onDevice && page.ownPlaylist
                text: qsTr("Check Tidal automatically")
                description: qsTr("Keeps both copies in step: changes on either side are copied to the other.")
                checked: page.uploadAuto
                onClicked: page.uploadAuto = checked
            }

            Button {
                visible: page.onTidal && !page.onDevice
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Copy to this device once")
                icon.source: "image://theme/icon-m-cloud-download"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                enabled: !playlistSync.busy && tidalApi.loginTrue
                onClicked: playlistSync.download(page.playlistId, page.playlistTitle, false, false)
            }

            // ---- visibility ---------------------------------------------------------------------------------
            TextSwitch {
                visible: page.onTidal && page.ownPlaylist
                text: qsTr("Public on Tidal")
                description: qsTr("Anyone with the link can see it")
                checked: page.isPublic
                automaticCheck: false
                onClicked: tidalApi.setPlaylistPublic(page.playlistId, !checked)
            }
        }

        VerticalScrollDecorator {}
    }
}
