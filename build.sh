#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Seven Skies Manager"
APP="$ROOT/build/$APP_NAME.app"
# Toutes les sources Swift : Sources/*.swift et Sources/Views/*.swift (compatible bash 3.2 de macOS).
SOURCES=( "$ROOT"/Sources/*.swift "$ROOT"/Sources/*/*.swift )

# Options (toutes facultatives ; sans option, le comportement est celui d'avant : Intel x86_64 seul).
UNIVERSAL=0
RELEASE=0
DEMO=0
usage() {
  echo "Utilisation : ./build.sh [--universal] [--release] [--demo]"
  echo "  --universal  binaire universel Intel x86_64 + Apple Silicon arm64 (macOS 12 minimum)"
  echo "  --release    compilation optimisée (-O)"
  echo "  --demo       version de démonstration (nombre d'utilisations limité, déblocage par clé de licence)"
}
for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    --release) RELEASE=1 ;;
    --demo) DEMO=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Option inconnue : $arg"; usage; exit 2 ;;
  esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Ce script doit être exécuté sur macOS."
  exit 1
fi
command -v swiftc >/dev/null || { echo "swiftc est introuvable. Installez les outils développeur Apple."; exit 1; }
for f in "${SOURCES[@]}"; do
  [[ -f "$f" ]] || { echo "Source introuvable : $f"; exit 1; }
done
echo "Sources compilées : ${#SOURCES[@]} fichiers"

# Repart d'un paquet propre : aucune ancienne ressource ne reste par erreur dans l'application.
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for asset in SevenSkiesLogo.jpeg SevenSkiesBandPhoto.png LICENCE_FR.txt; do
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
<key>CFBundleVersion</key><string>0.10.0</string>
<key>CFBundleShortVersionString</key><string>0.10.0</string>
<key>CFBundleExecutable</key><string>SevenSkiesManager</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

# Icône de l'application générée à partir du logo d'origine (le fichier source n'est jamais modifié).
if [[ -f "$ROOT/Resources/SevenSkiesLogo.jpeg" ]] && command -v sips >/dev/null && command -v iconutil >/dev/null; then
  ICONTMP="$(mktemp -d)"
  ICONSET="$ICONTMP/AppIcon.iconset"
  mkdir -p "$ICONSET"
  ICON_OK=1
  for size in 16 32 128 256 512; do
    double=$((size * 2))
    sips -s format png -z "$size" "$size" "$ROOT/Resources/SevenSkiesLogo.jpeg" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null 2>&1 || ICON_OK=0
    sips -s format png -z "$double" "$double" "$ROOT/Resources/SevenSkiesLogo.jpeg" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null 2>&1 || ICON_OK=0
  done
  if [[ "$ICON_OK" == "1" ]] && iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" >/dev/null
    echo "Icône de l'application générée depuis le logo."
  else
    echo "ATTENTION : génération de l'icône impossible ; l'application gardera l'icône générique."
  fi
  rm -rf "$ICONTMP"
fi

SWIFT_FLAGS=(-parse-as-library -framework SwiftUI -framework AppKit -lsqlite3)
if [[ "$RELEASE" == "1" ]]; then SWIFT_FLAGS+=(-O); fi
# Version de démonstration : active la limite d'utilisations (sans cette option, version complète sans limite).
if [[ "$DEMO" == "1" ]]; then SWIFT_FLAGS+=(-D SSM_DEMO); echo "Version de démonstration (SSM_DEMO)."; fi
BIN="$APP/Contents/MacOS/SevenSkiesManager"
if [[ "$UNIVERSAL" == "1" ]]; then
  ARCHTMP="$(mktemp -d)"
  for arch in x86_64 arm64; do
    echo "Compilation ${arch}..."
    swiftc "${SWIFT_FLAGS[@]}" -target "$arch-apple-macosx12.0" "${SOURCES[@]}" -o "$ARCHTMP/SevenSkiesManager-$arch"
  done
  lipo -create "$ARCHTMP/SevenSkiesManager-x86_64" "$ARCHTMP/SevenSkiesManager-arm64" -output "$BIN"
  rm -rf "$ARCHTMP"
else
  swiftc "${SWIFT_FLAGS[@]}" -target x86_64-apple-macosx12.0 "${SOURCES[@]}" -o "$BIN"
fi
echo "Architectures : $(lipo -archs "$BIN" 2>/dev/null || echo inconnues)"

# Signature ad hoc (pas d'identité Apple) : nécessaire sur Apple Silicon, sans effet négatif sur Intel.
if command -v codesign >/dev/null; then
  if codesign --force --deep --sign - "$APP" 2>/dev/null; then
    codesign --verify "$APP" && echo "Signature ad hoc vérifiée."
  else
    echo "ATTENTION : la signature ad hoc a échoué ; l'application reste utilisable sur ce Mac."
  fi
fi
echo "Application compilée : $APP"
