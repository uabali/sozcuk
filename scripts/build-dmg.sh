#!/bin/bash
# Derler, imzalar ve dist/Sozcuk.dmg üretir. Erişilebilirlik izni imzaya bağlıdır:
# aynı kimlikle imzalanan yeni sürümde izin korunur.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

swift build -c release
BIN=$(swift build -c release --show-bin-path)
APP="$WORK/dmg/Sozcuk.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$WORK/AppIcon.iconset" dist
cp "$BIN/Sozcuk" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
# Sürüm etiketinden gelen numara; yerelde Info.plist'teki değer kalır.
if [ -n "${VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER:-1}" "$APP/Contents/Info.plist"
fi

swift scripts/icon.swift "$WORK/icon.png"
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon.png" --out "$WORK/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$WORK/icon.png" --out "$WORK/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

IDENTITY=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/[0-9]+\)/{print $2; exit}')}
[ -n "$IDENTITY" ] || { echo "İmza kimliği yok; geçici imza kullanılıyor (her derlemede izin yeniden istenir)."; IDENTITY=-; }
codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

ln -s /Applications "$WORK/dmg/Applications"
rm -f dist/Sozcuk.dmg
# hdiutil ara sıra geçici "Resource busy" hatası verir.
for attempt in 1 2 3 4; do
  hdiutil create -volname "Sözcük" -srcfolder "$WORK/dmg" -format UDZO -ov dist/Sozcuk.dmg >/dev/null && break
  [ "$attempt" -lt 4 ] || exit 1
  sleep 3
done
hdiutil verify dist/Sozcuk.dmg >/dev/null
echo "Hazır: dist/Sozcuk.dmg"
