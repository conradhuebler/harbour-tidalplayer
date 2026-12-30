import QtQuick 2.0
import Sailfish.Silica 1.0
import Sailfish.WebView 1.0
import Sailfish.WebEngine 1.0
import Sailfish.WebView.Popups 1.0

Dialog {
    id: accountSettings
    allowedOrientations: Orientation.All
    canAccept: false

    // After a successful login go back to the start page, not to Settings.
    // - Claude Generated
    acceptDestination: applicationWindow.mainPage
    acceptDestinationAction: PageStackAction.Pop

    // The Tidal address arrives from the backend a moment after the dialog opens.
    property bool urlReceived: false

    DialogHeader {
        id: dialogHeader
        width: parent.width - miniPlayerPanel.reservedRight
        title: qsTr("Log in to Tidal")
        acceptText: ""
        cancelText: qsTr("Cancel")
    }

    // Error banner for login failures
    Rectangle {
        id: errorBanner
        anchors.top: dialogHeader.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: miniPlayerPanel.reservedRight
        height: errorLabel.height + 2 * Theme.paddingLarge
        color: Theme.rgba(Theme.errorColor, 0.3)
        z: 100
        visible: false

        Label {
            id: errorLabel
            anchors.centerIn: parent
            width: parent.width - 2 * Theme.horizontalPageMargin
            text: qsTr("Login failed. Please try again.")
            color: Theme.primaryColor
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
        }

        Timer {
            id: errorTimer
            interval: 5000
            onTriggered: errorBanner.visible = false
        }
    }

    WebView {
        id: webView
        anchors {
            top: dialogHeader.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            rightMargin: miniPlayerPanel.reservedRight
            bottomMargin: miniPlayerPanel.reservedBottom
        }
        visible: accountSettings.urlReceived
        httpUserAgent: "Mozilla/5.0 (Mobile; rv:78.0) Gecko/78.0 Firefox/78.0"

        popupProvider: PopupProvider { }
    }

    BusyIndicator {
        anchors.centerIn: webView
        size: BusyIndicatorSize.Large
        running: !accountSettings.urlReceived
    }

    Label {
        anchors {
            horizontalCenter: webView.horizontalCenter
            top: webView.verticalCenter
            topMargin: Theme.itemSizeLarge
        }
        visible: !accountSettings.urlReceived
        text: qsTr("Opening the Tidal login…")
        color: Theme.secondaryHighlightColor
    }

    Connections {
        target: tidalApi
        onAuthUrl: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 2)
                console.log("OAuth: login address received")
            accountSettings.urlReceived = true
            webView.url = "https://" + url
        }

        onLoginSuccess: {
            accountSettings.canAccept = true
            // TidalApi has already logged in; a second checkAndLogin() here
            // used to start a second login.
            accountSettings.accept()
        }

        onLoginFailed: {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("OAuth: Login failed")
            errorBanner.visible = true
            errorTimer.start()
        }
    }

    Component.onCompleted: {
        tidalApi.getOAuth()
    }
}
