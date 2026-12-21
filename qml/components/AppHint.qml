// Claude Generated
// One interaction hint in Sailfish's own style: a short text at the screen edge
// and the finger gesture shown once on the screen (TouchInteractionHint /
// TapInteractionHint). Shown a few times, then never again; not at all when the
// system's hints are switched off (FirstTimeUseCounter does both). Settings ->
// "Show hints again" resets every counter (applicationWindow.hintsResetCounter).
import QtQuick 2.0
import Sailfish.Silica 1.0

Item {
    id: hint

    // dconf key of the counter, e.g. "/hints/home_pull"
    property string key
    property int limit: 3
    property string text
    // the gesture shown: Down + Pull for a pull-down menu, Left/Right/Up + Swipe, or a tap
    property int direction: TouchInteraction.Up
    property int interactionMode: TouchInteraction.Swipe
    property bool tap: false
    // text at the top instead of the bottom
    property bool invert: false
    // set by the page: only while it is the one the user looks at
    property bool trigger: true
    property alias gesture: touch
    // true once the counter is used up (a following hint may start then)
    readonly property bool done: counter.count > counter.limit

    readonly property bool wanted: counter.active && trigger
    anchors.fill: parent
    enabled: false      // never takes a touch

    FirstTimeUseCounter {
        id: counter
        limit: hint.limit
        key: hint.key
    }

    Connections {
        target: applicationWindow
        onHintsResetCounterChanged: counter.reset()
    }

    // a moment after the page is there, not while it is still sliding in
    Timer {
        id: startTimer
        interval: 1200
        running: hint.wanted
        onTriggered: hint.tap ? tapHint.start() : touch.start()
    }
    onWantedChanged: if (!wanted) { touch.stop(); tapHint.stop() }

    InteractionHintLabel {
        id: label
        invert: hint.invert
        anchors { bottom: hint.invert ? undefined : parent.bottom; top: hint.invert ? parent.top : undefined }
        text: hint.text
        opacity: (touch.running || tapHint.running) ? 1.0 : 0.0
        Behavior on opacity { FadeAnimation { duration: 400 } }
    }

    TouchInteractionHint {
        id: touch
        direction: hint.direction
        interactionMode: hint.interactionMode
        loops: 2
        onRunningChanged: if (!running && hint.wanted) counter.increase()
    }

    TapInteractionHint {
        id: tapHint
        anchors.centerIn: parent
        loops: 2
        taps: 2
        onRunningChanged: if (!running && hint.wanted) counter.increase()
    }
}
