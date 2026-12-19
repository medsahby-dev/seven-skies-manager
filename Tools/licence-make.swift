// Crée une clé de licence client signée, sur le Mac de l'éditeur :
//   swift Tools/licence-make.swift "Nom du client" "email@client.tn"
// Utilise la clé privée ~/SevenSkiesLicence/private_key.txt (créée par licence-keygen.swift).
import Foundation
import CryptoKit

let args = CommandLine.arguments
guard args.count >= 3 else {
    print("Utilisation : swift Tools/licence-make.swift \"Nom du client\" \"email\""); exit(2)
}
let name = args[1].trimmingCharacters(in: .whitespacesAndNewlines)
let email = args[2].trimmingCharacters(in: .whitespacesAndNewlines)
guard !name.isEmpty else { print("Le nom du client est obligatoire."); exit(2) }
let keyPath = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
    .appendingPathComponent("SevenSkiesLicence/private_key.txt")
guard let privateText = try? String(contentsOf: keyPath, encoding: .utf8),
      let privateData = Data(base64Encoded: privateText.trimmingCharacters(in: .whitespacesAndNewlines)),
      let privateKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: privateData) else {
    print("Clé privée introuvable ou illisible : \(keyPath.path). Lancez d'abord Tools/licence-keygen.swift."); exit(1)
}
func b64url(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}
let formatter = DateFormatter()
formatter.locale = Locale(identifier: "en_US_POSIX")
formatter.dateFormat = "yyyy-MM-dd"
struct Payload: Codable { let n: String; let e: String; let i: String; let p: String }
let payload = Payload(n: name, e: email, i: formatter.string(from: Date()), p: "seven-skies-manager")
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
guard let payloadData = try? encoder.encode(payload), let signature = try? privateKey.signature(for: payloadData) else {
    print("Signature impossible."); exit(1)
}
print(b64url(payloadData) + "." + b64url(signature))
