# Mme Mogette et ses amis 🐈‍⬛

Compagnon de bureau pour macOS et Windows : Mme Mogette, chatte écaille de tortue en pixel art, se promène sur le Dock,
s'étire, fait la sieste en boule, court après une pelote, se met debout sur ses pattes arrière et se roule sur le dos.
Un clic sur elle = une caresse (cœur). Tout se pilote depuis sa petite icône dans la barre des menus.

## Télécharger l'app

👉 **https://github.com/NIcephore-LMP/Mme-Mogette-ses-amis/releases/latest** : télécharge le zip, double-clique dessus,
range l'app dans Applications, puis suis le guide ci-dessous (à faire une seule fois).

![Guide d'installation illustré](docs/installation.png)

Pour les habitués du Terminal : `curl -fsSL https://raw.githubusercontent.com/NIcephore-LMP/Mme-Mogette-ses-amis/main/install.sh | bash`

### Sur Windows (10 ou 11)

Sur la même page, télécharge **Mme.Mogette.et.ses.amis.Windows.zip**, clic droit › **Extraire tout**, puis double-clique sur
**Mme Mogette et ses amis.exe**. Si Windows affiche « Windows a protégé votre ordinateur » : **Informations complémentaires** ›
**Exécuter quand même**. Le chat se promène sur la barre des tâches, sa patte est près de l'horloge.

## Messagerie

Menu de la patte › **Messagerie** (coupée par défaut) : des messages entre utilisateurs, en bulles au-dessus du chat (double-clic sur le chat pour écrire), gardés 7 jours, protégé par un code d'accès
(à demander à Antoine). Le serveur est dans `serveur/` : deux fonctions Netlify (`/api/messages` et l'effacement planifié) et Netlify Blobs.
Projet Netlify : mme-mogette (https://mme-mogette.netlify.app), variable d'environnement `CODE_ACCES`.

## Construire et partager

```bash
./scripts/build-app.sh
```

Produit `dist/Mme Mogette et ses amis.app` (Intel + Apple Silicon, macOS 11 ou plus) et `dist/Mme Mogette et ses amis.zip` à envoyer.
Pas besoin d'Xcode : les Command Line Tools suffisent (`xcode-select --install`).

La version Windows (`windows/`, C# pour .NET Framework 4.8, déjà présent sur Windows 10 et 11) est construite au passage
si le SDK .NET est installé dans `~/.dotnet` : `./scripts/build-windows.sh` exporte les images des chats et la police pixel
depuis l'app Mac, compile l'exe et prépare `À envoyer/Mme Mogette et ses amis (Windows).zip`.

**Première ouverture chez quelqu'un d'autre** : l'app n'est pas encore signée par un compte Apple Developer,
donc macOS affiche « développeur non identifié ». Clic droit sur l'app → Ouvrir → Ouvrir
(ou Réglages Système → Confidentialité et sécurité → « Ouvrir quand même »).

## Taille d'écran

La taille du chat est calculée à partir de la hauteur du Dock, en multiple entier de pixels pour rester net :
même rendu sur un MacBook 13" que sur un 27". Menu Taille : Petit / Normal / Grand.
Si le Dock est masqué ou sur le côté, le chat se promène sur le bas de l'écran.
L'option « Rester sur la largeur du Dock » (autorisation Accessibilité) l'empêche de sortir du Dock.

## Sprites

La planche de Mme Mogette dans `Resources/Sprites/` est la référence graphique de tous les compagnons. Pour ajouter un chat, associer une apparence à son entrée dans `Companion`. La palette, les yeux et les proportions du visage s’appliquent aux mêmes pixels de référence avant l’animation. Les repères des poses, les mimiques et le rythme des appuis sont communs.
Pour les remplacer par des PNG dessinés à la main : `sit_0.png`, `walk_0.png`… `walk_3.png`, `run_*`, `stretch_*`,
`sleep_*`, `rear_*`, `back_*` dans `Resources/Sprites/` (intégrés à l'app) ou
`~/Library/Application Support/MmeMogette/Sprites/` (sans recompiler). Chat tourné vers la droite.

Planche de contrôle : `"dist/Mme Mogette et ses amis.app/Contents/MacOS/MmeMogette" --export-sprites /un/dossier`
