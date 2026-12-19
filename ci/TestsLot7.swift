import Foundation
import AppKit
import PDFKit

extension RegressionTests {
    static func lot7(path: String) {
        print("\n== Lot 7 : sauvegardes, paramètres et contrat PDF")
        let db = Database.shared
        do {
            // Données propres à ce scénario
            try db.addClient(name: "Client Lot 7", phone: "", email: "", notes: "")
            try db.addArtist(name: "Artiste Lot 7", role: "Violon", phone: "", fee: 300)
            try db.addEvent(title: "Concert Lot 7", eventDate: "2027-09-01", venue: "Théâtre Démo",
                            startTime: "20:00", endTime: "22:00", venueAddress: "", clientID: nil,
                            totalAmount: 1200, deposit: 200, status: "confirmed")

            print("\n-- Sauvegarde à la demande")
            let folder = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("ssm-lot7-\(UUID().uuidString)", isDirectory: true)
            let copy = folder.appendingPathComponent("copie.sqlite")
            try db.backupDatabase(to: copy)
            check(FileManager.default.fileExists(atPath: copy.path), "fichier de sauvegarde créé")
            check(scalarText(copy.path, "PRAGMA integrity_check") == "ok", "sauvegarde intègre (integrity_check)")
            var sameCounts = true
            for table in ["artists", "clients", "events", "artist_fees", "event_staff", "artist_payments",
                          "staff_payments", "event_expenses", "equipment_rentals", "event_refunds"] {
                let original = scalarText(path, "SELECT COUNT(*) FROM \(table)")
                let backup = scalarText(copy.path, "SELECT COUNT(*) FROM \(table)")
                if original != backup { sameCounts = false; print("    écart sur \(table) : \(original) / \(backup)") }
            }
            check(sameCounts, "la sauvegarde contient le même nombre de lignes dans chaque table")
            check(scalarText(copy.path, "SELECT title FROM events WHERE title='Concert Lot 7'") == "Concert Lot 7",
                  "la sauvegarde contient les dernières données saisies")

            try db.addArtist(name: "Artiste ajouté après", role: "", phone: "", fee: 0)
            try db.backupDatabase(to: copy)
            check(scalarText(copy.path, "SELECT COUNT(*) FROM artists WHERE name='Artiste ajouté après'") == "1",
                  "une nouvelle sauvegarde remplace proprement l'ancienne copie")
            let leftovers = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".tmp") }
            check(leftovers.isEmpty, "aucun fichier temporaire laissé")
            expectThrows("sauvegarde sur la base en cours d'utilisation refusée") {
                try db.backupDatabase(to: URL(fileURLWithPath: db.databasePath))
            }

            print("\n-- Dossier et rotation des sauvegardes automatiques")
            check(db.backupFolderURL.lastPathComponent == "Sauvegardes"
                  && db.backupFolderURL.deletingLastPathComponent().path == URL(fileURLWithPath: db.databasePath).deletingLastPathComponent().path,
                  "dossier « Sauvegardes » placé à côté de la base")
            check(Database.isAutomaticBackupName("seven-skies-2026-12-18_093000.sqlite"), "nom de sauvegarde automatique reconnu")
            check(!Database.isAutomaticBackupName("seven-skies.sqlite"), "la base elle-même n'est jamais prise pour une sauvegarde")
            check(!Database.isAutomaticBackupName("seven-skies-2026-12-18.sqlite")
                  && !Database.isAutomaticBackupName("Sauvegarde-SevenSkies-2026-12-18_0930.sqlite")
                  && !Database.isAutomaticBackupName("seven-skies-2026-12-18_09300a.sqlite"),
                  "les sauvegardes manuelles et les noms approchants sont ignorés")
            let names = (1...20).map { String(format: "seven-skies-2026-11-%02d_120000.sqlite", $0) }
                + ["seven-skies.sqlite", "notes.txt", "Sauvegarde-SevenSkies-2026-11-01_1200.sqlite"]
            let toDelete = Database.automaticBackupsToDelete(names.shuffled(), keep: 14)
            check(toDelete.count == 6, "rotation : 6 sauvegardes à supprimer sur 20 (14 conservées)")
            check(toDelete == (1...6).map { String(format: "seven-skies-2026-11-%02d_120000.sqlite", $0) },
                  "rotation : ce sont les 6 plus anciennes")
            check(!toDelete.contains("seven-skies.sqlite") && !toDelete.contains("Sauvegarde-SevenSkies-2026-11-01_1200.sqlite"),
                  "rotation : la base et les sauvegardes manuelles ne sont jamais supprimées")
            check(Database.automaticBackupsToDelete(Array(names.prefix(5)), keep: 14).isEmpty, "rotation : rien à supprimer sous le seuil")
            check(Database.hasAutomaticBackup(forDay: "2026-11-03", in: names), "sauvegarde du jour détectée")
            check(!Database.hasAutomaticBackup(forDay: "2026-12-25", in: names), "aucune sauvegarde détectée pour un autre jour")

            print("\n-- Contrat PDF")
            guard let event = try db.events().first(where: { $0.title == "Concert Lot 7" }) else {
                check(false, "prestation du scénario introuvable"); return
            }
            let text = ContractDocument.text(for: event, bandName: "TROUPE DÉMO", terms: "Conditions de démonstration.")
            check(text.hasPrefix("TROUPE DÉMO"), "le nom de la troupe est en tête du contrat")
            check(text.contains("Conditions de démonstration.") && text.contains("Signature TROUPE DÉMO"),
                  "les mentions et la signature utilisent les paramètres")
            check(text.contains("Référence : SS-\(event.id)") && text.contains("Montant total : 1200.000 DT")
                  && text.contains("Acompte reçu : 200.000 DT") && text.contains("Solde restant : 1000.000 DT"),
                  "référence et conditions financières présentes")
            check(ContractSettings.defaultBandName == "SEVEN SKIES BAND", "nom par défaut inchangé (SEVEN SKIES BAND)")

            _ = NSApplication.shared
            let shortPDF = folder.appendingPathComponent("contrat-court.pdf")
            check(ContractDocument.writePDF(text: text, to: shortPDF), "PDF du contrat écrit")
            let shortPages = PDFDocument(url: shortPDF)?.pageCount ?? 0
            check(shortPages == 1, "contrat ordinaire : 1 page (obtenu : \(shortPages))")
            let longTerms = (1...120).map { "Article \($0) : condition de démonstration suffisamment longue pour occuper une ligne entière du contrat." }
                .joined(separator: "\n")
            let longPDF = folder.appendingPathComponent("contrat-long.pdf")
            check(ContractDocument.writePDF(text: ContractDocument.text(for: event, bandName: "TROUPE DÉMO", terms: longTerms), to: longPDF),
                  "PDF d'un contrat long écrit")
            let longDocument = PDFDocument(url: longPDF)
            let longPages = longDocument?.pageCount ?? 0
            check(longPages >= 2, "contrat long : texte poursuivi sur plusieurs pages (\(longPages) pages)")
            let lastPageText = longDocument?.page(at: max(0, longPages - 1))?.string ?? ""
            check(lastPageText.contains("Date : ____"), "la fin du contrat (signatures) figure bien dans le PDF")
            if let page = longDocument?.page(at: 0) {
                let size = page.bounds(for: .mediaBox).size
                check(abs(size.width - 595.28) < 1 && abs(size.height - 841.89) < 1, "format A4")
            }
        } catch {
            check(false, "erreur inattendue (lot 7) : \(error.localizedDescription)")
        }
    }
}
