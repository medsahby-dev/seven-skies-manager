# Justification de l'évolution du schéma — module Documents (0.10)

## Ce qui est ajouté
- Une **nouvelle table** `documents` (et deux index) créée par `CREATE TABLE IF NOT EXISTS` dans `migrateDocuments()` (fichier `Sources/Database+Documents.swift`), appelée à la fin des migrations existantes.
- Une **colonne additive** `cancelled INTEGER NOT NULL DEFAULT 0` sur cette même table, ajoutée seulement si elle manque.

## Ce qui n'est pas touché
Aucune table existante n'est modifiée, aucune colonne n'est renommée ni supprimée, aucune ligne n'est effacée ou réécrite. La sauvegarde automatique du jour est prise avant les migrations.

## Pourquoi une table
- **Numérotation fiable** : un devis ou un reçu remis à un client doit garder un numéro unique et définitif (DEV-2027-0001…). Il faut donc mémoriser les numéros déjà attribués, y compris ceux des documents annulés, pour ne jamais les réutiliser. La contrainte `UNIQUE` sur `number` le garantit au niveau de la base.
- **Traçabilité** : le registre conserve le type, la prestation, le client, le montant et l'emplacement du PDF. Un document erroné n'est jamais supprimé : il est marqué « annulé » avec son motif.
- **Pas de stockage du PDF dans la base** : seul son chemin est enregistré ; le fichier peut être régénéré avec le même numéro s'il a été déplacé ou supprimé.

## Compatibilité
- Une version antérieure de l'application ignore simplement la table `documents`.
- Les coordonnées de la troupe (adresse, téléphone, e-mail, matricule fiscal) sont stockées dans les préférences (`ssm.org.*`), pas dans la base.
- Les documents produits ne sont **pas des factures** : les mentions fiscales obligatoires d'une facture ne sont pas gérées. Le devis et les reçus le précisent en pied de page.
