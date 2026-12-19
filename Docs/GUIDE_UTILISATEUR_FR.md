# Seven Skies Manager — Guide d'utilisation

Version 0.10. Ce guide s'adresse aux chefs de troupe et aux personnes qui gèrent l'activité au quotidien. Aucune connaissance technique n'est nécessaire.

Seven Skies Manager est une application pour Mac (macOS 12 Monterey ou plus récent). Elle fonctionne sans Internet. Toutes vos données restent sur votre Mac.

Les sections suivies de la mention « (module 0.10 — à vérifier après intégration) » décrivent des fonctions en cours de finalisation.

---

## 1. Installation (module 0.10 — à vérifier après intégration)

1. Double-cliquez sur le fichier `.dmg` reçu. Une fenêtre s'ouvre.
2. Faites glisser **Seven Skies Manager** sur le dossier **Applications**.
3. Ouvrez le dossier Applications.

**Première ouverture.** L'application n'est pas encore certifiée par Apple. Un double-clic affiche donc un message d'alerte. Pour l'ouvrir la première fois :

1. Faites un **clic droit** (ou Ctrl + clic) sur l'application.
2. Choisissez **Ouvrir**.
3. Confirmez avec **Ouvrir** dans la fenêtre qui apparaît.

Les fois suivantes, un double-clic suffit.

[Capture : fenêtre du .dmg]

## 2. Version de démonstration et licence (module 0.10 — à vérifier après intégration)

La version de démonstration contient toutes les fonctions. Elle est limitée à **20 utilisations**, c'est-à-dire 20 ouvertures de l'application. Un bandeau en haut de l'écran indique le nombre d'utilisations restantes.

Au premier lancement, les conditions d'utilisation s'affichent. Vous devez les accepter pour continuer.

**Une fois la limite atteinte :**
- vous ne pouvez plus créer de nouvelles prestations ;
- **tout le reste reste possible** : consulter et modifier vos données, enregistrer des paiements et des remboursements, produire des documents, sauvegarder.

Vos données ne sont jamais bloquées.

**Activer une licence :**
1. Ouvrez **Paramètres**, carte **Licence**.
2. Collez la clé de licence que vous avez reçue.
3. Cliquez sur **Activer**.

La limite disparaît définitivement. Le nom du titulaire s'affiche dans la carte.

## 3. L'écran principal

La barre de gauche donne accès aux écrans : **Tableau de bord**, **Agenda**, **Prestations**, **Clients**, **Artistes**, **Répertoire musical**, **Finances**, **Rémunérations**, **Documents** et **Paramètres**.

Le **Tableau de bord** affiche le nombre d'artistes, de clients et de **prestations à venir**. Seules les prestations futures et non annulées sont comptées.

[Capture : tableau de bord]

**Les montants** sont en dinars tunisiens, avec **3 décimales** (millimes). Exemple : 1250,500 DT. Vous pouvez saisir une virgule ou un point : « 1250,5 » et « 1250.500 » sont acceptés. Un montant illisible est refusé avec un message ; il n'est jamais remplacé par 0 en silence.

**Le champ actif** est entouré d'un contour turquoise.

## 4. Premiers pas

### Ajouter les artistes

1. Ouvrez **Artistes**.
2. Cliquez sur **Ajouter un artiste**.
3. Saisissez le **Nom complet**, le **Rôle / instrument**, le **Téléphone** et le **Cachet habituel (DT)**.
4. Cliquez sur **Enregistrer**.

Pour modifier un artiste, cliquez sur sa fiche. Les cachets déjà affectés à des prestations passées ne changent pas.

### Ajouter les clients

1. Ouvrez **Clients**.
2. Cliquez sur **Ajouter un client**.
3. Saisissez le **Nom / raison sociale**, le téléphone, l'e-mail et des notes.

