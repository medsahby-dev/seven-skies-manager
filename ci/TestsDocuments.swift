import Foundation
import AppKit
import PDFKit

extension RegressionTests {
    static func testsDocuments(path: String) {
        print("\n== Documents : registre numéroté et rendu PDF")
        let db = Database.shared
        do {
            try db.addClient(name: "Client Documents", phone: "", email: "", notes: "")
            let clientID = try db.addOrFindClient(name: "Client Documents")
            try db.addEvent(title: "Mariage Documents", eventDate: "2027-10-02", venue: "Salle Doc",
                            startTime: "21:00", endTime: "01:00", venueAddress: "Sousse", clientID: clientID,
                            totalAmount: 2750.5, deposit: 500.25, status: "confirmed")
            let event = try db.events().first { $0.title == "Mariage Documents" }!

            print("\n-- Numérotation")
            let q1 = try db.createDocument(type: .quote, eventID: event.id, clientName: event.clientName, amount: event.totalAmount, year: 2027)
            let q2 = try db.createDocument(type: .quote, eventID: event.id, clientName: event.clientName, amount: event.totalAmount, year: 2027)
            let r1 = try db.createDocument(type: .depositReceipt, eventID: event.id, clientName: event.clientName, amount: event.deposit, year: 2027)
            let q2028 = try db.createDocument(type: .quote, eventID: event.id, clientName: event.clientName, amount: 0, year: 2028)
            check(q1 == "DEV-2027-0001" && q2 == "DEV-2027-0002", "devis numérotés en séquence (\(q1), \(q2))")
            check(r1 == "RAC-2027-0001", "séquence propre à chaque type (\(r1))")
            check(q2028 == "DEV-2028-0001", "séquence propre à chaque année (\(q2028))")
            let p1 = try db.createDocument(type: .paymentReceipt, eventID: event.id, clientName: event.clientName, amount: 1000, year: 2027)
            let c1 = try db.createDocument(type: .contract, eventID: event.id, clientName: event.clientName, amount: event.totalAmount, year: 2027)
            let s1 = try db.createDocument(type: .summary, eventID: event.id, clientName: event.clientName, amount: event.totalAmount, year: 2027)
            check(p1 == "REC-2027-0001" && c1 == "CTR-2027-0001" && s1 == "RCP-2027-0001", "préfixes REC, CTR et RCP")
            check(scalarText(path, "SELECT COUNT(*) = COUNT(DISTINCT number) FROM documents") == "1", "numéros uniques")
            expectThrows("montant négatif refusé") {
                try db.createDocument(type: .quote, eventID: event.id, clientName: "", amount: -1, year: 2027)
            }

            print("\n-- Annulation")
            let first = try db.documents(search: q1).first { $0.number == q1 }!
            expectThrows("annulation sans motif refusée") { try db.cancelDocument(id: first.id, reason: "  ") }
            try db.cancelDocument(id: first.id, reason: "Erreur de montant")
            let cancelled = try db.documents(search: q1).first { $0.number == q1 }!
            check(cancelled.cancelled && cancelled.note.contains("Annulé : Erreur de montant"), "document annulé avec son motif")
            check(cancelled.number == q1, "numéro conservé après annulation")
            expectThrows("double annulation refusée") { try db.cancelDocument(id: first.id, reason: "encore") }
            let q3 = try db.createDocument(type: .quote, eventID: event.id, clientName: event.clientName, amount: 1, year: 2027)
            check(q3 == "DEV-2027-0003", "numéro annulé jamais réutilisé (\(q3))")

            print("\n-- Filtres")
            check(try db.documents(type: .quote).filter { $0.eventID == event.id }.count == 4, "filtre par type : 4 devis")
            check(try db.documents(search: "RAC-2027").count == 1, "recherche par numéro")
            check(try db.documents(search: "client documents").count >= 7, "recherche par client (casse ignorée)")
            check(try db.documents(type: .summary, search: "mariage documents").count == 1, "type + recherche par prestation")

            print("\n-- Rendu texte (montants à 3 décimales)")
            let costs = db.eventCostTotals(eventID: event.id)
            let issued = Date(timeIntervalSince1970: 1_800_000_000)
            func render(_ type: DocumentType, _ number: String, amount: Double = 0) -> String {
                DocumentRenderer.text(type: type, number: number, event: event, costs: costs, amount: amount,
                                      issuedOn: issued, bandName: "TROUPE DOC", terms: "Conditions doc.")
            }
            let quote = render(.quote, q2)
            check(quote.hasPrefix("TROUPE DOC") && quote.contains("N° \(q2)") && quote.contains("2750.500 DT")
                  && quote.contains("Ce document n'est pas une facture.") && quote.contains("valable 30 jours"),
                  "devis : en-tête, numéro, montant, validité, mention « pas une facture »")
            let deposit = render(.depositReceipt, r1)
            check(deposit.contains("500.250 DT") && deposit.contains("2250.250 DT"), "reçu d'acompte : acompte et solde")
            let payment = render(.paymentReceipt, p1, amount: 1000)
            check(payment.contains("1000.000 DT") && payment.contains("Solde restant après ce paiement : 1250.250 DT"),
                  "reçu de paiement : montant et solde restant")
            let contract = render(.contract, c1)
            check(contract.contains("Document n° \(c1)") && contract.contains("CONTRAT / BON DE RÉSERVATION")
                  && contract.contains("Montant total : 2750.500 DT"), "contrat : texte existant numéroté")
            let summary = render(.summary, s1)
            check(summary.contains("CHARGES") && summary.contains("RÉSULTAT PROVISOIRE") && summary.contains("2750.500 DT"),
                  "récapitulatif financier")

            print("\n-- PDF et emplacement")
            let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ssm-docs-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("\(q2).pdf")
            check(DocumentRenderer.writePDF(text: quote, to: url), "PDF du devis écrit")
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
            check(size > 0, "PDF non vide (\(size) octets)")
            check((PDFDocument(url: url)?.pageCount ?? 0) >= 1, "PDF lisible (au moins une page)")
            let second = try db.documents(search: q2).first { $0.number == q2 }!
            check(!second.fileExists, "avant enregistrement : fichier introuvable signalé")
            try db.updateDocumentFilePath(id: second.id, path: url.path)
            let saved = try db.documents(search: q2).first { $0.number == q2 }!
            check(saved.filePath == url.path && saved.fileExists, "emplacement du PDF enregistré")
            expectThrows("emplacement d'un document inexistant refusé") { try db.updateDocumentFilePath(id: 999_999, path: "/tmp/x.pdf") }
            try? FileManager.default.removeItem(at: folder)
            check(scalarText(path, "PRAGMA integrity_check") == "ok", "documents : intégrité SQLite")
        } catch {
            check(false, "documents : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
