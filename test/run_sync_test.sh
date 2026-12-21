#!/bin/bash
# Claude Generated
# Test of PlaylistSync against an in-memory Tidal (qml6, no phone and no network needed).
cd "$(dirname "$0")" || exit 1
export QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1
exec timeout 120 qml6 sync_test.qml 2>&1 | sed 's/^qml: //'
