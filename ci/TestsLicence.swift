import Foundation
import CryptoKit

extension RegressionTests {
    static func testsLicence(path: String) {
        print("\n== Licence et version de démonstration")
        let suite = "ssm.tests.licence"
        guard let testDefaults = UserDefaults(suiteName: suite) else { check(false, "réglages de test indisponibles"); return }
        testDefaults.removePersistentDomain(forName: suite)
        LicenseManager.defaults = testDefaults
        defer {
            // Remise à zéro : n'affecte ni les autres scénarios ni la base de démonstration.
            LicenseManager.demoBuildOverride = nil
            LicenseManager.publicKeyOverride = nil
            LicenseManager.defaults = .standard
            testDefaults.removePersistentDomain(forName: suite)
            try? Database.shared.removeMetaValue(LicenseManager.launchesMetaKey)
        }

        // Clés de test générées pour l'occasion (aucune clé réelle de l'éditeur n'est utilisée).
        let privateKey = Curve25519.Signing.PrivateKey()
        let publicB64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
        func makeKey(name: String, product: String = "seven-skies-manager", signer: Curve25519.Signing.PrivateKey? = nil) -> String {
            let json = "{\"n\":\"\(name)\",\"e\":\"client@example.com\",\"i\":\"2026-12-19\",\"p\":\"\(product)\"}"
            let data = Data(json.utf8)
            let signature = try! (signer ?? privateKey).signature(for: data)
            return LicenseCore.base64URLEncode(data) + "." + LicenseCore.base64URLEncode(signature)
        }

        let valid = makeKey(name: "Troupe Démo")
        check((try? LicenseCore.verify(key: valid, publicKeyBase64: publicB64))?.n == "Troupe Démo", "clé valide acceptée (nom du titulaire lu)")
        let spaced = "  " + String(valid.prefix(40)) + "\n" + String(valid.dropFirst(40)) + " "
        check((try? LicenseCore.verify(key: spaced, publicKeyBase64: publicB64)) != nil,
              "espaces et retours à la ligne collés avec la clé tolérés")
        func refused(_ key: String, _ expected: LicenseError, _ label: String, publicKey: String? = nil) {
            do { _ = try LicenseCore.verify(key: key, publicKeyBase64: publicKey ?? publicB64); check(false, label + " (acceptée à tort)") }
            catch let error as LicenseError { check(error == expected, label + " — « \(error.localizedDescription) »") }
            catch { check(false, label + " (erreur inattendue)") }
        }
        let parts = valid.split(separator: ".").map(String.init)
        var sig = Array(parts[1]); sig[5] = sig[5] == "A" ? "B" : "A"
        refused(parts[0] + "." + String(sig), .badSignature, "signature altérée refusée")
        let otherPayload = LicenseCore.base64URLEncode(Data("{\"n\":\"Pirate\",\"e\":\"\",\"i\":\"2026-12-19\",\"p\":\"seven-skies-manager\"}".utf8))
        refused(otherPayload + "." + parts[1], .badSignature, "contenu modifié (autre nom) refusé")
        refused(makeKey(name: "X", signer: Curve25519.Signing.PrivateKey()), .badSignature, "clé signée par une autre clé privée refusée")
        refused(makeKey(name: "X", product: "autre-produit"), .wrongProduct, "clé d'un autre produit refusée")
        refused("n'importe quoi", .malformed, "clé malformée refusée")
        refused(valid, .publicKeyMissing, "clé publique vide : aucune clé ne peut être validée", publicKey: "")
        check(licensePublicKeyBase64.isEmpty || (try? LicenseCore.verify(key: valid, publicKeyBase64: licensePublicKeyBase64)) == nil,
              "la clé de test n'est pas acceptée par la clé publique embarquée")

        // État calculé (fonction pure).
        check(LicenseCore.state(isDemoBuild: false, license: nil, launches: 999) == .full, "compilation normale : aucune limite")
        check(LicenseCore.state(isDemoBuild: true, license: nil, launches: 1) == .demo(remaining: 19), "démo : 1re ouverture, 19 restantes")
        check(LicenseCore.state(isDemoBuild: true, license: nil, launches: 20) == .demo(remaining: 0), "démo : la 20e ouverture est encore complète")
        check(LicenseCore.state(isDemoBuild: true, license: nil, launches: 21) == .demoExpired, "démo : limite dépassée à la 21e ouverture")
        let payload = LicensePayload(n: "Troupe Démo", e: "", i: "2026-12-19", p: "seven-skies-manager")
        check(LicenseCore.state(isDemoBuild: true, license: payload, launches: 500) == .licensed("Troupe Démo"), "démo + licence : débloquée")

        // Compteur : maximum des deux emplacements, réécrit aux deux.
        LicenseManager.demoBuildOverride = true
        LicenseManager.publicKeyOverride = publicB64
        check(LicenseManager.launchCount() == 0, "compteur initial à 0")
        LicenseManager.recordLaunch(); LicenseManager.recordLaunch()
        check(LicenseManager.launchCount() == 2 && testDefaults.integer(forKey: LicenseCore.launchesDefaultsKey) == 2
              && scalarText(path, "SELECT value FROM app_meta WHERE key='demo_launches'") == "2",
              "2 ouvertures comptées dans les réglages ET dans la base")
        testDefaults.removeObject(forKey: LicenseCore.launchesDefaultsKey)
        check(LicenseManager.launchCount() == 2, "réglages effacés : le compteur de la base est conservé")
        try? Database.shared.setMetaValue(LicenseManager.launchesMetaKey, "1")
        testDefaults.set(7, forKey: LicenseCore.launchesDefaultsKey)
        check(LicenseManager.launchCount() == 7, "valeur retenue = maximum des deux emplacements")
        check(LicenseManager.recordLaunch() == 8 && scalarText(path, "SELECT value FROM app_meta WHERE key='demo_launches'") == "8",
              "incrément réécrit aux deux endroits")

        // Garde : seule la création de prestations est refusée une fois la limite dépassée.
        let db = Database.shared
        do {
            try db.addEvent(title: "Licence — avant limite", eventDate: "2027-09-01", venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: nil, totalAmount: 900, deposit: 300, status: "confirmed")
            check(true, "démo non expirée : création de prestation autorisée")
            testDefaults.set(LicenseCore.demoLaunchLimit + 1, forKey: LicenseCore.launchesDefaultsKey)
            check(LicenseManager.currentState == .demoExpired, "état expiré simulé")
            expectThrows("démo expirée : nouvelle prestation refusée") {
                try db.addEvent(title: "Licence — après limite", eventDate: "2027-09-02", venue: "", startTime: "", endTime: "",
                                venueAddress: "", clientID: nil, totalAmount: 100, deposit: 0, status: "pending")
            }
            check(try db.events().contains { $0.title == "Licence — avant limite" }, "démo expirée : lecture des prestations possible")
            let event = try db.events().first { $0.title == "Licence — avant limite" }!
            try db.updateEvent(id: event.id, title: "Licence — modifiée", eventDate: event.eventDate, venue: "Salle", startTime: "",
                               endTime: "", venueAddress: "", clientID: nil, totalAmount: 950, deposit: 300, status: "confirmed")
            check(true, "démo expirée : modification d'une prestation possible")
            try db.addStaffExpense(eventID: event.id, name: "Licence Tech", role: "", staffType: "occasional", fee: 100)
            let staffID = try db.staffAssignments(eventID: event.id).first!.id
            try db.updateStaffPayment(eventStaffID: staffID, paymentAmount: 100, note: "Espèces")
            check(true, "démo expirée : versements possibles")
            try db.updateEventStatus(id: event.id, status: "cancelled")
            try db.addEventRefund(eventID: event.id, amount: 100, note: "Virement")
            check(true, "démo expirée : remboursements possibles")
            let backup = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ssm-licence-backup-\(UUID().uuidString).sqlite")
            try db.backupDatabase(to: backup)
            check(FileManager.default.fileExists(atPath: backup.path), "démo expirée : sauvegarde possible")
            try? FileManager.default.removeItem(at: backup)

            // Activation : clé valide -> création de nouveau possible ; clé invalide refusée sans rien enregistrer.
            expectThrows("activation d'une clé invalide refusée") { try LicenseManager.activate(key: "abc.def") }
            check(LicenseManager.storedLicense() == nil, "clé invalide non enregistrée")
            try LicenseManager.activate(key: valid)
            check(LicenseManager.currentState == .licensed("Troupe Démo"), "clé valide activée : licence au nom du titulaire")
            try db.addEvent(title: "Licence — après activation", eventDate: "2027-09-03", venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: nil, totalAmount: 100, deposit: 0, status: "pending")
            check(true, "après activation : création de prestation de nouveau possible")
            testDefaults.set("altérée" + valid, forKey: LicenseCore.keyDefaultsKey)
            check(LicenseManager.currentState == .demoExpired, "clé enregistrée modifiée à la main : revérifiée et rejetée")
            LicenseManager.demoBuildOverride = false
            check(LicenseManager.currentState == .full, "compilation normale : jamais de limite, même compteur dépassé")
            try db.addEvent(title: "Licence — version complète", eventDate: "2027-09-04", venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: nil, totalAmount: 100, deposit: 0, status: "pending")
            check(true, "compilation normale : création de prestation possible")
        } catch {
            check(false, "licence : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
