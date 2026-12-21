// Claude Generated
// Reset buttons, log level, the audio player read-out and the saved email
// addresses: everything that is not a user option lives here, reached by one
// entry at the end of Settings.
import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    ConfigurationValue {
        id: debugLevelConfig
        key: "/debugLevel"
        defaultValue: 0
    }

    // Dummy property to trigger status label updates
    property bool statusTrigger: false

    Timer {
        interval: 1000
        repeat: true
        running: tidalApi.loginTrue && page.status === PageStatus.Active
        onTriggered: page.statusTrigger = !page.statusTrigger
    }

    // Converts the audio status code into readable text
    function getStatusText(status) {
        switch (status) {
        case 0: return qsTr("Unknown")
        case 1: return qsTr("No media")
        case 2: return qsTr("Loading")
        case 3: return qsTr("Loaded")
        case 4: return qsTr("Buffering")
        case 5: return qsTr("Buffered")
        case 6: return qsTr("End of media")
        case 7: return qsTr("Invalid media")
        default: return qsTr("Status %1").arg(status)
        }
    }

    // One line per audio player: "Player 1: Buffered (ACTIVE) (12 s / 215 s)"
    function playerText(number) {
        var dummy = page.statusTrigger // re-evaluate every second
        try {
            var dual = applicationWindow.mediaController.dualAudioManager
            var player = number === 1 ? dual.audioPlayer1 : dual.audioPlayer2
            if (dual && player) {
                var active = (number === 1) === dual.player1Active
                var position = Math.floor(player.position / 1000)
                var duration = Math.floor(player.duration / 1000)
                var text = qsTr("Player %1: %2").arg(number).arg(getStatusText(player.status))
                if (active) text += " " + qsTr("(active)")
                if (duration > 0) text += " " + qsTr("(%1 s / %2 s)").arg(position).arg(duration)
                return text
            }
        } catch (e) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Troubleshooting: Error accessing player status:", e)
        }
        return qsTr("Player %1: not available").arg(number)
    }

    SilicaFlickable {
        anchors.fill: parent
        anchors.rightMargin: minPlayerPanel.reservedRight
        anchors.bottomMargin: minPlayerPanel.reservedBottom
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: qsTr("Troubleshooting")
            }

            SectionHeader {
                text: qsTr("Reset")
                visible: tidalApi.loginTrue
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Reconnect to Tidal")
                icon.source: "image://theme/icon-m-reload"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                visible: tidalApi.loginTrue
                onClicked: {
                    authManager.checkAndLogin()
                    tidalApi.reInit()
                    applicationWindow.showInfoNotification("", qsTr("Reconnecting to Tidal"))
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Starts a new session. Try this when nothing loads any more.")
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                visible: tidalApi.loginTrue
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Clear cache")
                icon.source: "image://theme/icon-m-clear"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                onClicked: {
                    cacheManager.clearCache()
                    if (applicationWindow.personalPage
                            && typeof applicationWindow.personalPage.clearCache === "function")
                        applicationWindow.personalPage.clearCache()
                    applicationWindow.showInfoNotification("", qsTr("Cache cleared"))
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Forgets the stored covers, titles and home screen lists. They are loaded again when needed.")
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Reset audio players")
                icon.source: "image://theme/icon-m-refresh"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                visible: tidalApi.loginTrue
                onClicked: {
                    if (applicationWindow.mediaController && applicationWindow.mediaController.dualAudioManager) {
                        applicationWindow.mediaController.dualAudioManager.resetPlayers()
                        applicationWindow.showInfoNotification("", qsTr("Audio players reset"))
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: qsTr("Stops playback and restarts both audio players. Try this when a track is stuck.")
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                wrapMode: Text.WordWrap
                visible: tidalApi.loginTrue
            }

            SectionHeader {
                text: qsTr("Logging")
            }

            ComboBox {
                id: logLevelCombo
                label: qsTr("Log level")
                description: qsTr("More detail makes the app slower. Only change this when asked to.")

                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("Off")
                        property int value: 0
                    }
                    MenuItem {
                        text: qsTr("Normal")
                        property int value: 1
                    }
                    MenuItem {
                        text: qsTr("Detailed")
                        property int value: 2
                    }
                    MenuItem {
                        text: qsTr("Everything")
                        property int value: 3
                    }
                }

                onCurrentItemChanged: {
                    if (currentItem && applicationWindow.settings.debugLevel !== currentItem.value) {
                        applicationWindow.settings.debugLevel = currentItem.value
                        debugLevelConfig.value = currentItem.value
                    }
                }

                Component.onCompleted: {
                    var saved = applicationWindow.settings.debugLevel || 0
                    currentIndex = Math.max(0, Math.min(3, saved))
                }
            }

            SectionHeader {
                text: qsTr("Audio players")
                visible: tidalApi.loginTrue
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: page.playerText(1)
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
                visible: tidalApi.loginTrue
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: page.playerText(2)
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
                visible: tidalApi.loginTrue
            }

            SectionHeader {
                text: qsTr("Saved email addresses")
                visible: applicationWindow.settings.getEmailHistory().length > 0
            }

            Repeater {
                model: applicationWindow.settings.getEmailHistory()
                delegate: ListItem {
                    width: column.width
                    contentHeight: Theme.itemSizeSmall

                    Label {
                        anchors {
                            left: parent.left
                            leftMargin: Theme.horizontalPageMargin
                            right: parent.right
                            rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        text: modelData
                        truncationMode: TruncationMode.Elide
                    }

                    menu: Component {
                        ContextMenu {
                            MenuItem {
                                text: qsTr("Remove")
                                onClicked: applicationWindow.settings.removeEmailFromHistory(modelData)
                            }
                        }
                    }
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Remove all addresses")
                preferredWidth: Theme.buttonWidthMedium
                icon.source: "image://theme/icon-m-delete"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                visible: applicationWindow.settings.getEmailHistory().length > 0
                onClicked: {
                    var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/ConfirmationDialog.qml"), {
                        title: qsTr("Remove all addresses"),
                        message: qsTr("Remove all saved email addresses?"),
                        acceptText: qsTr("Remove"),
                        cancelText: qsTr("Cancel")
                    })
                    if (dialog && dialog.accepted) {
                        dialog.accepted.connect(function() {
                            applicationWindow.settings.clearEmailHistory()
                        })
                    }
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
