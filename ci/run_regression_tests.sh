#!/bin/bash
# Compile la couche données de l'application avec ci/RegressionTests.swift et l'exécute
# sur une base de DÉMONSTRATION neuve (jamais la base réelle), en deux processus successifs.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/ci-output"; mkdir -p "$OUT"
WORK="$(mktemp -d)"
# Le point d'entrée @main de l'application est retiré dans une COPIE temporaire : la source n'est pas modifiée.
sed 's/^@main$//' "$ROOT/Sources/SevenSkiesManager.swift" > "$WORK/App.swift"
[[ "$(grep -c '^@main$' "$WORK/App.swift" || true)" == "0" ]]
swiftc -parse-as-library -target "$(uname -m)-apple-macosx12.0" \
  -framework SwiftUI -framework AppKit -lsqlite3 \
  "$WORK/App.swift" "$ROOT/ci/RegressionTests.swift" -o "$WORK/regression-tests"
DB="$OUT/demo-tests-regression.sqlite"
rm -f "$DB"
echo "### Exécution 1 : scénario complet"
SEVEN_SKIES_DB_PATH="$DB" "$WORK/regression-tests" run
echo "### Exécution 2 : nouveau processus, vérification de la conservation des données"
SEVEN_SKIES_DB_PATH="$DB" "$WORK/regression-tests" verify
