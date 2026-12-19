import Foundation
import SQLite3

extension RegressionTests {
    // Exécuté EN DERNIER : vide la base de démonstration des scénarios complémentaires.
    static func testsReset(path: String) {
        print("\n== Repartir d'une base vide")
        let db = Database.shared
        do {
            try db.addArtist(name: "RZ Artiste", role: "", phone: "", fee: 100)
            try db.addEvent(title: "RZ Prestation", eventDate: "2031-06-01", venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: nil, totalAmount: 1000, deposit: 100, status: "confirmed")
            let before = try db.createDocument(type: .quote, eventID: nil, clientName: "RZ", amount: 10, year: 2031)
            try db.setMetaValue("rz_conserve", "oui")
            let tablesBefore = try db.userTables()
            let eventsBefore = scalarText(path, "SELECT COUNT(*) FROM events")

            let result = try db.resetToEmptyDatabase()
            check(FileManager.default.fileExists(atPath: result.archiveURL.path), "archive créée : \(result.archiveURL.lastPathComponent)")
            check(result.archiveURL.lastPathComponent.hasPrefix("archive-avant-reinitialisation-"), "nom d'archive hors rotation automatique")
            check(scalarText(result.archiveURL.path, "PRAGMA integrity_check") == "ok", "archive intègre")
            check(scalarText(result.archiveURL.path, "SELECT COUNT(*) FROM events") == eventsBefore, "archive : toutes les prestations conservées")
            check(try db.userTables() == tablesBefore, "schéma intact (mêmes tables)")
            check(scalarText(path, "SELECT COUNT(*) FROM events") == "0" && scalarText(path, "SELECT COUNT(*) FROM artists") == "0"
                  && scalarText(path, "SELECT COUNT(*) FROM artist_payments") == "0" && scalarText(path, "SELECT COUNT(*) FROM documents") == "0",
                  "données métier vidées")
            check(try db.metaValue("rz_conserve") == "oui", "métadonnées internes conservées (licence, démo)")
            check(!result.clearedTables.contains("app_meta"), "app_meta jamais vidée")
            let after = try db.createDocument(type: .quote, eventID: nil, clientName: "RZ", amount: 10, year: 2031)
            check(after > before && after.hasPrefix("DEV-2031-"), "numérotation continue après remise à zéro : \(before) → \(after)")
            try db.addEvent(title: "RZ Nouvelle", eventDate: "2031-07-01", venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: nil, totalAmount: 500, deposit: 0, status: "pending")
            check(try db.events().count == 1, "la base vidée accepte de nouvelles données")
            check(scalarText(path, "PRAGMA integrity_check") == "ok", "base intègre après remise à zéro")
        } catch {
            check(false, "remise à zéro : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
