# Seven Skies Manager 0.9.2 — journal des changements

Suite de la 0.9.1 (voir `CHANGELOG_0.9.1.md`). Branche GitHub : `stabilisation-0.9.1`. La 0.9.0 d'origine reste intacte sur `main`.
Chaque version a été compilée et testée sur un Mac Intel de GitHub (macOS 15, Xcode 16.4). Le binaire est en x86_64, avec macOS 12 comme version minimale. Les tests tournent uniquement sur des bases de démonstration.

## Base de données
- **Un seul ajout, additif :** la table `remuneration_corrections`, qui sert à corriger un versement. La justification écrite se trouve dans `Docs/JUSTIFICATION_SCHEMA_0.9.2.md`. Aucune table ni colonne existante n'a été modifiée ou supprimée.
- **Sauvegarde automatique :** une par jour au maximum, faite au démarrage avant les migrations, dans le dossier `Sauvegardes` à côté de la base. Les 14 plus récentes sont conservées.

## Finances et rémunérations
- **Correction d'un versement :** depuis l'historique, saisir un montant signé (par exemple −50) avec un motif obligatoire. L'historique d'origine reste intact, le montant payé ne devient jamais négatif, et le statut est recalculé.
- **Prestation remboursée :** elle reste annulée et son acompte ne peut plus être modifié. Les autres champs restent modifiables.
- **Écran Finances :** il inclut désormais les cachets artistes dans les charges et le résultat, comme l'écran Charges.

## Écrans
- **Tableau de bord :** le compteur « Prestations à venir » est réel (prestations futures non annulées). Il affichait toujours 0.
- **Écran Charges :**
  - il affiche la liste du personnel et celle des locations de matériel ;
  - il permet de supprimer, après confirmation, une dépense, une location ou une affectation du personnel sans versement ;
  - aucun versement n'est jamais effacé.
- **Artistes et clients :** leurs fiches sont modifiables. Le nom déjà inscrit sur les cachets passés reste inchangé.
- **Paramètres (écran réel) :**
  - nom de la troupe et mentions du contrat ;
  - sauvegarde manuelle et accès au dossier des sauvegardes ;
  - chemin de la base ouverte ;
  - rubrique « À propos ».
- **Contrat PDF :** il est paginé en A4 et paramétrable. L'ancien contrat ne faisait qu'une page et coupait le texte.
- **Erreurs de lecture de la base :** elles sont affichées au lieu d'une liste vide.

## Interface
- **Champ actif :** il reçoit un contour turquoise. Le champ « Nom de la troupe » de l'écran Paramètres n'a plus de double contour.
- **Fenêtre principale :** elle s'affiche toujours en mode clair (le thème est clair).
- **Mise en page :**
  - le contenu est aligné en haut ;
  - la hauteur minimale de la fenêtre passe à 720, car l'Agenda était coupé à 650 ;
  - la barre latérale défile si nécessaire.

## Code et compilation
- **Découpage du fichier unique :** l'ancien fichier de 5 500 lignes est découpé en 16 fichiers thématiques (`Sources/` et `Sources/Views/`). Le code a été déplacé à l'identique et un contrôle automatique a vérifié qu'aucune ligne n'a été perdue ni ajoutée.
- **`build.sh` :**
  - icône d'application générée depuis le logo ;
  - signature ad hoc ;
  - option `--universal` (Intel + Apple Silicon) ;
  - option `--release` (optimisé).
  - Le guide se trouve dans `Docs/BUILD_FR.md`.
- **Compilation automatique :** à chaque envoi sur GitHub, elle compile l'application, la lance sur des bases de démonstration, exécute 125 tests de non-régression, capture chaque écran principal et produit la version universelle.

## Reste à faire
- Valider sur votre Mac sous Monterey 12.7.6, en particulier les fenêtres et formulaires, qui ne sont pas visibles dans les captures automatiques.
- Diffusion à d'autres Mac sans alerte : nécessite un compte Apple Developer (Developer ID et notarisation).
- Modules encore vides : Répertoire musical et Documents.
- Montants à 3 décimales pour le dinar, si vous le souhaitez.
