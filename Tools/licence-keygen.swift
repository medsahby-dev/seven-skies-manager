// Génère la paire de clés Ed25519 de l'éditeur. À exécuter UNE SEULE FOIS, sur le Mac de l'éditeur,
// depuis le dossier du projet :   swift Tools/licence-keygen.swift
// - clé privée : ~/SevenSkiesLicence/private_key.txt (droits 600). Ne JAMAIS la partager ni la commiter.
// - clé publique : écrite dans Sources/LicensePublicKey.swift (à compiler dans l'application).
import Foundation
import CryptoKit

let fm = FileManager.default
let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
let folder = home.appendingPathComponent("SevenSkiesLicence", isDirectory: true)
let privateURL = folder.appendingPathComponent("private_key.txt")
let publicSwift = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Sources/LicensePublicKey.swift")

guard fm.fileExists(atPath: publicSwift.deletingLastPathComponent().path) else {
    print("Lancez cet outil depuis le dossier du projet (celui qui contient Sources/)."); exit(1)
}
if fm.fileExists(atPath: privateURL.path) {
    print("Une clé privée existe déjà : \(privateURL.path)")
    print("Refus de l'écraser : toutes les licences déjà vendues deviendraient invalides."); exit(1)
}
let privateKey = Curve25519.Signing.PrivateKey()
let privateB64 = privateKey.rawRepresentation.base64EncodedString()
let publicB64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
do {
    try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try (privateB64 + "\n").write(to: privateURL, atomically: true, encoding: .utf8)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: privateURL.path)
    let swift = """
    import Foundation

    // Clé publique Ed25519 de l'éditeur (base64, 32 octets), utilisée pour vérifier les clés de licence.
    // Générée par Tools/licence-keygen.swift. La clé privée correspondante ne doit jamais quitter le Mac de l'éditeur.
    let licensePublicKeyBase64 = "\(publicB64)"

    """
    try swift.write(to: publicSwift, atomically: true, encoding: .utf8)
} catch {
    print("Échec : \(error.localizedDescription)"); exit(1)
}
print("Clé privée enregistrée : \(privateURL.path) (à sauvegarder en lieu sûr, hors du projet)")
print("Clé publique écrite dans Sources/LicensePublicKey.swift : \(publicB64)")
print("Recompilez ensuite la version démo : ./build.sh --demo --universal --release")
