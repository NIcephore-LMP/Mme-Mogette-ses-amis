#!/bin/bash
# Construit « Mme Mogette et ses amis.app » (Intel + Apple Silicon) et un .zip prêt à partager.
# Usage : ./scripts/build-app.sh            → dist/Mme Mogette et ses amis.app + dist/Mme Mogette et ses amis.zip
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Mme Mogette et ses amis"
BUNDLE_ID="app.mmemogette.desktop"
VERSION="${VERSION:-0.1.$(git rev-list --count HEAD 2>/dev/null || echo 0)}"
MIN_MACOS="11.0"
BUILD=build
DIST=dist
APP="$DIST/$APP_NAME.app"

mkdir -p "$BUILD" "$DIST"
SOURCES=(Sources/MmeMogette/*.swift)

# Contournement d'un bug des Command Line Tools d'Apple (module « SwiftBridging » défini deux fois) :
# on masque l'ancien fichier en double via une surcouche, sans rien modifier sur le système.
OVERLAY_FLAGS=()
STALE=/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
if [[ -f "$STALE" && -f "$(dirname "$STALE")/bridging.modulemap" ]]; then
  : > "$BUILD/empty.modulemap"
  cat > "$BUILD/overlay.yaml" <<YAML
{ "version": 0, "case-sensitive": "false", "roots": [ { "type": "file", "name": "$STALE", "external-contents": "$PWD/$BUILD/empty.modulemap" } ] }
YAML
  OVERLAY_FLAGS=(-vfsoverlay "$BUILD/overlay.yaml" -Xcc -ivfsoverlay -Xcc "$BUILD/overlay.yaml")
fi

compile() { # $1 = arch
  echo "→ Compilation $1…"
  swiftc -swift-version 5 -O ${OVERLAY_FLAGS[@]+"${OVERLAY_FLAGS[@]}"} \
    -target "$1-apple-macosx$MIN_MACOS" "${SOURCES[@]}" -o "$BUILD/MmeMogette-$1" \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks
}
compile arm64
if compile x86_64; then
  lipo -create "$BUILD/MmeMogette-arm64" "$BUILD/MmeMogette-x86_64" -output "$BUILD/MmeMogette"
else
  echo "⚠︎ Compilation Intel impossible : l'app ne tournera que sur les Mac Apple Silicon."
  cp "$BUILD/MmeMogette-arm64" "$BUILD/MmeMogette"
fi

echo "→ Assemblage de $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD/MmeMogette" "$APP/Contents/MacOS/MmeMogette"
[[ -d Resources/Sprites ]] && cp -R Resources/Sprites "$APP/Contents/Resources/"

# macOS 11 n'a pas la bibliothèque « Concurrency » de Swift (@MainActor, async) : on la joint à l'app.
# macOS 12 et plus utilisent celle du système.
CONCURRENCY="$(dirname "$(xcrun -f swiftc)")/../lib/swift-5.5/macosx/libswift_Concurrency.dylib"
[[ -f "$CONCURRENCY" ]] || { echo "✗ libswift_Concurrency.dylib introuvable : l'app ne s'ouvrirait pas sur macOS 11."; exit 1; }
mkdir -p "$APP/Contents/Frameworks"
cp "$CONCURRENCY" "$APP/Contents/Frameworks/"
cp Resources/AppIcon.icns Resources/MenuPaw.png "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>MmeMogette</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Signature « ad hoc » (gratuite). Pour éviter l'avertissement Gatekeeper chez les autres,
# il faudra une signature Developer ID + notarisation (compte Apple Developer, 99 €/an).
codesign --force --deep --sign - "$APP"

# Zip à envoyer : un dossier avec l'app et la notice d'installation.
SHARE="À envoyer"
STAGE="$BUILD/partage/$APP_NAME"
rm -rf "$BUILD/partage"; mkdir -p "$STAGE" "$SHARE"
ditto "$APP" "$STAGE/$APP_NAME.app"
cp "scripts/partage/Comment l'installer.html" "$STAGE/"
rm -f "$DIST/$APP_NAME.zip"
ditto -c -k --keepParent "$STAGE" "$DIST/$APP_NAME.zip"
cp "$DIST/$APP_NAME.zip" "$SHARE/$APP_NAME.zip.tmp" && mv "$SHARE/$APP_NAME.zip.tmp" "$SHARE/$APP_NAME.zip"
echo "$VERSION — $(date '+%d/%m/%Y %H:%M')" > "$SHARE/version.txt"
echo "✓ Prêt : $APP et « $SHARE/$APP_NAME.zip » (version $VERSION)"

# Version Windows (si l'outil .NET est installé).
./scripts/build-windows.sh || echo "⚠︎ Version Windows non construite"
