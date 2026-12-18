# Seven Skies Manager 0.9.1 — journal des changements

Base : source 0.9.0 récupérée (9 novembre 2026), inchangée sur la branche `main`.
Toutes les modifications sont sur la branche `stabilisation-0.9.1`, un commit par lot.
Aucune table, colonne ni migration n'a été ajoutée, modifiée ou supprimée.

## Sécurité des données
- Base de test : la variable `SEVEN_SKIES_DB_PATH` ouvre une autre base que la base réelle. Si elle est absente, le comportement est inchangé. La barre latérale affiche alors « Version 0.9.1 • BASE DE TEST ».
- Attente de 3 s si la base est momentanément verrouillée (`busy_timeout`), au lieu d'une erreur immédiate.
- L'affectation d'un artiste (cachet + paiement initial) et la modification d'un cachet (historique + nouveau montant) sont désormais des transactions : tout est enregistré, ou rien.
- La note saisie lors d'un versement à un artiste est conservée. Elle était auparavant remplacée par « Versement enregistré ».

## Paiements supérieurs au montant convenu (option A retenue)
- Ils restent acceptés, partout et de façon cohérente : versement individuel, paiement groupé, écran Charges, affectation d'un artiste, baisse d'un cachet.
- Une confirmation explicite est demandée avant tout trop-perçu, et un bandeau en indique le montant pendant la saisie.
- Les trop-perçus sont affichés dans les listes, les historiques et le module Rémunérations (total et nombre).
- Les charges d'une prestation comptent le montant convenu, ou le montant versé s'il est supérieur. Sans trop-perçu, les chiffres sont identiques à ceux de la 0.9.0.

## Validation des saisies
- La date doit exister et respecter le format AAAA-MM-JJ, à la création comme à la modification.
- Les horaires sont vérifiés aussi à la modification d'une prestation.
- Un montant illisible bloque l'enregistrement, avec un message, au lieu de devenir 0 en silence.
- L'acompte ne peut pas dépasser le montant total (si celui-ci est renseigné).
- Un horaire vide s'affiche « Non défini », un horaire illisible « Horaire invalide ».
- Le motif est obligatoire dans le formulaire de modification du cachet (la base l'exigeait déjà).

## Interface
- L'icône du menu Rémunérations est visible : le symbole « wallet » n'existe pas dans macOS.
- Le logo d'origine est intégré, sans modification (`Resources/SevenSkiesLogo.jpeg`).
- Barre latérale : avec le logo, une fenêtre à la hauteur minimale (650) coupait le haut du logo, le titre de la page et la ligne de version. La liste des menus défile désormais si la place manque.
- Export PDF : API macOS 12 (`allowedContentTypes`). Il n'y a plus d'avertissement de compilation.

## Compilation
- `build.sh` en version 0.9.1, avec un avertissement si le logo manque et un paquet reconstruit proprement à chaque build.
- Compilation automatique sur un Mac Intel de GitHub à chaque envoi, avec lancement sur bases de démonstration et 55 tests de non-régression (dossier `ci/`).

## Non traité dans cette version
- Contour de focus visible sur le champ actif (prochain lot).
- Correction d'un versement par contre-écriture : elle nécessite une évolution du schéma, à proposer séparément.
- Validation de l'affichage sur macOS Monterey : la compilation automatique utilise macOS 15 et Xcode 16.4.
