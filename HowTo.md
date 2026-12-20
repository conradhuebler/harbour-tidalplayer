# Build and run

The app is QML and JavaScript only (no Python since 0.4.0, no submodules, nothing to compile).

## Package without the Sailfish SDK
```bash
scripts/build-rpm.sh          # needs rpmbuild (Manjaro/Arch: rpm-tools)
```
Result: `rpm-out/noarch/harbour-tidalplayer-<version>-1.noarch.rpm`. Install it on the device with
`devel-su rpm -U --force <file>` (or `pkcon install-local`).

## With the Sailfish SDK
Open `harbour-tidalplayer.pro` in Qt Creator, or `rpmbuild --define "_topdir $(pwd)/rpm" -ba rpm/harbour-tidalplayer.spec`.

## Seeing the log on a device
Qt messages go to the journal on Sailfish. To see them in an ssh session:
```bash
export QT_LOGGING_TO_CONSOLE=1 XDG_RUNTIME_DIR=/run/user/100000 WAYLAND_DISPLAY=../../display/wayland-0
sailfish-qml harbour-tidalplayer
```
Settings → debug level 2 prints timings; it also stores startup milestones in dconf (`dconf read /startupTimings`).

## Testing the Tidal client
`qml/rest/` is shared with the desktop player (`qml-tidalplayer`), where `test/run_rest_test.sh`
runs a live test against the real TIDAL API (read-only; `--write` also edits a temporary playlist).
Keep the two copies of `TidalRest.js` and `TidalBackendRest.qml` identical.
