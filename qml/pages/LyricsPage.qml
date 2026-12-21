// Claude Generated
// Lyrics of the track that is playing. Tidal delivers plain text and, for many
// tracks, time-synced lines (LRC). Synced lines follow the playback position;
// the plain text is always available from the pull-down menu.
import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    allowedOrientations: Orientation.All

    // Without arguments the page follows the track that is playing. Given a
    // trackId (and title/artist) from a track menu it shows that track instead;
    // the synced lines then do not move because nothing is playing along.
    property string trackId: String(playlistManager.tidalId)
    property string titleText: mediaController.track_name
    property string artistText: mediaController.artist_name
    readonly property bool following: trackId === String(playlistManager.tidalId)

    property bool loading: true
    property bool unavailable: false
    property bool failed: false          // the request failed, as opposed to: there are no lyrics
    property string plainText: ""
    property bool rightToLeft: false
    property string provider: ""
    property var lines: []              // [{t: milliseconds, text: string}] sorted by t
    readonly property bool hasSynced: lines.length > 0
    property bool showSynced: following // timed view by default only while the track plays; the user can switch
    property int currentLine: -1

    // "[01:23.45] text" (also several stamps per line, ":" or "." before the fraction)
    function parseLrc(text) {
        var out = []
        var rows = String(text || "").split("\n")
        var stamp = /\[(\d+):(\d+)(?:[.:](\d+))?\]/g
        for (var r = 0; r < rows.length; r++) {
            var row = rows[r]
            var times = []
            var m
            stamp.lastIndex = 0
            while ((m = stamp.exec(row)) !== null) {
                var frac = m[3] ? parseInt((m[3] + "00").substring(0, 3), 10) : 0
                times.push((parseInt(m[1], 10) * 60 + parseInt(m[2], 10)) * 1000 + frac)
            }
            if (times.length === 0) continue          // header tags such as [ar:...]
            var txt = row.replace(/\[[^\]]*\]/g, "").trim()
            for (var k = 0; k < times.length; k++)
                out.push({ t: times[k], text: txt })
        }
        out.sort(function(a, b) { return a.t - b.t })
        return out
    }

    function reset() {
        loading = true
        unavailable = false
        failed = false
        plainText = ""
        lines = []
        currentLine = -1
        lineModel.clear()
    }

    function load() {
        reset()
        if (trackId === "" || trackId === "0") { loading = false; unavailable = true; return }
        tidalApi.getLyrics(trackId)
    }

    function lineForPosition(ms) {
        // last line whose time has come (a little early, so the eye is not late)
        var pos = ms + 250
        var i = Math.max(0, currentLine)
        if (i >= lines.length || lines[i].t > pos) i = 0
        while (i + 1 < lines.length && lines[i + 1].t <= pos) i++
        return lines[i].t <= pos ? i : -1
    }

    onTrackIdChanged: load()
    Component.onCompleted: load()

    ListModel { id: lineModel }

    Connections {
        target: tidalApi

        onLyricsLoaded: {
            if (String(lyrics_info.trackid) !== page.trackId) return
            page.plainText = lyrics_info.text || ""
            page.rightToLeft = !!lyrics_info.rightToLeft
            page.provider = lyrics_info.provider || ""
            page.lines = page.parseLrc(lyrics_info.subtitles)
            lineModel.clear()
            for (var i = 0; i < page.lines.length; i++)
                lineModel.append({ text: page.lines[i].text })
            page.loading = false
            page.unavailable = page.plainText === "" && page.lines.length === 0
        }

        onNoLyrics: {
            if (String(trackId) !== page.trackId) return
            page.loading = false
            page.unavailable = true
        }

        onLyricsFailed: {
            if (String(trackId) !== page.trackId) return
            page.loading = false
            page.unavailable = true
            page.failed = true
        }
    }

    // follows the playback position while the synced view is on screen
    Timer {
        interval: 250
        repeat: true
        running: page.status === PageStatus.Active && page.hasSynced && page.showSynced && page.following
        onTriggered: {
            var i = page.lineForPosition(mediaController.position)
            if (i !== page.currentLine) {
                page.currentLine = i
                if (i >= 0) syncedView.currentIndex = i
            }
        }
    }

    SilicaFlickable {
        id: plainView
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: minPlayerPanel.reservedBottom
        }
        visible: !page.loading && !page.unavailable && !(page.hasSynced && page.showSynced)
        contentHeight: plainColumn.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: qsTr("Follow the music")
                visible: page.hasSynced
                onClicked: page.showSynced = true
            }
        }

        Column {
            id: plainColumn
            width: parent.width

            PageHeader {
                title: page.titleText
                description: page.artistText
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.plainText
                wrapMode: Text.Wrap
                horizontalAlignment: page.rightToLeft ? Text.AlignRight : Text.AlignLeft
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
            }

            Item {
                width: parent.width
                height: page.provider !== "" ? providerLabel.height + Theme.paddingLarge : 0
                visible: page.provider !== ""

                Label {
                    id: providerLabel
                    x: Theme.horizontalPageMargin
                    y: Theme.paddingLarge
                    width: parent.width - 2 * x
                    text: qsTr("Lyrics: %1").arg(page.provider)
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }

        VerticalScrollDecorator {}
    }

    SilicaListView {
        id: syncedView
        anchors {
            fill: parent
            rightMargin: minPlayerPanel.reservedRight
            bottomMargin: minPlayerPanel.reservedBottom
        }
        visible: !page.loading && !page.unavailable && page.hasSynced && page.showSynced
        model: lineModel
        clip: true

        // keep the current line in the middle of the view, but let the user scroll
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: height / 2 - Theme.itemSizeSmall
        preferredHighlightEnd: height / 2 + Theme.itemSizeSmall
        highlightMoveDuration: 400

        header: PageHeader {
            title: page.titleText
            description: page.artistText
        }

        footer: Item {
            width: syncedView.width
            height: page.provider !== "" ? providerFooter.height + 2 * Theme.paddingLarge : 0
            visible: page.provider !== ""
            Label {
                id: providerFooter
                x: Theme.horizontalPageMargin
                y: Theme.paddingLarge
                width: parent.width - 2 * x
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Lyrics: %1").arg(page.provider)
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }
        }

        PullDownMenu {
            MenuItem {
                text: qsTr("Show full text")
                visible: page.plainText !== ""
                onClicked: page.showSynced = false
            }
        }

        delegate: Item {
            width: syncedView.width
            height: lineLabel.height + 2 * Theme.paddingSmall
            opacity: index === page.currentLine ? 1.0 : 0.7
            Behavior on opacity { FadeAnimation {} }

            Label {
                id: lineLabel
                x: Theme.horizontalPageMargin
                y: Theme.paddingSmall
                width: parent.width - 2 * x
                text: model.text === "" ? "♪" : model.text
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: index === page.currentLine ? Theme.fontSizeLarge : Theme.fontSizeMedium
                color: index === page.currentLine ? Theme.highlightColor : Theme.secondaryColor
            }
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading
    }

    // (a ViewPlaceholder needs a flickable parent, and both views are hidden here)
    Column {
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingMedium
        visible: page.unavailable

        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: page.failed ? qsTr("Could not load the lyrics") : qsTr("No lyrics for this track")
            font.pixelSize: Theme.fontSizeLarge
            color: Theme.highlightColor
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: page.failed ? qsTr("Check the connection and open this page again") : page.titleText
            wrapMode: Text.Wrap
            color: Theme.secondaryHighlightColor
            truncationMode: TruncationMode.Fade
        }
    }
}
