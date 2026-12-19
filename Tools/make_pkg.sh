#!/bin/bash
# Construit un installateur macOS (.pkg, assistant « Installation » d'Apple) :
#   bash Tools/make_pkg.sh          -> build/Seven-Skies-Manager-<version>.pkg       (version complète)
#   bash Tools/make_pkg.sh --demo   -> build/Seven-Skies-Manager-<version>-demo.pkg  (version de démonstration)
# L'installateur copie uniquement l'application dans /Applications. Il n'exécute AUCUN script :
# la base de données et les réglages de l'utilisateur ne sont jamais touchés.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DEMO=0
case "${1:-}" in
  "") ;;
  --demo) DEMO=1 ;;
  *) echo "Usage : bash Tools/make_pkg.sh [--demo]"; exit 2 ;;
esac

if [[ $DEMO -eq 1 ]]; then
  ./build.sh --demo --universal --release
else
  ./build.sh --universal --release
fi

APP="build/Seven Skies Manager.app"
PLIST="$APP/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
IDENTIFIER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")"
if [[ $DEMO -eq 1 ]]; then
  SUFFIX="-demo"; EDITION="version de démonstration"
  EDITION_NOTE="Version de démonstration : toutes les fonctions sont disponibles pendant un nombre limité d'ouvertures. Au-delà, seule la création de nouvelles prestations est désactivée ; vos données restent consultables. Une clé de licence débloque l'application définitivement."
  CONCLUSION_NOTE="Pour débloquer la version complète : Paramètres > Licence, collez votre clé, puis « Activer la licence »."
else
  SUFFIX=""; EDITION="version complète"
  EDITION_NOTE="Version complète, sans limite d'utilisation."
  CONCLUSION_NOTE="Conseil : vos sauvegardes automatiques se trouvent dans le dossier « Sauvegardes », à côté de la base. Paramètres > Sauvegarde permet aussi d'en faire une à tout moment."
fi
PKG="build/Seven-Skies-Manager-${VERSION}${SUFFIX}.pkg"

WORK="$(mktemp -d)"
mkdir -p "$WORK/root" "$WORK/resources"
ditto "$APP" "$WORK/root/Seven Skies Manager.app"

# Composant : l'application, installée à l'emplacement prévu (non relogeable).
pkgbuild --analyze --root "$WORK/root" "$WORK/component.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$WORK/component.plist"
pkgbuild --root "$WORK/root" --component-plist "$WORK/component.plist" \
  --identifier "$IDENTIFIER" --version "$VERSION" --install-location /Applications \
  "$WORK/app.pkg" >/dev/null

# Pages de l'assistant (bienvenue, conditions d'utilisation, fin).
fill() {
  sed -e "s|__VERSION__|$VERSION|g" -e "s|__EDITION__|$EDITION|g" \
      -e "s|__EDITION_NOTE__|$EDITION_NOTE|g" -e "s|__CONCLUSION_NOTE__|$CONCLUSION_NOTE|g" "$1" > "$2"
}
fill Tools/installer/welcome.html "$WORK/resources/welcome.html"
fill Tools/installer/conclusion.html "$WORK/resources/conclusion.html"
cp Resources/LICENCE_FR.txt "$WORK/resources/LICENCE_FR.txt"

cat > "$WORK/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>Seven Skies Manager ${VERSION}</title>
    <options customize="never" require-scripts="false" hostArchitectures="x86_64,arm64"/>
    <domains enable_anywhere="false" enable_currentUserHome="false" enable_localSystem="true"/>
    <volume-check>
        <allowed-os-versions>
            <os-version min="12.0"/>
        </allowed-os-versions>
    </volume-check>
    <welcome file="welcome.html" mime-type="text/html"/>
    <license file="LICENCE_FR.txt" mime-type="text/plain"/>
    <conclusion file="conclusion.html" mime-type="text/html"/>
    <choices-outline>
        <line choice="default">
            <line choice="${IDENTIFIER}"/>
        </line>
    </choices-outline>
    <choice id="default"/>
    <choice id="${IDENTIFIER}" visible="false">
        <pkg-ref id="${IDENTIFIER}"/>
    </choice>
    <pkg-ref id="${IDENTIFIER}" version="${VERSION}" onConclusion="none">app.pkg</pkg-ref>
</installer-gui-script>
XML

rm -f "$PKG"
productbuild --distribution "$WORK/distribution.xml" --resources "$WORK/resources" \
  --package-path "$WORK" "$PKG" >/dev/null
echo "Installateur créé : $PKG ($(du -h "$PKG" | cut -f1))"
