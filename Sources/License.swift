import Foundation
import CryptoKit

// MARK: - Licence (cœur pur : aucune dépendance à la base ni à l'interface, testable seul)
//
// Clé de licence = base64url(payload JSON) + "." + base64url(signature Ed25519 du payload JSON).
// Payload : {"n": nom du client, "e": e-mail, "i": date d'émission AAAA-MM-JJ, "p": "seven-skies-manager"}.
// Vérification entièrement hors ligne avec la clé publique de l'éditeur (Sources/LicensePublicKey.swift).

struct LicensePayload: Codable, Equatable {
    let n: String
    let e: String
    let i: String
    let p: String
}

enum LicenseError: Error, LocalizedError, Equatable {
    case publicKeyMissing
    case malformed
    case badSignature
    case wrongProduct

    var errorDescription: String? {
        switch self {
        case .publicKeyMissing:
            return "Aucune clé publique d'éditeur n'est configurée dans cette version : la clé ne peut pas être vérifiée."
        case .malformed:
            return "Clé de licence illisible. Copiez-la en entier, sans espace ni retour à la ligne."
        case .badSignature:
            return "Clé de licence invalide : elle n'a pas été émise pour Seven Skies Manager ou a été modifiée."
        case .wrongProduct:
            return "Cette clé de licence concerne un autre produit."
        }
    }
}

// État de la licence pour l'application en cours d'exécution.
enum LicenseState: Equatable {
    case full                  // compilation normale : aucune limite
    case licensed(String)      // version démo débloquée par une clé valide (nom du titulaire)
    case demo(remaining: Int)  // version démo : utilisations restantes après celle-ci
    case demoExpired           // version démo : limite dépassée (seule la création de prestations est refusée)
}

enum LicenseCore {
    // Nombre d'ouvertures de l'application autorisées en version de démonstration.
    static let demoLaunchLimit = 20
    static let productID = "seven-skies-manager"

    static let keyDefaultsKey = "ssm.licence.key"
    static let launchesDefaultsKey = "ssm.demo.launches"
    static let termsAcceptedDefaultsKey = "ssm.licence.termsAccepted"

    #if SSM_DEMO
    static let isDemoBuild = true
    #else
    static let isDemoBuild = false
    #endif

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ text: String) -> Data? {
        var value = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard value.range(of: "^[A-Za-z0-9+/]*$", options: .regularExpression) != nil else { return nil }
        while value.count % 4 != 0 { value += "=" }
        return Data(base64Encoded: value)
    }

    // Vérifie une clé avec la clé publique donnée (base64 standard, 32 octets). Lève une LicenseError sinon.
    static func verify(key rawKey: String, publicKeyBase64: String) throws -> LicensePayload {
        let publicText = publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !publicText.isEmpty, let publicData = Data(base64Encoded: publicText),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicData) else {
            throw LicenseError.publicKeyMissing
        }
        let key = rawKey.components(separatedBy: .whitespacesAndNewlines).joined()
        let parts = key.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let payloadData = base64URLDecode(String(parts[0])), !payloadData.isEmpty,
              let signature = base64URLDecode(String(parts[1])), signature.count == 64 else {
            throw LicenseError.malformed
        }
        guard publicKey.isValidSignature(signature, for: payloadData) else { throw LicenseError.badSignature }
        guard let payload = try? JSONDecoder().decode(LicensePayload.self, from: payloadData) else {
            throw LicenseError.malformed
        }
        guard payload.p == productID else { throw LicenseError.wrongProduct }
        return payload
    }

    // État calculé à partir de faits simples (fonction pure, utilisée par l'application et par les tests).
    static func state(isDemoBuild: Bool, license: LicensePayload?, launches: Int) -> LicenseState {
        guard isDemoBuild else { return .full }
        if let license = license { return .licensed(license.n) }
        if launches > demoLaunchLimit { return .demoExpired }
        return .demo(remaining: max(0, demoLaunchLimit - launches))
    }

    static let demoExpiredMessage = "Version de démonstration : limite de \(demoLaunchLimit) utilisations atteinte. Saisissez une clé de licence dans Paramètres pour créer de nouvelles prestations. Vos données restent consultables et modifiables."
}
