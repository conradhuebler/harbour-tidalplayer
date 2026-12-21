// Claude Generated
// Names and one-line explanations of the "Keep playing" sources.
import QtQuick 2.0

QtObject {
    function label(key) {
        switch (key) {
        case "radio":       return qsTr("Similar tracks")
        case "similar":     return qsTr("Similar artists")
        case "albums":      return qsTr("More albums")
        case "stations":    return qsTr("Stations")
        case "playlists":   return qsTr("My playlists")
        case "suggestions": return qsTr("Suggestions")
        }
        return key
    }

    function hint(key) {
        switch (key) {
        case "radio":       return qsTr("Tidal's track radio for the last track")
        case "similar":     return qsTr("Top tracks of an artist like the one playing")
        case "albums":      return qsTr("Another album by the same artist")
        case "stations":    return qsTr("One of your radio stations")
        case "playlists":   return qsTr("A random playlist of yours")
        case "suggestions": return qsTr("Something from the suggestions on your Tidal home")
        }
        return ""
    }
}