La barre de recherche retrouve un client par nom, téléphone ou e-mail. Cliquez sur un client pour ouvrir sa **Fiche client**. Elle montre l'historique de ses prestations et sa situation financière. Le bouton **Modifier** permet de corriger ses coordonnées.

### Créer une prestation

1. Dans **Agenda** ou **Prestations**, cliquez sur **Nouvelle prestation**.
2. Remplissez :
   - **Type de prestation** (mariage, soirée…) ;
   - **Date** au format AAAA-MM-JJ, par exemple 2027-06-14 ;
   - **Début** et **Fin**, avec le cadran ;
   - **Salle / lieu** et **Adresse complète** ;
   - le client : choisissez un **Client existant**, ou un **Nouveau client** qui sera ajouté automatiquement au carnet ;
   - le **Montant total (DT)** et l'**Acompte reçu (DT)** ;
   - le **Statut** : En attente, Confirmée ou Annulée.
3. Cliquez sur **Enregistrer**.

Quelques règles à connaître :
- La date doit exister : 2027-02-30 est refusée.
- L'acompte ne peut pas dépasser le montant total.
- **Une prestation peut finir après minuit.** Exemple : début 21:00, fin 02:00. L'application comprend que la fin a lieu le lendemain.

## 5. Agenda

L'agenda affiche le mois en cours. Les boutons fléchés changent de mois, **Aujourd'hui** revient au mois actuel.

- Un jour qui contient des prestations est coloré et indique leur nombre.
- Cliquer sur un jour ouvre la création d'une prestation à cette date.
- La liste **Prestations du mois** affiche une vignette par prestation. Cliquez sur une vignette pour ouvrir sa fiche.

[Capture : agenda]

## 6. Fiche de prestation

Dans **Prestations**, le bouton **Détails** ouvre la fiche. Vous y trouvez :
- **Modifier** : changer les informations de la prestation ;
- **Gérer les charges** : voir la section suivante ;
- **Exporter le contrat PDF** : produit un contrat de plusieurs pages, avec le nom de la troupe et les mentions définis dans Paramètres ;
- **Annuler la prestation** : la prestation reste dans l'historique, marquée comme annulée.

**Conflit d'horaire.** Un artiste ne peut pas être affecté à deux prestations qui se chevauchent. L'application refuse en indiquant le conflit. C'est aussi le cas quand vous changez la date ou l'horaire d'une prestation.

## 7. Charges d'une prestation

Le bouton **Gérer les charges** ouvre la fenêtre des charges. Quatre boutons permettent d'ajouter :

- **Ajouter une dépense** : catégorie (Transport, Repas, Hébergement, Communication, Sous-traitance, Autre), description, fournisseur, montant, état du paiement.
- **Ajouter du staff** : nom, fonction (sonorisation, matériel…), type de collaboration (Permanent ou Occasionnel), rémunération.
- **Location sonorisation** : prestataire, matériel loué, prix de location, livraison et installation. Le total se calcule automatiquement.
- **Affecter un artiste** : artiste, **cachet convenu pour cet événement**, et montant déjà payé s'il y en a un.

La fenêtre affiche ensuite les dépenses, les **cachets des artistes**, le **personnel** et les **locations de matériel**, puis un **récapitulatif** : total des charges et résultat opérationnel provisoire.

**Supprimer une ligne.** L'icône corbeille supprime une dépense, une location ou une affectation du personnel, après confirmation. Une affectation qui a déjà reçu un versement ne peut pas être supprimée : les versements ne sont jamais effacés.

**Pour chaque cachet d'artiste, trois boutons :**
- **Modifier** : change le cachet convenu. Le motif est obligatoire et reste dans l'historique.
- **Paiement** : enregistre un versement.
- **Historique** : liste les paiements et les changements de cachet.

[Capture : fenêtre des charges]

## 8. Rémunérations

L'écran **Rémunérations** regroupe les cachets des artistes et la rémunération du personnel, pour toutes les prestations. Trois indicateurs sont affichés : **Total convenu**, **Total déjà payé** et **Reste à payer**.

