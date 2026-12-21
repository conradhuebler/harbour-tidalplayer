// Claude Generated
// Shared layout for a homescreen section: SectionHeader (with a search icon
// that toggles the filter), optional SearchField (with optional debounce), HorizontalList of
// items, and the LocalStorage cache plumbing.
//
// A section file just sets `title` + `cacheKey` and declares its own
// Connections {} for the backend signals it cares about — calling
// section.addItem(type, data) routes the item to the right list method
// and writes it to the cache.
import QtQuick 2.0
import Sailfish.Silica 1.0
import "../personalLists"
import "../widgets"

Column {
    id: section
    width: parent ? parent.width : 0
    spacing: Theme.paddingMedium

    property string title
    // Persistent LocalStorage cache key. Empty disables caching for this section.
    property string cacheKey: ""
    // Empty placeholder => no SearchField and no search icon in the header.
    property string filterPlaceholder: ""
    // 0 => filter updates synchronously on every keystroke. >0 => debounce.
    property int filterDebounceMs: 0

    readonly property alias list: theList
    readonly property bool hasFilter: filterPlaceholder !== ""

    // Default child slot - section files drop their Connections {} here.
    default property alias _content: extraContent.data

    // Header: tapping the title opens PlaylistsPage when the section asks for
    // it; the filter field is toggled by the search icon only.
    // - Claude Generated
    property bool opensPlaylists: false

    Item {
        width: parent.width
        height: sectionHeader.height

        SectionHeader {
            id: sectionHeader
            anchors {
                left: parent.left
                right: filterButton.visible ? filterButton.left : parent.right
            }
            text: section.title

            MouseArea {
                anchors.fill: parent
                enabled: section.opensPlaylists
                onClicked: pageStack.push(Qt.resolvedUrl("../PlaylistsPage.qml"))
            }
        }

        IconButton {
            id: filterButton
            anchors {
                right: parent.right
                rightMargin: Theme.horizontalPageMargin - Theme.paddingMedium
                verticalCenter: parent.verticalCenter
            }
            visible: section.hasFilter
            icon.source: "image://theme/icon-m-search"
            highlighted: filter.visible
            onClicked: {
                filter.visible = !filter.visible
                if (filter.visible) filter.forceActiveFocus()
                else filter.text = ""
            }
        }
    }

    SearchField {
        id: filter
        visible: false
        labelVisible: false
        anchors.margins: Theme.paddingMedium
        placeholderText: section.filterPlaceholder

        Timer {
            id: filterDebounce
            interval: Math.max(0, section.filterDebounceMs)
            repeat: false
            onTriggered: theList.filterText = filter.text
        }

        onTextChanged: {
            if (section.filterDebounceMs > 0) filterDebounce.restart()
            else theList.filterText = text
        }
    }

    // Presentation follows the setting: a row of covers, or the same model
    // turned into a cover flow. - Claude Generated
    readonly property bool coverFlow: applicationWindow.settings
                                      ? applicationWindow.settings.homeCoverFlow : false

    // A shelf may take a good chunk of the page, but never so much that a
    // landscape screen shows nothing else.
    //
    // Derived from Screen, not from pageStack.height: pageStack is 0 until the
    // window is laid out, so the shelf would be built at one height and resized
    // a frame later - every cover in it visibly jumps. Screen carries the
    // display's portrait dimensions and is correct from the first frame, which
    // is how Silica computes its own _screenWidth/_screenHeight. - Claude Generated
    readonly property real availableHeight: minPlayerPanel.landscape ? Screen.width : Screen.height
    readonly property real shelfHeight: Math.min(Theme.itemSizeLarge * 3,
                                                 Math.round(availableHeight * 0.42))

    HorizontalList {
        id: theList
        width: parent.width
        visible: !section.coverFlow
        height: section.coverFlow ? 0 : theList.tileHeight
    }

    // Loader, not just a hidden item: a PathView keeps its delegates alive
    // even when invisible, and every cover carries a layer.
    Loader {
        id: theFlow
        width: parent.width
        height: section.coverFlow ? section.shelfHeight : 0
        active: section.coverFlow
        visible: section.coverFlow
        clip: true
        sourceComponent: coverFlowComponent
    }

    Component {
        id: coverFlowComponent

        CoverFlow {
            model: theList.model
            titleRole: "title"
            imageRole: "image"
            onActivated: theList.openDetail(index)
        }
    }

    // Holds the Connections {} (and any other non-visual items) declared by
    // the section file — non-visual so it adds no layout.
    Item { id: extraContent; visible: false }

    // Append an item to the list and to the persistent cache. type ∈
    // {"album", "mix", "artist", "playlist", "track"}.
    function addItem(type, data) {
        if (type === "album")         theList.addAlbum(data)
        else if (type === "mix")      theList.addMix(data)
        else if (type === "artist")   theList.addArtist(data)
        else if (type === "playlist") theList.addPlaylist(data)
        else if (type === "track")    theList.addTrack(data)
        else {
            if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                console.log("HomeSection: unknown item type", type)
            return
        }
        if (cacheKey !== "" && applicationWindow.personalPage) {
            applicationWindow.personalPage.cacheItem(cacheKey, type, data)
        }
    }

    // Logout: drop what the shelf still shows. - Claude Generated
    Connections {
        target: applicationWindow.personalPage
        ignoreUnknownSignals: true
        onCacheCleared: theList.clearItems()
    }

    Component.onCompleted: {
        if (cacheKey !== "" && applicationWindow.personalPage) {
            applicationWindow.personalPage.loadSectionItems(cacheKey, theList)
        }
    }
}
