# Compiler Seven Skies Manager

Mac cible : MacBook Pro Intel, macOS Monterey 12.7.6. Il faut les outils développeur d'Apple (Xcode ou les « Command Line Tools »). Vérification : `swiftc --version`.

## Compilation

Depuis le Terminal, dans le dossier du projet :

```bash
chmod +x build.sh
./build.sh                  # Intel x86_64, comme avant
./build.sh --release        # même chose, compilation optimisée (conseillée pour l'usage quotidien)
./build.sh --universal      # binaire universel Intel + Apple Silicon (macOS 12 minimum)
./build.sh --universal --release
```

L'application est produite dans `build/Seven Skies Manager.app`. Le script :

- copie le logo d'origine (`Resources/SevenSkiesLogo.jpeg`) et en tire l'icône de l'application, sans modifier le fichier source ;
- signe l'application « ad hoc » (signature locale, sans identité Apple) ;
- prévient si le logo est absent.

## Essayer sans toucher aux vraies données

Quittez l'application, puis lancez-la sur une base de test :

```bash
SEVEN_SKIES_DB_PATH=~/Desktop/test.sqlite "build/Seven Skies Manager.app/Contents/MacOS/SevenSkiesManager"
```

La barre latérale affiche alors « BASE DE TEST ». Sans cette variable, l'application ouvre la base habituelle :
`~/Library/Application Support/SevenSkiesManager/seven-skies.sqlite`. Faites-en une copie avant tout essai sur une copie de cette base.

## Ouvrir l'application la première fois

Une application signée ad hoc n'est pas reconnue par Apple. Sur un autre Mac que celui qui l'a compilée, ou après un téléchargement, macOS peut refuser de l'ouvrir. La première fois : clic droit sur l'application > Ouvrir, puis confirmer. Les fois suivantes, un double-clic suffit.

## Diffusion commerciale

Pour que l'application s'ouvre sans avertissement chez des clients, il faut :

1. un compte Apple Developer (programme payant d'Apple) ;
2. un certificat « Developer ID Application » pour signer l'application à la place de la signature ad hoc ;
3. la notarisation par Apple (envoi de l'application signée avec `xcrun notarytool`, puis `xcrun stapler staple`) ;
4. de préférence, une distribution en image disque (.dmg) signée elle aussi.

Ces étapes ne sont pas automatisées dans ce projet : elles demandent les identifiants Apple du propriétaire, qui ne doivent jamais être placés dans le dépôt.
