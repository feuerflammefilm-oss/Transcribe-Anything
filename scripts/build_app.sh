#!/usr/bin/env bash
# Baut "FuFF Transcribe.app" und "FuFF Schnittliste.app" (Apple Silicon).
# Läuft auf GitHub Actions (macOS mit Xcode 26).
set -euo pipefail

cd "$(dirname "$0")/.."
BUILD_DIR="build"
VERSION="${VERSION:-0.1.0}"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Swift-Code kompilieren"
swift build -c release --arch arm64
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

# package_app <App-Name> <Programm> <Info.plist> <Icon.png> <ZIP-Name>
package_app() {
  local APP_NAME="$1" EXE="$2" PLIST="$3" ICON="$4" ZIP="$5"
  local APP="$BUILD_DIR/$APP_NAME.app"
  echo "==> $APP_NAME zusammenbauen"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp "$BIN_DIR/$EXE" "$APP/Contents/MacOS/$EXE"
  # Ressourcen-Bundles der Bibliotheken (z. B. WhisperKit) mitkopieren
  if [ "$EXE" = "TranscribeAnything" ]; then
    find "$BIN_DIR" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$APP/Contents/Resources/" \;
  fi
  sed "s/__VERSION__/$VERSION/g" "$PLIST" > "$APP/Contents/Info.plist"

  local ICONSET="$BUILD_DIR/$EXE.iconset"
  mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$ICON" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$ICON" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

  codesign --force --deep --sign - "$APP"
  ditto -c -k --keepParent "$APP" "$BUILD_DIR/$ZIP"
  echo "Fertig: $BUILD_DIR/$ZIP"
}

package_app "FuFF Transcribe" TranscribeAnything Resources/Info.plist Resources/AppIcon.png FuFF-Transcribe.zip
package_app "FuFF Schnittliste" Schnittliste Resources/Schnittliste-Info.plist Resources/SchnittlisteIcon.png FuFF-Schnittliste.zip
