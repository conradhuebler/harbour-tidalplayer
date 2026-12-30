// Claude Generated
// Rich text with TIDAL's [wimpLink artistId="…"]…[/wimpLink] / albumId links
// turned into anchors that open the artist or album page. Shared by the
// artist biography and the album review.
import QtQuick 2.0
import Sailfish.Silica 1.0

Item {
    id: root

    property string sourceText: ""
    property alias color: label.color
    property alias font: label.font
    property alias wrapMode: label.wrapMode
    implicitHeight: label.implicitHeight
    height: implicitHeight

    function processWimpLinks(text) {
        if (!text) return ""
        var parts = text.split("[wimpLink")
        var result = parts[0]
        for (var i = 1; i < parts.length; i++) {
            var part = parts[i]
            try {
                if (part.indexOf('artistId="') >= 0) {
                    var idMatch = part.match(/artistId="(\d+)"/)
                    var textMatch = part.match(/](.*?)\[/)
                    if (idMatch && textMatch) {
                        result += '<a href="artist:' + idMatch[1] + '" style="color: ' + Theme.highlightColor + '">' + textMatch[1] + '</a>'
                        result += part.split("[/wimpLink]")[1] || ""
                    }
                } else if (part.indexOf('albumId="') >= 0) {
                    var albumIdMatch = part.match(/albumId="(\d+)"/)
                    var albumTextMatch = part.match(/](.*?)\[/)
                    if (albumIdMatch && albumTextMatch) {
                        result += '<a href="album:' + albumIdMatch[1] + '" style="color: ' + Theme.highlightColor + '">' + albumTextMatch[1] + '</a>'
                        result += part.split("[/wimpLink]")[1] || ""
                    }
                } else {
                    result += "[wimpLink" + part
                }
            } catch (e) {
                if (applicationWindow.settings && applicationWindow.settings.debugLevel >= 1)
                    console.log("Fehler beim Verarbeiten eines Links:", e)
                result += "[wimpLink" + part
            }
        }
        return result
    }

    signal tapped()

    function openLink(link) {
        var parts = link.split(":")
        if (parts.length === 2) {
            if (parts[0] === "artist") {
                pageStack.push(Qt.resolvedUrl("../ArtistPage.qml"),
                             { artistId: parseInt(parts[1]) })
            } else if (parts[0] === "album") {
                pageStack.push(Qt.resolvedUrl("../AlbumPage.qml"),
                             { albumId: parseInt(parts[1]) })
            }
        }
    }

    // A tap beside a link. A sibling below the label, not its child: in Qt 5.6
    // a child gets the press before its parent, whatever its z, and would
    // swallow the links.
    MouseArea {
        anchors.fill: parent
        onClicked: root.tapped()
    }

    Label {
        id: label
        width: parent.width
        textFormat: Text.RichText
        text: root.processWimpLinks(root.sourceText)
        onLinkActivated: root.openLink(link)
    }
}
