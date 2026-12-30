// Claude Generated
// Asks for the name of a Tidal playlist (new or renamed).
import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    property string dialogTitle: qsTr("New playlist")
    property string initialName: ""
    property string acceptLabel: qsTr("Create")      // "Create", "Save", "Rename"
    property bool checkDeviceNames: true            // a name must be free among the playlists on this device
    readonly property string name: nameField.text.trim()
    readonly property bool nameTaken: checkDeviceNames && location !== 1 && name.length > 0
                                      && name !== initialName && playlistStorage.getEntry(name) !== null

    // Ask where the playlist should live: 0 this device, 1 Tidal, 2 both (synchronized).
    // Without a login there is only the device.
    property bool askLocation: false
    readonly property bool choosesLocation: askLocation && tidalApi.loginTrue
    readonly property int location: choosesLocation ? locationBox.currentIndex : 0

    allowedOrientations: Orientation.All
    canAccept: name.length > 0 && !nameTaken

    SilicaFlickable {
        anchors {
            fill: parent
            rightMargin: miniPlayerPanel.reservedRight
            bottomMargin: miniPlayerPanel.reservedBottom
        }
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.dialogTitle
                acceptText: dialog.acceptLabel
            }

            TextField {
                id: nameField
                width: parent.width
                label: dialog.nameTaken ? qsTr("A playlist with this name already exists") : qsTr("Name")
                placeholderText: qsTr("Name")
                errorHighlight: dialog.nameTaken
                text: dialog.initialName
                EnterKey.enabled: dialog.canAccept
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: dialog.accept()
            }

            ComboBox {
                id: locationBox
                visible: dialog.choosesLocation
                width: parent.width
                label: qsTr("Keep it")
                currentIndex: 0
                menu: ContextMenu {
                    MenuItem { text: qsTr("On this device") }
                    MenuItem { text: qsTr("On Tidal") }
                    MenuItem { text: qsTr("On both, synchronized") }
                }
            }

            Label {
                visible: dialog.choosesLocation
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: locationBox.currentIndex === 0 ? qsTr("Stays on this phone. You can synchronize it with Tidal later.")
                      : locationBox.currentIndex === 1 ? qsTr("Created in your Tidal account, available on all your devices.")
                      : qsTr("Created on Tidal and kept on this phone. Changes are copied in both directions.")
            }
        }

        VerticalScrollDecorator {}
    }

    onStatusChanged: {
        if (status === PageStatus.Active)
            nameField.forceActiveFocus()
    }
}
