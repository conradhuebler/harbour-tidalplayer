#!/bin/bash
# Claude Generated
# Unit test of the playlist merge (qml6, no phone and no network needed).
cd "$(dirname "$0")" || exit 1
export QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1
exec qml6 playlistmerge_test.qml 2>&1 | sed 's/^qml: //'