**Enregistrer un versement**
1. Cliquez sur **Enregistrer un versement** sur la ligne de la personne.
2. Le reste à payer est proposé par défaut. Modifiez-le si vous versez une partie seulement.
3. Ajoutez si besoin une note (mode de paiement, référence). Elle est conservée dans l'historique.

**Paiement groupé**
1. Cliquez sur **Paiement groupé**.
2. Saisissez un montant pour chaque personne à payer, et laissez les autres lignes vides.
3. Cliquez sur **Enregistrer les versements**.

Si un montant est invalide, **aucun** versement du lot n'est enregistré.

**Trop-perçus**
Vous pouvez verser plus que le montant convenu, par exemple pour une prime ou une avance. L'application demande alors une confirmation (« Verser plus que le reste à payer ? »). Ensuite :
- la ligne affiche **Trop-perçu** avec le montant ;
- le total des trop-perçus apparaît sous les indicateurs ;
- dans les charges, le montant réellement versé est compté.

**Corriger un versement**
En cas d'erreur de saisie (par exemple 5000 au lieu de 500) :
1. Ouvrez **Historique** sur la ligne concernée.
2. Cliquez sur **Corriger un versement**.
3. Saisissez un montant de correction, négatif pour retirer : par exemple -4500.
4. Indiquez le motif. Il est obligatoire.

Rien n'est effacé : la correction s'ajoute à l'historique avec son motif. Le montant payé ne peut jamais devenir négatif.

[Capture : rémunérations]

## 9. Remboursements

Un acompte ne peut être remboursé que si la prestation est **annulée**.

