# Évolution du schéma — Formations types (version 0.11)

**Résumé :** deux tables **additives**, créées par `CREATE TABLE IF NOT EXISTS` dans `migrateEnsembles()` (`Sources/Database+Ensembles.swift`), elle-même appelée par `runModuleMigrations()`. Aucune table ni colonne existante n'est modifiée, renommée ou supprimée, et aucune ligne existante n'est réécrite.

## Tables

| Table | Rôle |
|---|---|
| `ensembles(id, name UNIQUE COLLATE NOCASE, notes, archived, created_at)` | Une formation type, par exemple « Formation mariage complète ». Le nom est unique, sans tenir compte de la casse |
| `ensemble_members(id, ensemble_id → ensembles ON DELETE CASCADE, artist_id → artists, role_note, default_fee ≥ 0, position, UNIQUE(ensemble_id, artist_id))` | La composition : quels artistes, dans quel ordre, avec quel rôle et quel cachet dans cette formation |

Un index `idx_ensemble_members_ensemble(ensemble_id, position)` accélère l'affichage ordonné.

## Pourquoi des tables séparées

- **La formation est un modèle, pas une prestation.** L'affecter crée des lignes ordinaires dans `artist_fees`, exactement comme une affectation manuelle. Les paiements, l'historique, les trop-perçus, les charges et les rémunérations fonctionnent donc sans aucune modification.
- **Supprimer une formation ne supprime que le modèle et sa composition.** Aucun cachet déjà affecté n'est touché.
- **Il n'existe aucune référence vers ces tables** depuis les tables existantes. Une version antérieure (0.10 ou moins) ignore simplement ces tables.

## Affectation

`assignEnsemble(eventID:members:)` travaille en **une seule transaction** :
1. les artistes déjà affectés à la prestation sont ignorés et signalés ;
2. le conflit d'horaire de chaque artiste est vérifié avec la même règle que l'affectation manuelle (`validateArtistSchedule`, rendue interne pour être réutilisée) ;
3. au moindre conflit, **rien n'est inséré**, et les artistes concernés sont listés pour être décochés.

## Sauvegarde

Comme les autres migrations, celle-ci s'exécute au démarrage, après la sauvegarde automatique quotidienne.
