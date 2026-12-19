#!/bin/bash
# Construit l'installateur de la VERSION DE DÉMONSTRATION : build/Seven-Skies-Manager-<version>-demo.dmg
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
./build.sh --demo --universal --release
APP="build/Seven Skies Manager.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="build/Seven-Skies-Manager-${VERSION}-demo.dmg"
STAGE="$(mktemp -d)/Seven Skies Manager"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Seven Skies Manager.app"
ln -s /Applications "$STAGE/Applications"
cp Resources/LICENCE_FR.txt "$STAGE/LICENCE_FR.txt"
cat > "$STAGE/LISEZMOI.txt" <<'TXT'
SEVEN SKIES MANAGER — VERSION DE DÉMONSTRATION

Installation
1. Faites glisser « Seven Skies Manager » sur le dossier « Applications ».
2. Première ouverture : dans Applications, faites un clic droit (ou Ctrl + clic) sur l'application, choisissez « Ouvrir », puis confirmez « Ouvrir ».
   Cette étape est nécessaire une seule fois, car l'application n'est pas encore notarisée par Apple.

Version de démonstration
- Toutes les fonctions sont disponibles pendant un nombre limité d'ouvertures.
- Au-delà, seule la création de nouvelles prestations est désactivée : vos données restent consultables, modifiables et exportables.
- Pour débloquer définitivement : Paramètres > Licence, collez votre clé, puis « Activer la licence ».

Compatibilité : macOS 12 Monterey ou plus récent, Mac Intel ou Apple Silicon.
TXT
rm -f "$DMG"
hdiutil create -volname "Seven Skies Manager" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
hdiutil verify "$DMG"
echo "DMG créé : $DMG ($(du -h "$DMG" | cut -f1))"
