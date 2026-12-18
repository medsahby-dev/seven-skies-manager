#!/bin/bash
# Test de lancement sur des bases de DÉMONSTRATION uniquement (jamais la base réelle).
# 1) base « ancienne » (schéma d'avant les migrations, avec données) -> migrations + conservation des données
# 2) base vide -> création complète du schéma
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/build/Seven Skies Manager.app/Contents/MacOS/SevenSkiesManager"
OUT="$ROOT/ci-output"; mkdir -p "$OUT"
LEGACY="$OUT/demo-ancienne-base.sqlite"; FRESH="$OUT/demo-base-vide.sqlite"
rm -f "$LEGACY" "$FRESH"
FAIL=0
ok()  { echo "  OK   $1"; }
ko()  { echo "  ÉCHEC $1"; FAIL=1; }

echo "== Création d'une base de démonstration au schéma ancien (avant migrations)"
sqlite3 "$LEGACY" <<'SQL'
CREATE TABLE artists (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, role TEXT DEFAULT '', phone TEXT DEFAULT '', cachet REAL DEFAULT 0, created_at TEXT DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE clients (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT DEFAULT '', email TEXT DEFAULT '', notes TEXT DEFAULT '', created_at TEXT DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE events (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, event_date TEXT NOT NULL, venue TEXT DEFAULT '', client_id INTEGER, total_amount REAL DEFAULT 0, deposit REAL DEFAULT 0, status TEXT DEFAULT 'pending', FOREIGN KEY(client_id) REFERENCES clients(id));
CREATE TABLE event_staff (id INTEGER PRIMARY KEY AUTOINCREMENT, event_id INTEGER NOT NULL, staff_member_id INTEGER, staff_name TEXT NOT NULL, role TEXT DEFAULT '', staff_type TEXT NOT NULL, agreed_fee REAL NOT NULL DEFAULT 0, payment_status TEXT NOT NULL DEFAULT 'pending');
CREATE TABLE artist_fees (id INTEGER PRIMARY KEY AUTOINCREMENT, event_id INTEGER NOT NULL, artist_id INTEGER NOT NULL, artist_name TEXT NOT NULL, default_fee REAL NOT NULL DEFAULT 0, agreed_fee REAL NOT NULL DEFAULT 0, payment_status TEXT NOT NULL DEFAULT 'pending');
INSERT INTO clients(name, phone) VALUES ('Famille Démo', '20000000');
INSERT INTO artists(name, role, cachet) VALUES ('Artiste Démo A', 'Chant', 300), ('Artiste Démo B', 'Darbouka', 200);
INSERT INTO events(title, event_date, venue, client_id, total_amount, deposit, status) VALUES ('Mariage démo', '2026-06-14', 'Salle Démo', 1, 3000, 500, 'confirmed');
INSERT INTO artist_fees(event_id, artist_id, artist_name, default_fee, agreed_fee) VALUES (1, 1, 'Artiste Démo A', 300, 350);
INSERT INTO event_staff(event_id, staff_name, role, staff_type, agreed_fee) VALUES (1, 'Technicien Démo', 'Son', 'occasional', 150);
SQL
count() { sqlite3 "$1" "SELECT COUNT(*) FROM $2"; }
BEFORE="$(for t in artists clients events artist_fees event_staff; do echo "$t=$(count "$LEGACY" $t)"; done)"
echo "$BEFORE"

launch() { # $1 = base, $2 = nom de capture
  SEVEN_SKIES_DB_PATH="$1" "$BIN" > "$OUT/$2.log" 2>&1 &
  local pid=$!
  sleep 12
  if kill -0 $pid 2>/dev/null; then ok "l'application tourne toujours après 12 s ($2)"; else ko "l'application s'est arrêtée ($2) — voir $2.log"; fi
  screencapture -x "$OUT/$2.png" 2>/dev/null || echo "  (capture d'écran indisponible sur ce runner)"
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
}

echo "== Lancement sur la base ancienne"
launch "$LEGACY" lancement-base-ancienne
has_col() { sqlite3 "$1" "SELECT COUNT(*) FROM pragma_table_info('$2') WHERE name='$3'"; }
for spec in artist_fees:paid_amount event_staff:paid_amount events:start_time events:end_time events:venue_address; do
  t=${spec%%:*}; c=${spec##*:}
  [[ "$(has_col "$LEGACY" $t $c)" == "1" ]] && ok "migration : $t.$c ajoutée" || ko "migration : $t.$c absente"
done
for t in staff_payments artist_payments artist_fee_changes event_refunds staff_members suppliers equipment_rentals event_expenses; do
  [[ "$(sqlite3 "$LEGACY" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='$t'")" == "1" ]] && ok "table $t présente" || ko "table $t absente"
done
AFTER="$(for t in artists clients events artist_fees event_staff; do echo "$t=$(count "$LEGACY" $t)"; done)"
[[ "$BEFORE" == "$AFTER" ]] && ok "aucune ligne perdue ni ajoutée" || { ko "nombre de lignes modifié"; echo "$AFTER"; }
[[ "$(sqlite3 "$LEGACY" "SELECT title||'|'||deposit||'|'||status FROM events WHERE id=1")" == "Mariage démo|500.0|confirmed" ]] && ok "prestation d'origine intacte" || ko "prestation d'origine modifiée"
[[ "$(sqlite3 "$LEGACY" "SELECT agreed_fee||'|'||paid_amount FROM artist_fees WHERE id=1")" == "350.0|0.0" ]] && ok "cachet d'origine intact, payé initialisé à 0" || ko "cachet d'origine modifié"
[[ "$(sqlite3 "$LEGACY" "PRAGMA integrity_check")" == "ok" ]] && ok "intégrité SQLite" || ko "intégrité SQLite"

echo "== Relance sur la même base (migrations rejouées sans effet)"
launch "$LEGACY" relance-base-ancienne
AFTER2="$(for t in artists clients events artist_fees event_staff; do echo "$t=$(count "$LEGACY" $t)"; done)"
[[ "$BEFORE" == "$AFTER2" ]] && ok "données conservées après fermeture et réouverture" || ko "données modifiées à la relance"

echo "== Lancement sur une base vide"
launch "$FRESH" lancement-base-vide
[[ "$(sqlite3 "$FRESH" "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")" -ge 13 ]] && ok "schéma complet créé (13 tables)" || ko "schéma incomplet"

sqlite3 "$LEGACY" .schema > "$OUT/schema-apres-migration.sql"

echo "== Sauvegarde automatique (lot 7)"
BACKUPS=( "$OUT"/Sauvegardes/seven-skies-????-??-??_??????.sqlite )
if [[ -f "${BACKUPS[0]}" ]]; then
  ok "sauvegarde automatique créée au lancement : $(basename "${BACKUPS[0]}")"
  [[ "${#BACKUPS[@]}" == "1" ]] && ok "une seule sauvegarde pour la journée malgré la relance" || ko "${#BACKUPS[@]} sauvegardes pour la même journée"
  [[ "$(sqlite3 "${BACKUPS[0]}" "PRAGMA integrity_check")" == "ok" ]] && ok "sauvegarde intègre" || ko "sauvegarde corrompue"
  # La sauvegarde est faite AVANT les migrations : elle conserve le schéma et les données d'origine.
  [[ "$(sqlite3 "${BACKUPS[0]}" "SELECT title||'|'||deposit FROM events WHERE id=1")" == "Mariage démo|500.0" ]] && ok "sauvegarde = données d'origine" || ko "contenu de la sauvegarde inattendu"
  [[ "$(sqlite3 "${BACKUPS[0]}" "SELECT COUNT(*) FROM pragma_table_info('events') WHERE name='start_time'")" == "0" ]] && ok "sauvegarde prise avant les migrations (schéma ancien conservé)" || ko "sauvegarde prise après les migrations"
else
  ko "aucune sauvegarde automatique dans $OUT/Sauvegardes"
fi
exit $FAIL
