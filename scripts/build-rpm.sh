#!/bin/bash
# Claude Generated
# Build the noarch RPM on a plain Linux host, without the Sailfish SDK.
# Nothing in this app is compiled, so the package is only a file tree:
#   qml/, python/ (own + vendored libraries), .desktop file, icon.
# Needs: qmake (Qt5), rpmbuild (Arch/Manjaro: package rpm-tools).
# Usage: scripts/build-rpm.sh [outdir]      default outdir: ./rpm-out
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$SRC/rpm-out}" && cd "${1:-$SRC/rpm-out}" && pwd)"
NAME=harbour-tidalplayer
SPEC="$SRC/rpm/$NAME.spec"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/stage"
SHARE="$STAGE/usr/share/$NAME"

command -v qmake >/dev/null || { echo "qmake fehlt" >&2; exit 1; }
command -v rpmbuild >/dev/null || { echo "rpmbuild fehlt (Manjaro: sudo pacman -S rpm-tools)" >&2; exit 1; }

# 1. Shadow build: qmake's COPIES/INSTALLS rules vendor the python libraries.
#    The (empty) app has no main(), so a dummy binary keeps make from linking.
mkdir "$WORK/b"
( cd "$WORK/b"
  qmake "$SRC/$NAME.pro" >/dev/null
  make -k >/dev/null 2>&1 || true          # runs the COPIES rules, the link step fails
  for f in python/six.py python/typing_extensions.py; do
    [ -f "$f" ] || { echo "fehlt nach qmake-Copies: $f" >&2; exit 1; }
  done
  : > "$NAME"
  make -o "$NAME" install INSTALL_ROOT="$STAGE" >/dev/null )

# 2. What sailfishapp_qml would install, and what the spec's %install adds.
mkdir -p "$SHARE/python" "$STAGE/usr/share/applications"
cp -r "$SRC/qml" "$SHARE/"
find "$SHARE/qml" -name __pycache__ -prune -exec rm -rf {} +
cp "$SRC/$NAME.desktop" "$STAGE/usr/share/applications/"
for d in "$SRC"/icons/*x*; do
  mkdir -p "$STAGE/usr/share/icons/hicolor/$(basename "$d")/apps"
  cp "$d/$NAME.png" "$STAGE/usr/share/icons/hicolor/$(basename "$d")/apps/"
done
cp -r "$WORK/b/python/." "$SHARE/python/"
rm -rf "$SHARE/share" "$SHARE/bin" "$STAGE/usr/bin"
find "$STAGE" -name __pycache__ -prune -exec rm -rf {} +

# 3. Spec for this staged tree: header, description and %files of the real spec.
VERSION=$(awk '/^Version:/{print $2}' "$SPEC")
RELEASE=$(awk '/^Release:/{print $2}' "$SPEC")
{
  sed -n '/^Name:/,/^%prep/p' "$SPEC" | sed '/^%prep/d;/^Source/d;/^BuildRequires/d;/^%{?qtc_builddir/d'
  echo "AutoReqProv: no"
  echo "%define __os_install_post %{nil}"
  echo "%define debug_package %{nil}"
  echo "%install"
  echo "mkdir -p %{buildroot}"
  echo "cp -a $STAGE/. %{buildroot}/"
  sed -n '/^%files/,$p' "$SPEC"
} > "$WORK/$NAME.spec"

# Sailfish ships an old rpm: gzip payload, no zstd.
rpmbuild -bb "$WORK/$NAME.spec" \
  --define "_topdir $WORK/top" \
  --define "_rpmdir $OUT" \
  --define "_binary_payload w9.gzdio" \
  --define "_build_id_links none" >/dev/null

ls -l "$OUT"/noarch/$NAME-$VERSION-$RELEASE.noarch.rpm
