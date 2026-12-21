// Claude Generated
// Shares of the sources of "Keep playing": one slider per source, always adding
// up to 100 %. Moving one slider takes from (or gives to) the others in
// proportion; the result is saved with "Save".
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components/continueweights.js" as CW
import "../components/"

Dialog {
    id: dialog
    allowedOrientations: Orientation.All

    property var shares: CW.parse(applicationWindow.settings.autoContinueWeights)

    ContinueNames { id: names }

    onAccepted: {
        var text = CW.serialize(shares)
        applicationWindow.settings.autoContinueWeights = text
        // the page keeps the persistent copy in step through the main window
        authManager.updateSettings()
    }

    SilicaFlickable {
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: minPlayerPanel.reservedBottom
        }
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                acceptText: qsTr("Save")
                title: qsTr("Sources and shares")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("How often each source is used when the queue is continued. The shares always add up to 100 %: moving one takes from the others.")
            }

            Repeater {
                model: CW.KEYS
                delegate: Slider {
                    id: slider
                    width: column.width
                    minimumValue: 0
                    maximumValue: 100
                    stepSize: 1
                    label: names.label(modelData)
                    valueText: Math.round(value) + " %"

                    // follows the shares, except while the finger is on it
                    Binding {
                        target: slider
                        property: "value"
                        value: dialog.shares[modelData]
                        when: !slider.down
                    }
                    onDownChanged: if (!down) dialog.shares = CW.setShare(dialog.shares, modelData, value)
                    onValueChanged: if (down) dialog.shares = CW.setShare(dialog.shares, modelData, value)
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: {
                    var keys = CW.active(dialog.shares), out = []
                    for (var i = 0; i < keys.length; ++i) out.push(names.hint(keys[i]))
                    return out.join("\n")
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                preferredWidth: Theme.buttonWidthMedium
                text: qsTr("Equal shares")
                icon.source: "image://theme/icon-m-refresh"
                icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                onClicked: dialog.shares = CW.evenly()
            }
        }

        VerticalScrollDecorator {}
    }
}
