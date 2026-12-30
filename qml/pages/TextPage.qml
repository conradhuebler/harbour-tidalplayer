// Claude Generated
// A description text (artist biography, album review) in full width and a
// larger font; artist and album links keep working.
import QtQuick 2.0
import Sailfish.Silica 1.0
import "widgets"

Page {
    id: page
    allowedOrientations: Orientation.All

    property string heading: ""
    property string sourceText: ""

    SilicaFlickable {
        anchors {
            fill: parent
            rightMargin: miniPlayerPanel.reservedRight
            bottomMargin: miniPlayerPanel.reservedBottom
        }
        clip: true
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: page.heading
            }

            WimpText {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                sourceText: page.sourceText
                wrapMode: Text.WordWrap
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeMedium
            }
        }

        VerticalScrollDecorator {}
    }
}
