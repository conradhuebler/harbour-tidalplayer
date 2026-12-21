import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: sleepTimerDialog
    
    property int selectedMinutes: 0
    property string selectedAction: "pause"
    
    canAccept: selectedMinutes > 0
    
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height
        
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge
            
            DialogHeader {
                title: qsTr("Sleep timer")
                acceptText: qsTr("Start")
                cancelText: qsTr("Cancel")
            }

            // Running timer: status and cancel button come first. - Claude Generated
            Column {
                width: parent.width
                spacing: Theme.paddingMedium
                visible: applicationWindow.remainingMinutes > 0

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    color: Theme.highlightColor
                    text: {
                        var left = formatDuration(applicationWindow.remainingMinutes)
                        switch (applicationWindow.timerAction) {
                        case "stop": return qsTr("Sleep timer: %1 left · will stop playback").arg(left)
                        case "fade": return qsTr("Sleep timer: %1 left · will fade out and pause").arg(left)
                        case "close": return qsTr("Sleep timer: %1 left · will close the app").arg(left)
                        default: return qsTr("Sleep timer: %1 left · will pause playback").arg(left)
                        }
                    }
                }

                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Cancel timer")
                    icon.source: "image://theme/icon-m-cancel"
                    icon.sourceSize: Qt.size(Theme.iconSizeSmall, Theme.iconSizeSmall)
                    preferredWidth: Theme.buttonWidthMedium
                    onClicked: {
                        applicationWindow.cancelSleepTimer()
                        pageStack.pop()
                    }
                }
            }

            SectionHeader {
                text: qsTr("Quick presets")
            }

            Flow {
                anchors {
                    left: parent.left
                    right: parent.right
                    margins: Theme.horizontalPageMargin
                }
                spacing: Theme.paddingMedium

                Repeater {
                    model: [5, 15, 30, 45, 60, 120]

                    Button {
                        preferredWidth: Theme.buttonWidthExtraSmall
                        text: formatDuration(modelData)
                        color: selectedMinutes === modelData ? Theme.highlightColor : Theme.primaryColor
                        onClicked: {
                            selectedMinutes = modelData
                            updateTimeDisplay()
                        }
                    }
                }
            }

            SectionHeader {
                text: qsTr("Custom time")
            }
            
            // Custom time picker
            TimePicker {
                id: timePicker
                anchors {
                    left: parent.left
                    right: parent.right
                    margins: Theme.horizontalPageMargin
                }
                hour: 0
                minute: selectedMinutes % 60
                hourMode: DateTime.TwentyFourHours
                
                onTimeChanged: {
                    selectedMinutes = hour * 60 + minute
                    updateTimeDisplay()
                }
            }
            
            // Display selected time
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Selected: %1").arg(formatDuration(selectedMinutes))
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
                visible: selectedMinutes > 0
            }
            
            SectionHeader {
                text: qsTr("Action")
            }
            
            // Action selection
            ComboBox {
                anchors {
                    left: parent.left
                    right: parent.right
                    margins: Theme.horizontalPageMargin
                }
                label: qsTr("When timer expires")
                
                menu: ContextMenu {
                    MenuItem { 
                        text: qsTr("Pause playback")
                        property string value: "pause"
                    }
                    MenuItem { 
                        text: qsTr("Stop playback")
                        property string value: "stop"
                    }
                    MenuItem { 
                        text: qsTr("Fade out and pause")
                        property string value: "fade"
                    }
                    MenuItem { 
                        text: qsTr("Close application")
                        property string value: "close"
                    }
                }
                
                currentIndex: {
                    switch (selectedAction) {
                        case "pause": return 0
                        case "stop": return 1
                        case "fade": return 2
                        case "close": return 3
                        default: return 0
                    }
                }
                
                onCurrentItemChanged: {
                    if (currentItem) {
                        selectedAction = currentItem.value
                    }
                }
            }
        }
    }

    // Update time picker when preset is selected
    function updateTimeDisplay() {
        if (selectedMinutes > 0) {
            timePicker.hour = Math.floor(selectedMinutes / 60)
            timePicker.minute = selectedMinutes % 60
        }
    }
    
    // Format duration for display
    function formatDuration(minutes) {
        if (minutes < 60) {
            return qsTr("%1 min").arg(minutes)
        } else {
            var hours = Math.floor(minutes / 60)
            var mins = minutes % 60
            if (mins === 0) {
                return qsTr("%1 h").arg(hours)
            } else {
                return qsTr("%1 h %2 min").arg(hours).arg(mins)
            }
        }
    }
    
    onAccepted: {
        if (selectedMinutes > 0) {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("Starting sleep timer:", selectedMinutes, "minutes, action:", selectedAction)
            applicationWindow.startSleepTimer(selectedMinutes, selectedAction)
        }
    }
}
