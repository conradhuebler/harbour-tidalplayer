#!/bin/bash
# Claude Generated
# Test of the local playlist storage (qml6 LocalStorage, no phone needed).
cd "$(dirname "$0")" || exit 1
export QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1
exec qml6 storage_test.qml 2>&1 | sed 's/^qml: //'
