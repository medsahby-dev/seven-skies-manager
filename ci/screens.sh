#!/bin/bash
# Captures de chaque écran principal, sur une COPIE de la base de démonstration remplie par les tests de régression.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/build/Seven Skies Manager.app/Contents/MacOS/SevenSkiesManager"
OUT="$ROOT/ci-output"; mkdir -p "$OUT/ecrans"
SRC="$OUT/demo-tests-regression.sqlite"
[[ -f "$SRC" ]] || { echo "Base de démonstration absente : captures ignorées."; exit 0; }
for section in dashboard agenda bookings clients artists music finances remunerations documents settings; do
  COPY="$OUT/ecrans/base-$section.sqlite"
  cp "$SRC" "$COPY"
  SEVEN_SKIES_DB_PATH="$COPY" SEVEN_SKIES_INITIAL_SECTION="$section" "$BIN" > /dev/null 2>&1 &
  pid=$!
  sleep 7
  screencapture -x "$OUT/ecrans/ecran-$section.png" 2>/dev/null || echo "capture impossible : $section"
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
  rm -rf "$COPY" "$OUT/ecrans/Sauvegardes"
done
ls "$OUT/ecrans"