1. Ouvrez **Finances**.
2. Sur la ligne de la prestation annulée, cliquez sur **Enregistrer un remboursement**.
3. Saisissez le montant (au plus l'acompte disponible) et un motif ou une référence si vous le souhaitez.
4. Cliquez sur **Valider le remboursement**.

L'acompte conservé diminue d'autant. Une fois qu'un remboursement est enregistré, la prestation reste annulée et son acompte ne peut plus être modifié. Les autres informations restent modifiables.

## 10. Finances

L'écran **Finances** affiche six indicateurs :
- **Chiffre d'affaires prévu** : total des prestations non annulées ;
- **Acomptes conservés** : acomptes reçus, moins les remboursements ;
- **Remboursements effectués** ;
- **Soldes à encaisser** : ce que les clients doivent encore ;
- **Charges enregistrées** : dépenses, personnel, locations et cachets des artistes ;
- **Résultat opérationnel provisoire** : chiffre d'affaires moins charges.

Ce résultat est **provisoire** : il ne comprend ni les impôts ni les frais généraux. Le bouton **Actualiser** recalcule les chiffres.

[Capture : finances]

## 11. Répertoire musical (module 0.10 — à vérifier après intégration)

**Le répertoire**
L'écran **Répertoire musical** liste les morceaux de la troupe. Il propose une recherche et un filtre par style. Pour chaque morceau, vous pouvez renseigner :
- le titre (obligatoire) ;
- l'interprète ;
- le style (Tarab, Mezoued, Malouf, Chaâbi…) ;
- la tonalité ou le maqam (Rast, Bayati, Hijaz, Saba…) ;
- le tempo, facultatif ;
- la durée, au format mm:ss (par exemple 4:30) ;
- des notes.

Un morceau déjà utilisé dans un programme ne peut pas être supprimé. Vous pouvez en revanche l'**archiver** : il disparaît de la liste sans perdre l'historique. Cochez l'option correspondante pour afficher aussi les morceaux archivés.

**Le programme d'une prestation**
Depuis la fiche de prestation, le bouton **Programme musical** permet de :
- composer la liste des morceaux dans l'ordre de passage ;
- déplacer, retirer et annoter chaque morceau (par exemple « Entrée des mariés ») ;
- comparer la durée totale du programme à celle de la prestation ;
- exporter le programme en PDF.

[Capture : répertoire]

## 12. Documents (module 0.10 — à vérifier après intégration)

L'écran **Documents** produit et conserve les documents de chaque prestation :
- **devis** ;
- **reçu d'acompte** ;
- **reçu de paiement** ;
- **contrat** ;
- **récapitulatif financier**.

Le devis n'est pas une facture, et le document le précise.

**Créer un document**
1. Cliquez sur **Nouveau document**.
2. Choisissez la prestation et le type de document.
3. Vérifiez l'aperçu.
4. Enregistrez le PDF à l'emplacement de votre choix.

**Numérotation.** Chaque document reçoit automatiquement un numéro unique par type et par année, par exemple DEV-2027-0001 pour un devis. Les numéros ne sont jamais réutilisés.

**Le registre** liste tous les documents, avec un filtre par type et une recherche. Les actions possibles sont :
- **Ouvrir** ou **Afficher dans le Finder** ;
- **Régénérer** le fichier, avec le même numéro, s'il a été déplacé ou supprimé ;
- **Annuler** un document, avec un motif obligatoire. Il reste visible dans le registre, marqué comme annulé.

Les coordonnées de la troupe (adresse, téléphone, e-mail, matricule fiscal) qui figurent sur les documents se règlent dans **Paramètres**.

[Capture : documents]

## 13. Paramètres

**Contrat et documents**
- **Nom de la troupe** : affiché en tête du contrat PDF.
- **Mentions et conditions du contrat**.
- **Rétablir les valeurs par défaut**.

**Données et sauvegardes**
- **Sauvegarde automatique** : une copie de la base est faite au premier lancement de chaque journée, avant toute mise à jour. Les 14 dernières copies sont conservées dans le dossier « Sauvegardes », à côté de la base.
- **Sauvegarder la base maintenant…** : crée une copie à l'emplacement de votre choix, par exemple une clé USB.
- **Ouvrir le dossier des sauvegardes**.
- L'emplacement de la base ouverte est affiché.

**Restaurer une sauvegarde (à faire avec prudence)**
1. **Quittez** Seven Skies Manager.
2. Ouvrez le dossier de la base. Son emplacement est affiché dans Paramètres, normalement `Bibliothèque/Application Support/SevenSkiesManager`.
3. **Mettez de côté une copie** du fichier actuel `seven-skies.sqlite`, par exemple sur le Bureau. Ne le supprimez pas.
4. Copiez la sauvegarde choisie à la place du fichier, en la renommant exactement `seven-skies.sqlite`.
5. Relancez l'application et vérifiez vos données.

En cas de doute, ne remplacez rien et demandez de l'aide : vos données sont précieuses.

## 14. Questions fréquentes

**Mes données sont-elles envoyées sur Internet ?**
Non. Tout reste sur votre Mac.

**Que se passe-t-il si je supprime l'application ?**
Vos données restent dans le dossier de la base (voir Paramètres). Faites quand même une sauvegarde manuelle avant toute réinstallation.

**Pourquoi ne puis-je pas supprimer un membre du personnel ?**
Des versements lui ont déjà été enregistrés. Pour préserver l'historique des paiements, l'affectation reste en place.

**J'ai saisi un mauvais versement. Comment corriger ?**
Utilisez **Corriger un versement** dans l'historique (section 8). Rien n'est effacé.

**Le bas de la barre de gauche affiche « BASE DE TEST ». Pourquoi ?**
L'application a été lancée sur une base d'essai, et non sur vos données habituelles. Fermez-la et relancez-la normalement depuis le dossier Applications.

**Pourquoi un montant est-il refusé ?**
Il contient sans doute un caractère non numérique, ou il est négatif. Saisissez un nombre comme 1250 ou 1250,500.
