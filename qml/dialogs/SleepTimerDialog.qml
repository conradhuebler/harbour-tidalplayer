// Claude Generated
// Sleep timer: one slider for the duration, four presets, what happens at the
// end. While a timer runs, the remaining time stands on top with +5 / +15 min
// and Cancel. It starts with what was chosen last time.
import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: sleepTimerDialog
    allowedOrientations: Orientation.All

    readonly property bool running: applicationWindow.remainingSeconds > 0
    readonly property var actions: ["fade", "stop", "close"]
    property int selectedMinutes: Math.max(5, Math.min(120, parseInt(applicationWindow.lastSleepMinutes, 10) || 30))
    property string selectedAction: actions.indexOf(String(applicationWindow.lastSleepAction)) >= 0
                                    ? String(applicationWindow.lastSleepAction) : "fade"

    canAccept: selectedMinutes > 0

    onAccepted: {
        if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
            console.log("Starting sleep timer:", selectedMinutes, "minutes, action:", selectedAction)
        applicationWindow.startSleepTimer(selectedMinutes, selectedAction)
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
            spacing: Theme.paddingLarge

            DialogHeader {
                title: qsTr("Sleep timer")
                acceptText: sleepTimerDialog.running ? qsTr("Restart") : qsTr("Start")
            }

            // ---- running: the time left, and what can be done about it ----
            Column {
                visible: sleepTimerDialog.running
                width: parent.width
                spacing: Theme.paddingSmall

                Label {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Theme.fontSizeHuge
                    color: Theme.highlightColor
                    text: Format.formatDuration(applicationWindow.remainingSeconds, Formatter.DurationShort)
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * x
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    color: Theme.secondaryColor
                    text: applicationWindow.sleepActionText(applicationWindow.timerAction)
                }

                Item { width: 1; height: Theme.paddingMedium }

                ButtonLayout {
                    Button {
                        text: qsTr("5 min")
                        preferredWidth: Theme.buttonWidthExtraSmall
                        icon.source: "image://theme/icon-m-add"
                        icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                        onClicked: applicationWindow.extendSleepTimer(5)
                    }
                    Button {
                        text: qsTr("15 min")
                        preferredWidth: Theme.buttonWidthExtraSmall
                        icon.source: "image://theme/icon-m-add"
                        icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                        onClicked: applicationWindow.extendSleepTimer(15)
                    }
                    Button {
                        text: qsTr("Cancel")
                        preferredWidth: Theme.buttonWidthExtraSmall
                        icon.source: "image://theme/icon-m-cancel"
                        icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                        onClicked: applicationWindow.cancelSleepTimer()
                    }
                }

                SectionHeader { text: qsTr("Restart with") }
            }

            // ---- the choice ----
            Slider {
                id: durationSlider
                width: parent.width
                label: qsTr("Duration")
                minimumValue: 5
                maximumValue: 120
                stepSize: 5
                valueText: applicationWindow.formatTimerDuration(value)
                value: sleepTimerDialog.selectedMinutes
                onDownChanged: if (!down) sleepTimerDialog.selectedMinutes = Math.round(value)
                onValueChanged: if (down) sleepTimerDialog.selectedMinutes = Math.round(value)
            }

            // Silica's ButtonLayout puts the buttons side by side when they fit
            // and wraps them when not, all of one width.
            ButtonLayout {
                Repeater {
                    model: [15, 30, 60, 90]
                    delegate: Button {
                        text: modelData
                        preferredWidth: Theme.buttonWidthTiny
                        highlighted: sleepTimerDialog.selectedMinutes === modelData
                        onClicked: sleepTimerDialog.selectedMinutes = modelData
                    }
                }
            }

            ComboBox {
                id: actionBox
                width: parent.width
                label: qsTr("When the time is up")
                currentIndex: Math.max(0, sleepTimerDialog.actions.indexOf(sleepTimerDialog.selectedAction))
                menu: ContextMenu {
                    MenuItem { text: qsTr("Fade out and pause") }
                    MenuItem { text: qsTr("Stop playback") }
                    MenuItem { text: qsTr("Close the app") }
                }
                onCurrentIndexChanged: sleepTimerDialog.selectedAction = sleepTimerDialog.actions[currentIndex]
            }
        }

        VerticalScrollDecorator {}
    }
}
