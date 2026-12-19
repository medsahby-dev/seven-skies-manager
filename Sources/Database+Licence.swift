import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Licence : stockage, compteur d'utilisations, état courant
// Règle absolue : la limite de la version de démonstration ne bloque JAMAIS l'accès aux données.
// Seule la création de NOUVELLES prestations est refusée une fois la limite dépassée.

extension Database {
    // Migration additive : petite table clé/valeur (aucune table existante n'est modifiée).
    func migrateLicence() throws {
        try execute("CREATE TABLE IF NOT EXISTS app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
    }

    func metaValue(_ key: String) throws -> String? {
        let statement = try prepare("SELECT value FROM app_meta WHERE key = ?")
        defer { sqlite3_finalize(statement) }
        bind(key, to: 1, in: statement)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return string(statement, 0)
    }

    func setMetaValue(_ key: String, _ value: String) throws {
        let statement = try prepare("INSERT OR REPLACE INTO app_meta(key, value) VALUES(?, ?)")
        defer { sqlite3_finalize(statement) }
        bind(key, to: 1, in: statement)
        bind(value, to: 2, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Enregistrement d'un réglage interne impossible.") }
    }

    func removeMetaValue(_ key: String) throws {
        let statement = try prepare("DELETE FROM app_meta WHERE key = ?")
        defer { sqlite3_finalize(statement) }
        bind(key, to: 1, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Suppression d'un réglage interne impossible.") }
    }
}

enum LicenseManager {
    static let launchesMetaKey = "demo_launches"

    // Points d'injection pour les tests (nil = comportement réel de la compilation).
    static var defaults: UserDefaults = .standard
    static var demoBuildOverride: Bool?
    static var publicKeyOverride: String?

    static var isDemoBuild: Bool { demoBuildOverride ?? LicenseCore.isDemoBuild }
    static var publicKey: String { publicKeyOverride ?? licensePublicKeyBase64 }

    // Licence enregistrée, revérifiée à chaque appel (une clé modifiée à la main n'est jamais acceptée).
    static func storedLicense() -> LicensePayload? {
        guard let key = defaults.string(forKey: LicenseCore.keyDefaultsKey), !key.isEmpty else { return nil }
        return try? LicenseCore.verify(key: key, publicKeyBase64: publicKey)
    }

    @discardableResult
    static func activate(key: String) throws -> LicensePayload {
        let cleaned = key.components(separatedBy: .whitespacesAndNewlines).joined()
        let payload = try LicenseCore.verify(key: cleaned, publicKeyBase64: publicKey)
        defaults.set(cleaned, forKey: LicenseCore.keyDefaultsKey)
        return payload
    }

    static func removeLicense() {
        defaults.removeObject(forKey: LicenseCore.keyDefaultsKey)
    }

    // Nombre d'ouvertures : maximum des deux emplacements (effacer les réglages ne remet pas le compteur à zéro).
    static func launchCount() -> Int {
        let fromDefaults = defaults.integer(forKey: LicenseCore.launchesDefaultsKey)
        let stored: String? = (try? Database.shared.metaValue(launchesMetaKey)) ?? nil
        let fromDatabase = Int(stored ?? "") ?? 0
        return max(fromDefaults, fromDatabase)
    }

    @discardableResult
    static func recordLaunch() -> Int {
        let count = launchCount() + 1
        defaults.set(count, forKey: LicenseCore.launchesDefaultsKey)
        try? Database.shared.setMetaValue(launchesMetaKey, String(count))
        return count
    }

    static var currentState: LicenseState {
        LicenseCore.state(isDemoBuild: isDemoBuild, license: storedLicense(), launches: launchCount())
    }

    // Seul blocage de la version de démonstration : la création d'une nouvelle prestation.
    static func ensureCanCreateEvent() throws {
        if currentState == .demoExpired {
            throw Database.shared.dbError(LicenseCore.demoExpiredMessage)
        }
    }

    static var termsAccepted: Bool {
        get { defaults.bool(forKey: LicenseCore.termsAcceptedDefaultsKey) }
        set { defaults.set(newValue, forKey: LicenseCore.termsAcceptedDefaultsKey) }
    }

    static var termsText: String {
        if let url = Bundle.main.url(forResource: "LICENCE_FR", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        return "Le texte des conditions d'utilisation (LICENCE_FR.txt) est introuvable dans cette copie de l'application."
    }
}

// État observable par l'interface (bandeau, carte Licence).
final class LicenseStatus: ObservableObject {
    static let shared = LicenseStatus()
    @Published private(set) var state: LicenseState = .full

    func refresh() {
        let newState = LicenseManager.currentState
        if Thread.isMainThread { state = newState } else { DispatchQueue.main.async { self.state = newState } }
    }
}
