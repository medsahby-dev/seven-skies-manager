import Foundation

// Clé publique Ed25519 de l'éditeur (base64, 32 octets), utilisée pour vérifier les clés de licence.
// VIDE par défaut : aucune clé ne peut être validée tant que l'éditeur n'a pas généré sa paire avec
// `swift Tools/licence-keygen.swift` (voir Docs/LICENCE_EDITEUR_FR.md). Ce fichier est réécrit par cet outil.
let licensePublicKeyBase64 = ""
