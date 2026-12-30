// Claude Generated
// Asks what to delete. For a playlist that is both on the device and on Tidal the user chooses
// where from; the other side stays (and, for a synchronized one, becomes a plain playlist).
import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    property string playlistTitle: ""
    property bool onDevice: false
    property bool onTidal: false         // on Tidal AND the user's own (deletable)
    property int pending: 0              // changes on the device not yet sent to Tidal

    // 0 this device, 1 Tidal, 2 both
    readonly property int scope: (onDevice && onTidal) ? scopeBox.currentIndex : (onTidal ? 1 : 0)

    allowedOrientations: Orientation.All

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
            spacing: Theme.paddingLarge

            DialogHeader {
                title: qsTr("Delete “%1”").arg(dialog.playlistTitle)
                acceptText: qsTr("Delete")
            }

            ComboBox {
                id: scopeBox
                visible: dialog.onDevice && dialog.onTidal
                width: parent.width
                label: qsTr("Delete from")
                menu: ContextMenu {
                    MenuItem { text: qsTr("This device (stays on Tidal)") }
                    MenuItem { text: qsTr("Tidal (stays on this device)") }
                    MenuItem { text: qsTr("Both") }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: {
                    var s
                    if (dialog.scope === 2)
                        s = qsTr("“%1” is deleted from this device and from your Tidal account. This cannot be undone.")
                    else if (dialog.scope === 1)
                        s = dialog.onDevice
                            ? qsTr("“%1” is deleted from your Tidal account. The copy on this device stays and is no longer synchronized. This cannot be undone.")
                            : qsTr("“%1” is deleted from your Tidal account. This cannot be undone.")
                    else
                        s = dialog.onTidal
                            ? qsTr("“%1” is deleted from this device. It stays on Tidal.")
                            : qsTr("“%1” is deleted from this device. This cannot be undone.")
                    s = s.arg(dialog.playlistTitle)
                    if (dialog.pending > 0 && dialog.scope !== 1)
                        s += " " + qsTr("%n change(s) not yet sent to Tidal are lost.", "", dialog.pending)
                    return s
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
