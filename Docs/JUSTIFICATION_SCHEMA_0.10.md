# Évolutions du schéma SQLite — version 0.10.0

Toutes les évolutions de la 0.10 sont **additives**. Les nouvelles tables sont créées par `CREATE TABLE IF NOT EXISTS`. Aucune table ni colonne existante n'est modifiée, renommée ou supprimée, et aucune ligne existante n'est réécrite.

Une version antérieure (0.9.x) qui rouvre une base 0.10 ignore simplement ces tables.

| Table | Module | Rôle | Justification détaillée |
|---|---|---|---|
| `songs` | Répertoire musical | Fiches des morceaux (titre, interprète, style, tonalité ou maqam, tempo, durée, notes, archivage) | `JUSTIFICATION_SCHEMA_0.10_REPERTOIRE.md` |
| `event_setlist` | Répertoire musical | Programme ordonné d'une prestation (morceau, position, note) | `JUSTIFICATION_SCHEMA_0.10_REPERTOIRE.md` |
| `documents` | Documents | Registre numéroté des devis, reçus, contrats et récapitulatifs. Les numéros ne sont jamais réutilisés ; un document s'annule au lieu d'être supprimé | `JUSTIFICATION_SCHEMA_0.10_DOCUMENTS.md` |
| `app_meta` | Version démo | Paires clé/valeur internes. Utilisée pour le compteur d'utilisations de la démo, conservé aussi dans les réglages ; la plus grande des deux valeurs est retenue | ci-dessous |

## `app_meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)`

- **Raison d'être.** Le compteur d'utilisations de la version démo ne doit pas se remettre à zéro quand on efface les réglages de macOS. Le conserver aussi dans la base rend ce contournement inopérant.
- **Format générique (clé/valeur).** Il évite de créer une nouvelle table pour chaque futur paramètre interne.
- **Impact sur les données.** Aucune donnée métier n'y est stockée. Elle n'a aucune relation avec les autres tables, et la supprimer n'affecterait ni les prestations ni les paiements.

## Procédure de mise à jour

Les migrations s'exécutent au lancement, **après** la sauvegarde automatique quotidienne (dossier `Sauvegardes`, à côté de la base). En cas de problème, la base peut donc être restaurée à son état d'avant la migration.
