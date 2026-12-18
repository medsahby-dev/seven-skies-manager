# Mission de reprise — SEVEN SKIES MANAGER

Tu prends la relève du développement de SEVEN SKIES MANAGER. Commence par lire intégralement `README_FR.md`, puis inspecte tous les fichiers fournis.

## Règles non négociables

1. Ne réécris pas l'application depuis zéro.
2. Ne supprime aucune fonctionnalité existante.
3. Ne modifie pas le schéma SQLite ni les migrations sans analyse préalable et justification écrite.
4. Ne lance jamais de migration ou de test sur la base de données réelle. Identifie le chemin indiqué dans le README, sauvegarde-la et utilise exclusivement une copie de test.
5. Préserve le logo, l'identité visuelle, les données et les relations existantes. Les ressources graphiques originales ne sont pas incluses dans cette archive : demande-les si elles sont nécessaires, ne les remplace pas arbitrairement.
6. Conserve la compatibilité macOS 12 Monterey et Intel x86_64. Toute extension de compatibilité doit être additive.
7. Ne considère pas une compilation réussie comme une validation UX : vérifie les écrans et formulaires sur le Mac.
8. Ne prétends pas avoir testé l'application si tu ne l'as pas réellement compilée et exécutée.

## Première phase obligatoire : audit, pas de refonte

- Dresser la liste des écrans, modules, modèles, tables SQLite et migrations.
- Comparer `Sources/SevenSkiesManager.swift` avec le snapshot historique dans `Docs/`.
- Identifier précisément les changements de logique de rémunération, notamment l'acceptation de versements supérieurs au cachet (`overpaid`). Ne change pas cette règle avant d'avoir expliqué ses conséquences.
- Vérifier les états de focus des champs et le style `SSInputFieldStyle`.
- Vérifier les dépendances, ressources manquantes et instructions de build.
- Produire un rapport d'audit avec : faits confirmés, risques, éléments manquants, tests nécessaires et plan de reprise priorisé.

## Deuxième phase : stabilisation contrôlée

Après l'audit, préparer une branche/copie de travail et un plan de tests. Toute modification doit être petite, traçable et accompagnée d'un diff. Prévoir des tests de non-régression pour artistes, clients, prestations, personnel, cachets, paiements, dépenses, locations de matériel, remboursements et historique.

## Contexte produit

Application macOS locale et hors ligne, SwiftUI + AppKit + SQLite, interface française. Le code source principal affiche 0.9.0. L'objectif est de stabiliser le produit et préparer une version commercialisable sans casser les données des utilisateurs.

Commence par l'audit et rends-moi le rapport avant de toucher au code.
