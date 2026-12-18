# SEVEN SKIES MANAGER — dossier de reprise

## Contenu

- `Sources/` : code de l'application. Depuis la 0.9.2, l'ancien fichier unique `SevenSkiesManager.swift` est découpé, sans réécriture, en fichiers thématiques :
  - `App.swift` (démarrage, fenêtre principale), `Theme.swift` (couleurs, champs, composants communs), `Rules.swift` (règles de saisie et de rémunération), `Models.swift`, `Database.swift` (SQLite, migrations, sauvegardes), `Contract.swift` (contrat PDF) ;
  - `Views/` : un fichier par écran (Agenda, Prestations, Charges, Clients, Artistes, Rémunérations, Finances, Paramètres, tableau de bord, sélecteur d'heure).
- La source 0.9.0 d'origine reste consultable sur la branche `main` du dépôt GitHub.
- `Docs/SevenSkiesManager-previous-snapshot-2026-11-09.swift` : snapshot antérieur utile pour comparer les changements de rémunération.
- `Docs/build.sh.original-0.8.7` : ancien script de compilation, conservé à titre d'historique. Il pointait vers une arborescence différente et déclarait 0.8.7.
- `build.sh` : script de compilation ajusté pour l'arborescence de ce dossier et macOS 12 Monterey (cible Intel x86_64).
- `Resources/` : emplacement prévu pour les ressources graphiques d'origine. Les fichiers image originaux n'étaient pas présents dans les éléments récupérés ; ne pas en fabriquer ou les remplacer sans validation.

## État et prudence

La source principale est le fichier corrigé récupéré dans les archives de travail du 9 novembre 2026. Elle annonce 0.9.0 dans l'interface. Le snapshot antérieur diffère notamment dans la gestion des versements : la source principale accepte les paiements supérieurs au cachet convenu et marque le statut `overpaid`. Claude doit analyser et confirmer que cette règle est bien voulue avant toute modification.

La compilation et l'exécution n'ont pas été testées dans cet environnement Linux. La validation doit être faite sur le Mac cible sous macOS Monterey.

## Base de données

La source utilise SQLite à cet emplacement macOS :

`~/Library/Application Support/SevenSkiesManager/seven-skies.sqlite`

**Avant tout lancement, migration, test ou modification :** quitter l'application, faire une copie de sauvegarde de ce fichier, travailler sur une copie de test, et ne jamais supprimer/réinitialiser la base réelle. Les migrations présentes dans la source sont additives ; Claude ne doit pas les rendre destructives.

## Compilation sur le Mac

Depuis Terminal, après avoir extrait ce dossier :

```bash
cd "/chemin/vers/SEVEN_SKIES_MANAGER_HANDOFF"
chmod +x build.sh
./build.sh
```

Le résultat attendu est dans `build/Seven Skies Manager.app`.

Le script vise Intel x86_64 et macOS 12+. Pour Apple Silicon, Claude pourra proposer une compilation universelle après vérification, sans abandonner la compatibilité Monterey.
