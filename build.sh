#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Seven Skies Manager"
APP="$ROOT/build/$APP_NAME.app"
SOURCE="$ROOT/Sources/SevenSkiesManager.swift"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Ce script doit être exécuté sur macOS."
  exit 1
fi
command -v swiftc >/dev/null || { echo "swiftc est introuvable. Installez les outils développeur Apple."; exit 1; }
[[ -f "$SOURCE" ]] || { echo "Source introuvable : $SOURCE"; exit 1; }

# Repart d'un paquet propre : aucune ancienne ressource ne reste par erreur dans l'application.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for asset in SevenSkiesLogo.jpeg SevenSkiesBandPhoto.png; do
  if [[ -f "$ROOT/Resources/$asset" ]]; then
    cp "$ROOT/Resources/$asset" "$APP/Contents/Resources/$asset"
  fi
done
if [[ ! -f "$ROOT/Resources/SevenSkiesLogo.jpeg" ]]; then
  echo "ATTENTION : Resources/SevenSkiesLogo.jpeg est absent. L'application sera compilée SANS logo."
  echo "            Placez le logo d'origine dans le dossier Resources puis relancez ./build.sh."
fi
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Seven Skies Manager</string>
<key>CFBundleDisplayName</key><string>Seven Skies Manager</string>
<key>CFBundleIdentifier</key><string>com.sevenskies.manager</string>
<key>CFBundleVersion</key><string>0.9.2</string>
<key>CFBundleShortVersionString</key><string>0.9.2</string>
<key>CFBundleExecutable</key><string>SevenSkiesManager</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
swiftc -parse-as-library -target x86_64-apple-macosx12.0 \
  -framework SwiftUI -framework AppKit -lsqlite3 \
  "$SOURCE" -o "$APP/Contents/MacOS/SevenSkiesManager"
echo "Application compilée : $APP"
