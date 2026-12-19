#!/bin/bash
# Installe « Mme Mogette et ses amis » depuis la dernière Release GitHub, puis l'ouvre.
# Usage : curl -fsSL https://raw.githubusercontent.com/NIcephore-LMP/Mme-Mogette-ses-amis/main/install.sh | bash
set -euo pipefail
APP="Mme Mogette et ses amis.app"
URL="https://github.com/NIcephore-LMP/Mme-Mogette-ses-amis/releases/latest/download/Mme.Mogette.et.ses.amis.zip"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

echo "→ Téléchargement…"
curl -fsSL "$URL" -o "$TMP/app.zip"
ditto -x -k "$TMP/app.zip" "$TMP/x"
SRC="$(find "$TMP/x" -maxdepth 2 -name "$APP" | head -1)"
[[ -n "$SRC" ]] || { echo "✗ App introuvable dans le zip"; exit 1; }

DEST=/Applications
[[ -w "$DEST" ]] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
osascript -e 'quit app "Mme Mogette et ses amis"' >/dev/null 2>&1 || true
rm -rf "$DEST/$APP"
ditto "$SRC" "$DEST/$APP"
xattr -dr com.apple.quarantine "$DEST/$APP" 2>/dev/null || true

echo "✓ Installée dans $DEST — ouverture…"
open "$DEST/$APP"
echo "La patte apparaît dans la barre de menus, en haut de l'écran."
