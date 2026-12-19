# Licences de Seven Skies Manager — procédure de l'éditeur

## Principe
- La **version complète** (`./build.sh`) n'a aucune limite : c'est celle de votre propre troupe.
- La **version de démonstration** (`./build.sh --demo`, ou l'installateur produit par `Tools/make_dmg.sh`) autorise **20 ouvertures** de l'application. Pour changer cette limite, modifiez `demoLaunchLimit` dans `Sources/License.swift`.
- Au-delà de la limite, **seule la création de nouvelles prestations** est refusée. Consultation, modification, paiements, remboursements, documents, exports et sauvegardes restent possibles. Les données ne sont jamais bloquées.
- Le compteur est enregistré à deux endroits : les réglages de l'application et la table `app_meta` de la base. Effacer les réglages ne le remet donc pas à zéro.
- Une **clé de licence** débloque définitivement la version démo. Elle est vérifiée hors ligne avec une signature Ed25519 : seule votre clé privée peut produire des clés valides.

## 1. Créer votre paire de clés (une seule fois)
Depuis le dossier du projet, sur votre Mac :

```bash
swift Tools/licence-keygen.swift
```

- La clé **privée** est enregistrée dans `~/SevenSkiesLicence/private_key.txt` (lecture réservée à votre compte).
- La clé **publique** est écrite dans `Sources/LicensePublicKey.swift`. Commitez ce fichier.
- L'outil refuse d'écraser une clé privée existante : la remplacer invaliderait toutes les licences déjà vendues.

**Sauvegardez la clé privée en lieu sûr** (clé USB chiffrée, coffre-fort de mots de passe). **Ne la partagez jamais, ne l'envoyez par aucun message et ne la mettez jamais dans le projet ni sur GitHub.** Le fichier `.gitignore` bloque les fichiers nommés `*private_key*` par sécurité. Si elle est perdue, vous ne pourrez plus créer de clés compatibles avec les versions déjà distribuées.

Tant que `Sources/LicensePublicKey.swift` est vide, aucune clé ne peut être activée dans l'application.

## 2. Construire l'installateur de démonstration

```bash
./Tools/make_dmg.sh
```

Résultat : `build/Seven-Skies-Manager-<version>-demo.dmg`. Il contient l'application (Intel et Apple Silicon), un raccourci vers Applications, les conditions d'utilisation et une notice d'installation.

## 3. Créer une clé pour un client

```bash
swift Tools/licence-make.swift "Nom du client ou de la troupe" "email@client.tn"
```

L'outil affiche une ligne de texte : c'est la clé. Envoyez-la au client. Il la colle dans **Paramètres > Licence**, puis clique sur **Activer la licence**. Le nom du titulaire s'affiche alors dans l'application.

## Limites à connaître
- Une licence vérifiée hors ligne décourage l'usage ordinaire, mais un expert peut la contourner en modifiant l'application.
- Il n'existe pas de désactivation à distance ni de comptage des installations (cela nécessiterait un serveur).
- Sans compte Apple Developer (Developer ID et notarisation), macOS demande une confirmation à la première ouverture (clic droit > Ouvrir).
- Les conditions d'utilisation (`Resources/LICENCE_FR.txt`) sont un modèle à faire relire par un juriste avant toute commercialisation.
