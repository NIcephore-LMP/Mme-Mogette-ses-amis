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

## Installer
1. Télécharge **Mme.Mogette.et.ses.amis.zip** ci-dessous et double-clique dessus.
2. Glisse l'app dans **Applications**, puis double-clique dessus : macOS la bloque, clique sur **Terminé**.
3. **Réglages Système** → **Confidentialité et sécurité** → tout en bas, **Ouvrir quand même**, puis confirme.

C'est à faire une seule fois. Le guide illustré est aussi dans le zip (« Comment l'installer.html »).

![Guide d'installation illustré](https://raw.githubusercontent.com/NIcephore-LMP/Mme-Mogette-ses-amis/main/docs/installation.png)

<details><summary>Pour les habitués du Terminal</summary>

\`curl -fsSL https://raw.githubusercontent.com/NIcephore-LMP/Mme-Mogette-ses-amis/main/install.sh | bash\`
</details>

Mac sous macOS 13 ou plus récent (Apple Silicon ou Intel)."
  "$GH" release create "$TAG" "$ZIP" --target "$(git rev-parse HEAD)" --title "Mme Mogette et ses amis $VERSION" --notes "$NOTES" --latest
fi
echo "✓ Release $TAG : https://github.com/NIcephore-LMP/Mme-Mogette-ses-amis/releases/latest"
