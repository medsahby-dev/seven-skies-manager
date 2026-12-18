// Tests de non-régression de la couche données de Seven Skies Manager.
// Compilés AVEC la source de l'application (son @main est retiré pour l'occasion, voir run_regression_tests.sh).
// Exécutés exclusivement sur une base de démonstration désignée par SEVEN_SKIES_DB_PATH.
import Foundation
import SQLite3

@main
struct RegressionTests {
    static var failures = 0
    static var passes = 0

    static func check(_ condition: Bool, _ label: String) {
        if condition { passes += 1; print("  OK    \(label)") }
        else { failures += 1; print("  ÉCHEC \(label)") }
    }

    static func expectThrows(_ label: String, _ block: () throws -> Void) {
        do { try block(); check(false, label + " (aucune erreur levée)") }
        catch { check(true, label + " — « \(error.localizedDescription) »") }
    }

    static func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

    // Lecture directe, par une seconde connexion, des valeurs que l'interface n'expose pas (statuts, compteurs).
    static func scalarText(_ path: String, _ sql: String) -> String {
        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return "<ouverture impossible>" }
        defer { sqlite3_close(db) }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return "<requête invalide>" }
        defer { sqlite3_finalize(st) }
        guard sqlite3_step(st) == SQLITE_ROW, let text = sqlite3_column_text(st, 0) else { return "" }
        return String(cString: text)
    }

    static func main() {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["SEVEN_SKIES_DB_PATH"], !path.isEmpty else {
            print("SEVEN_SKIES_DB_PATH absent : refus de lancer les tests (protection de la base réelle).")
            exit(2)
        }
        let mode = CommandLine.arguments.dropFirst().first ?? "run"
        let db = Database.shared
        do { try db.initialize() } catch { print("Initialisation impossible : \(error)"); exit(1) }
        check(db.isUsingCustomDatabasePath, "base de test utilisée, pas la base réelle")
        check(db.databasePath == (path as NSString).expandingTildeInPath, "chemin de base = \(db.databasePath)")

        switch mode {
        case "verify": verifyPersistence(path: path)
        case "extra": runExtraScenarios(path: path)   // base distincte : voir ci/ExtraTests.swift
        default: runScenario(path: path)
        }

        print("\nRésultat : \(passes) réussi(s), \(failures) échec(s)")
        exit(failures == 0 ? 0 : 1)
    }

    static func runScenario(path: String) {
        let db = Database.shared
        do {
            print("\n== Clients, artistes, prestations")
            try db.addClient(name: "Client Démo", phone: "20000000", email: "demo@example.com", notes: "")
            let clientID = try db.addOrFindClient(name: "  client démo ")
            check(try db.clients().count == 1, "addOrFindClient retrouve le client existant (casse et espaces)")
            try db.addArtist(name: "Chanteur Démo", role: "Chant", phone: "", fee: 400)
            try db.addArtist(name: "Musicien Démo", role: "Oud", phone: "", fee: 250)
            let artists = try db.artists()
            check(artists.count == 2, "2 artistes enregistrés")
            let singer = artists.first { $0.name == "Chanteur Démo" }!
            let musician = artists.first { $0.name == "Musicien Démo" }!

            try db.addEvent(title: "Mariage A", eventDate: "2027-06-14", venue: "Salle Démo",
                            startTime: "21:00", endTime: "02:00", venueAddress: "Sfax",
                            clientID: clientID, totalAmount: 3000, deposit: 500, status: "confirmed")
            try db.addEvent(title: "Soirée B (même nuit)", eventDate: "2027-06-15", venue: "Hôtel Démo",
                            startTime: "01:00", endTime: "03:00", venueAddress: "",
                            clientID: nil, totalAmount: 1500, deposit: 0, status: "pending")
            let events = try db.events()
            let eventA = events.first { $0.title == "Mariage A" }!
            let eventB = events.first { $0.title.hasPrefix("Soirée B") }!
            check(eventA.balance == 2500, "solde de la prestation = total − acompte")
            check(try db.clientEvents(clientID: clientID).count == 1, "historique client : 1 prestation")

            print("\n== Cachets et paiements artistes")
            try db.addArtistFee(eventID: eventA.id, artistID: singer.id, artistName: singer.name,
                                defaultFee: 400, agreedFee: 500, paidAmount: 100)
            var fee = try db.eventArtistFees(eventID: eventA.id).first { $0.artistID == singer.id }!
            check(near(fee.paidAmount, 100) && near(fee.remaining, 400), "affectation avec paiement initial : payé 100, reste 400")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(fee.id)") == "partial", "statut partial")
            check(scalarText(path, "SELECT COUNT(*) FROM artist_payments WHERE artist_fee_id=\(fee.id)") == "1", "paiement initial tracé dans l'historique")

            expectThrows("conflit d'horaire détecté (prestation après minuit)") {
                try db.addArtistFee(eventID: eventB.id, artistID: singer.id, artistName: singer.name,
                                    defaultFee: 400, agreedFee: 400, paidAmount: 0)
            }
            check(scalarText(path, "SELECT COUNT(*) FROM artist_fees WHERE event_id=\(eventB.id)") == "0", "aucun cachet créé après le conflit")
            expectThrows("cachet négatif refusé") {
                try db.addArtistFee(eventID: eventA.id, artistID: musician.id, artistName: musician.name,
                                    defaultFee: 250, agreedFee: -10, paidAmount: 0)
            }

            try db.updateArtistFeePayment(id: fee.id, paymentAmount: 400, note: "Espèces")
            fee = try db.eventArtistFees(eventID: eventA.id).first { $0.id == fee.id }!
            check(near(fee.remaining, 0), "paiement complet : reste 0")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(fee.id)") == "paid", "statut paid")
            check(scalarText(path, "SELECT note FROM artist_payments WHERE artist_fee_id=\(fee.id) ORDER BY id DESC LIMIT 1") == "Espèces",
                  "note du versement artiste conservée")

            print("\n== Trop-perçus (option A)")
            try db.updateArtistFeePayment(id: fee.id, paymentAmount: 50, note: "Prime")
            fee = try db.eventArtistFees(eventID: eventA.id).first { $0.id == fee.id }!
            check(near(fee.overpayment, 50), "versement au-delà du cachet : trop-perçu 50")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(fee.id)") == "overpaid", "statut overpaid")
            let record = try db.remunerationRecords().first { $0.source == "artist" && $0.sourceID == fee.id }!
            check(near(record.overpayment, 50) && near(record.remaining, 0), "module Rémunérations : trop-perçu 50, reste 0")
            check(near(db.eventCostTotals(eventID: eventA.id).artists, 550), "charges artistes = montant versé (550) quand il dépasse le cachet")
            check(scalarText(path, "SELECT printf('%.2f', SUM(amount)) FROM artist_payments WHERE artist_fee_id=\(fee.id)") == "550.00",
                  "somme de l'historique = montant payé (pas de double comptabilisation)")

            print("\n== Modification du cachet")
            expectThrows("motif obligatoire") { try db.updateArtistAgreedFee(id: fee.id, newFee: 600, note: "   ") }
            try db.updateArtistAgreedFee(id: fee.id, newFee: 600, note: "Ajout d'un set")
            fee = try db.eventArtistFees(eventID: eventA.id).first { $0.id == fee.id }!
            check(near(fee.remaining, 50) && near(fee.overpayment, 0), "hausse du cachet : trop-perçu résorbé, reste 50")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(fee.id)") == "partial", "statut repassé à partial")
            try db.updateArtistAgreedFee(id: fee.id, newFee: 500, note: "Set annulé")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(fee.id)") == "overpaid", "baisse sous le payé : overpaid")
            let history = try db.artistFeeHistory(id: fee.id)
            check(history.filter { $0.entryType == "Modification du cachet" }.count == 2, "2 modifications tracées dans l'historique")
            check(history.filter { $0.entryType == "Paiement" }.count == 3, "3 paiements tracés dans l'historique")

            print("\n== Personnel")
            try db.addStaffExpense(eventID: eventA.id, name: "Technicien Démo", role: "Son", staffType: "occasional", fee: 200)
            let staffID = Int(scalarText(path, "SELECT id FROM event_staff WHERE staff_name='Technicien Démo'")) ?? -1
            try db.updateStaffPayment(eventStaffID: staffID, paymentAmount: 120, note: "Avance")
            check(scalarText(path, "SELECT payment_status FROM event_staff WHERE id=\(staffID)") == "partial", "staff : versement partiel")
            try db.updateStaffPayment(eventStaffID: staffID, paymentAmount: 100, note: "Solde + transport")
            check(scalarText(path, "SELECT payment_status FROM event_staff WHERE id=\(staffID)") == "overpaid", "staff : trop-perçu accepté")
            check(near(db.eventCostTotals(eventID: eventA.id).staff, 220), "charges staff = 220 (versé > convenu)")
            expectThrows("staff : versement nul refusé") { try db.updateStaffPayment(eventStaffID: staffID, paymentAmount: 0, note: "") }

            print("\n== Paiement groupé (tout ou rien)")
            try db.addArtistFee(eventID: eventA.id, artistID: musician.id, artistName: musician.name,
                                defaultFee: 250, agreedFee: 250, paidAmount: 0)
            let musicianFeeID = try db.eventArtistFees(eventID: eventA.id).first { $0.artistID == musician.id }!.id
            let paymentsBefore = scalarText(path, "SELECT (SELECT COUNT(*) FROM artist_payments)+(SELECT COUNT(*) FROM staff_payments)")
            expectThrows("lot contenant un montant invalide refusé") {
                try db.recordRemunerationBatchPayments([
                    RemunerationBatchPayment(id: "a", source: "artist", sourceID: musicianFeeID, amount: 100, note: "Lot"),
                    RemunerationBatchPayment(id: "b", source: "staff", sourceID: staffID, amount: 0, note: "Lot")
                ])
            }
            check(scalarText(path, "SELECT (SELECT COUNT(*) FROM artist_payments)+(SELECT COUNT(*) FROM staff_payments)") == paymentsBefore,
                  "lot refusé : aucun versement partiel enregistré (annulation complète)")
            try db.recordRemunerationBatchPayments([
                RemunerationBatchPayment(id: "a", source: "artist", sourceID: musicianFeeID, amount: 300, note: "Lot décembre")
            ])
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(musicianFeeID)") == "overpaid", "lot avec dépassement : overpaid")

            print("\n== Dépenses et locations")
            try db.addExpense(eventID: eventA.id, category: "Transport", description: "Minibus", supplier: "Démo", amount: 180, paymentStatus: "paid")
            try db.addRentalExpense(eventID: eventA.id, supplier: "Sono Démo", equipment: "Sonorisation complète", rental: 400, delivery: 50, installation: 30)
            let totals = db.eventCostTotals(eventID: eventA.id)
            check(near(totals.expenses, 180), "dépenses = 180")
            check(near(totals.rentals, 480), "location = 400 + 50 + 30")

            print("\n== Modification de prestation et remboursements")
            // La soirée B est déplacée à une autre date, le musicien y est affecté, puis on tente de la ramener en conflit.
            try db.updateEvent(id: eventB.id, title: eventB.title, eventDate: "2027-06-20", venue: eventB.venue,
                               startTime: "21:00", endTime: "23:00", venueAddress: "", clientID: nil,
                               totalAmount: 1500, deposit: 0, status: "pending")
            try db.addArtistFee(eventID: eventB.id, artistID: musician.id, artistName: musician.name,
                                defaultFee: 250, agreedFee: 0, paidAmount: 0)
            expectThrows("modification de prestation refusée si elle crée un conflit d'horaire") {
                try db.updateEvent(id: eventB.id, title: eventB.title, eventDate: "2027-06-14", venue: eventB.venue,
                                   startTime: "22:00", endTime: "23:30", venueAddress: "", clientID: nil,
                                   totalAmount: 1500, deposit: 0, status: "pending")
            }
            check(try db.events().first { $0.id == eventB.id }!.eventDate == "2027-06-20", "prestation inchangée après le refus")
            expectThrows("remboursement refusé pour une prestation non annulée") {
                try db.addEventRefund(eventID: eventA.id, amount: 100, note: "")
            }
            try db.updateEventStatus(id: eventA.id, status: "cancelled")
            try db.addEventRefund(eventID: eventA.id, amount: 200, note: "Virement")
            check(try db.eventRefunds(eventID: eventA.id).count == 1, "remboursement enregistré")
            check(near(try db.events().first { $0.id == eventA.id }!.deposit, 300), "acompte conservé 500 → 300")
            check(near(try db.totalRefunds(), 200), "total des remboursements = 200")
            expectThrows("remboursement supérieur à l'acompte refusé") {
                try db.addEventRefund(eventID: eventA.id, amount: 400, note: "")
            }

            check(scalarText(path, "PRAGMA integrity_check") == "ok", "intégrité SQLite")
            check(scalarText(path, "PRAGMA foreign_key_check") == "", "aucune clé étrangère orpheline")
            check(scalarText(path, """
                SELECT COUNT(*) FROM artist_fees af
                WHERE abs(af.paid_amount - (SELECT COALESCE(SUM(amount),0) FROM artist_payments p WHERE p.artist_fee_id = af.id)) > 0.001
                """) == "0", "artistes : paid_amount = somme des versements, partout")
            check(scalarText(path, """
                SELECT COUNT(*) FROM event_staff es
                WHERE abs(es.paid_amount - (SELECT COALESCE(SUM(amount),0) FROM staff_payments p WHERE p.event_staff_id = es.id)) > 0.001
                """) == "0", "staff : paid_amount = somme des versements, partout")
        } catch {
            check(false, "erreur inattendue : \(error.localizedDescription)")
        }
    }

    // Deuxième exécution, nouveau processus : les données de la première doivent être là, inchangées.
    static func verifyPersistence(path: String) {
        print("\n== Conservation des données après fermeture et réouverture")
        do {
            check(try Database.shared.artists().count == 2, "artistes conservés")
            check(try Database.shared.clients().count == 1, "clients conservés")
            check(try Database.shared.events().count == 2, "prestations conservées")
            check(scalarText(path, "SELECT COUNT(*) FROM artist_payments") == "4", "versements artistes conservés (4)")
            check(scalarText(path, "SELECT COUNT(*) FROM staff_payments") == "2", "versements staff conservés (2)")
            check(scalarText(path, "SELECT COUNT(*) FROM artist_fee_changes") == "2", "historique des cachets conservé (2)")
            check(scalarText(path, "SELECT COUNT(*) FROM event_refunds") == "1", "remboursement conservé")
        } catch {
            check(false, "erreur inattendue : \(error.localizedDescription)")
        }
    }
}
