#!/bin/bash
# Construit la version Windows (un .exe pour Windows 10 et 11) et son zip à partager.
# Les images des chats et la police pixel sont exportées depuis l'app Mac : lancer ./scripts/build-app.sh avant.
# Usage : ./scripts/build-windows.sh
set -euo pipefail
cd "$(dirname "$0")/.."
export DOTNET_ROOT="${DOTNET_ROOT:-$HOME/.dotnet}"
export PATH="$DOTNET_ROOT:$PATH"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
command -v dotnet >/dev/null || { echo "dotnet absent : version Windows non construite."; exit 0; }

APP_NAME="Mme Mogette et ses amis"
MAC_BIN="dist/$APP_NAME.app/Contents/MacOS/MmeMogette"
VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "dist/$APP_NAME.app/Contents/Info.plist")"

echo "→ Export des images et de la police pour Windows"
"$MAC_BIN" --export-windows "$PWD/windows/Ressources" >/dev/null
cp Resources/MenuPaw.png windows/MenuPaw.png

echo "→ Compilation Windows (version $VERSION)"
rm -rf build/windows
dotnet build windows/MmeMogette.csproj -c Release -nologo -v q -p:Version="$VERSION" -o build/windows/bin

SHARE="À envoyer"
STAGE="build/windows/partage/$APP_NAME"
mkdir -p "$STAGE" "$SHARE"
cp "build/windows/bin/$APP_NAME.exe" "$STAGE/"
cp "scripts/partage/Comment l'installer (Windows).html" "$STAGE/"
ZIP="$SHARE/$APP_NAME (Windows).zip"
rm -f "$ZIP.tmp"
(cd "build/windows/partage" && zip -qr -X "../windows.zip" "$APP_NAME")
mv "build/windows/windows.zip" "$ZIP"
echo "✓ Prêt : « $ZIP »"
