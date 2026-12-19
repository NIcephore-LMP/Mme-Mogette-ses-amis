#!/bin/bash
# Publie le zip de « À envoyer » comme Release GitHub (vX.Y.Z), pour le lien …/releases/latest.
# Usage : ./scripts/publier-release.sh   (après ./scripts/build-app.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
GH="$(command -v gh || echo "$HOME/.local/bin/gh")"
ZIP="À envoyer/Mme Mogette et ses amis.zip"
VERSION="$(cut -d' ' -f1 "À envoyer/version.txt")"
TAG="v$VERSION"
"$GH" auth status >/dev/null 2>&1 || { echo "gh non connecté : lancer « gh auth login »"; exit 1; }
if "$GH" release view "$TAG" >/dev/null 2>&1; then
  "$GH" release upload "$TAG" "$ZIP" --clobber
else
  NOTES="$(git log -1 --format=%s)

## Installer (le plus simple)
Ouvre l'app **Terminal** (⌘ + Espace, tape « Terminal »), colle cette ligne et appuie sur Entrée :
\`\`\`
curl -fsSL https://raw.githubusercontent.com/NIcephore-LMP/Mme-Mogette-ses-amis/main/install.sh | bash
\`\`\`
L'app est téléchargée, installée dans Applications et ouverte, sans blocage de sécurité.

## Ou à la main
Télécharge **Mme.Mogette.et.ses.amis.zip** ci-dessous et décompresse-le. Si macOS dit que l'app ne peut pas être ouverte :
Réglages Système → Confidentialité et sécurité → tout en bas, **Ouvrir quand même**.

Mac sous macOS 13 ou plus récent (Apple Silicon ou Intel)."
  "$GH" release create "$TAG" "$ZIP" --target "$(git rev-parse HEAD)" --title "Mme Mogette et ses amis $VERSION" --notes "$NOTES" --latest
fi
echo "✓ Release $TAG : https://github.com/NIcephore-LMP/Mme-Mogette-ses-amis/releases/latest"
