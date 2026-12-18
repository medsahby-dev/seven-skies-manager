# Justification de l'évolution du schéma SQLite — version 0.9.2

## Ajout
Une seule table nouvelle, `remuneration_corrections`, et son index :

| Colonne | Type | Rôle |
|---|---|---|
| id | INTEGER PRIMARY KEY AUTOINCREMENT | identifiant |
| source | TEXT NOT NULL, `artist` ou `staff` | type de rémunération corrigée |
| source_id | INTEGER NOT NULL | ligne de `artist_fees` ou de `event_staff` |
| amount | REAL NOT NULL, différent de 0 | correction signée (négative pour retirer une somme saisie à tort) |
| note | TEXT NOT NULL | motif obligatoire |
| created_at | TEXT NOT NULL | date de la correction |

Création par `CREATE TABLE IF NOT EXISTS` à la fin de l'initialisation, comme les migrations existantes.

## Pourquoi
- Avant la 0.9.2, un versement saisi par erreur (par exemple 5000 au lieu de 500) restait définitif : aucun écran ne permettait de le corriger.
- Une contre-écriture négative dans `staff_payments` est impossible, car la table impose `CHECK(amount > 0)`. Modifier cette contrainte demanderait de reconstruire la table, ce qui est une migration risquée.
- Modifier ou supprimer le versement d'origine effacerait la trace de l'erreur. Or la passation exige la traçabilité et la possibilité de corriger sans perdre l'historique.

## Garanties
- Aucune table existante n'est modifiée, aucune ligne n'est supprimée ni réécrite par la migration.
- La correction est enregistrée en transaction avec la mise à jour de `paid_amount` et du statut : les deux, ou rien.
- Une correction qui rendrait le montant payé négatif est refusée ; le motif est obligatoire.
- Les historiques (module Rémunérations et historique du cachet) affichent les corrections à côté des versements.
- Invariant contrôlé par les tests : `paid_amount = somme des versements + somme des corrections`.
- Compatibilité : une ancienne version (0.9.0 ou 0.9.1) ouverte sur une base 0.9.2 ignore simplement cette table. Elle affiche le montant payé corrigé, mais pas la ligne de correction dans l'historique.
