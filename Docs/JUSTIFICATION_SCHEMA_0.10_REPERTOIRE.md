# Justification de l'évolution du schéma — Répertoire musical (0.10)

## Besoin
Le module « Répertoire musical » était un écran vide. Il doit enregistrer les morceaux de la troupe et le programme musical de chaque prestation. Aucune table existante ne peut accueillir ces informations.

## Changement : deux tables NOUVELLES, rien d'autre
- `songs` : titre (obligatoire), interprète, style, tonalité ou maqam, tempo (facultatif), durée en secondes, notes, indicateur d'archivage, date de création.
- `event_setlist` : programme d'une prestation (prestation, morceau, position, note).
  - Si une prestation est supprimée, son programme l'est aussi (`ON DELETE CASCADE`). L'application ne supprime aujourd'hui aucune prestation.
- Index ajoutés : titre des morceaux, programme par prestation et position, morceau.

Création par `CREATE TABLE IF NOT EXISTS` / `CREATE INDEX IF NOT EXISTS` dans `migrateRepertoire()` (`Sources/Database+Repertoire.swift`), appelée au démarrage après les migrations existantes.

## Ce qui n'est PAS modifié
- Aucune table, colonne, contrainte ni ligne existante n'est modifiée ou supprimée.
- La migration se rejoue sans effet à chaque lancement.

## Protection des données
- Un morceau présent dans au moins un programme ne peut pas être supprimé : l'application propose de l'archiver (masqué du répertoire, programmes passés intacts).
- La réorganisation d'un programme réécrit les positions dans une transaction : tout ou rien.

## Compatibilité
- Une version antérieure (0.9.x) ouverte sur une base migrée ignore ces deux tables : elle fonctionne normalement.
- Une sauvegarde automatique quotidienne est faite au démarrage avant les migrations (depuis la 0.9.2).
