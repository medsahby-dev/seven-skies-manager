import Foundation
import SQLite3

extension RegressionTests {
    static func testsEcheancier(path: String) {
        print("\n== Échéancier client")
        let db = Database.shared
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        func day(_ key: String) -> Date { parser.date(from: key)! }
        func event(_ title: String) throws -> MusicEvent { try db.events().first { $0.title == title }! }
        do {
            try db.addClient(name: "EC Client", phone: "", email: "", notes: "")
            let clientID = try db.clients().first { $0.name == "EC Client" }!.id

            print("-- Acompte à la création et encaissements successifs")
            try db.addEvent(title: "EC Mariage", eventDate: "2032-06-20", venue: "", startTime: "21:00", endTime: "02:00",
                            venueAddress: "", clientID: clientID, totalAmount: 3000, deposit: 500, status: "confirmed")
            var mariage = try event("EC Mariage")
            var payments = try db.clientPayments(eventID: mariage.id)
            check(payments.count == 1 && near(payments[0].amount, 500) && payments[0].note == "Acompte à la réservation",
                  "création avec acompte : un encaissement « Acompte à la réservation »")
            check(near(mariage.deposit, 500), "acompte reçu = 500")
            try db.recordClientPayment(eventID: mariage.id, amount: 1000, method: "Virement", note: "Complément", paidOn: "2032-03-01")
            mariage = try event("EC Mariage")
            check(near(mariage.deposit, 1500), "encaissement de 1000 : acompte reçu = 1500")
            check(try db.clientLedger(eventID: mariage.id).legacyDeposit < 0.001, "aucun acompte antérieur à l'échéancier")

            print("-- Trop-perçu (option A)")
            expectThrows("dépassement du solde refusé sans confirmation") {
                try db.recordClientPayment(eventID: mariage.id, amount: 2000, method: "Espèces", note: "", paidOn: "2032-04-01")
            }
            check(near(try event("EC Mariage").deposit, 1500), "acompte inchangé après le refus")
            try db.recordClientPayment(eventID: mariage.id, amount: 1600, method: "Espèces", note: "Saisie erronée",
                                       paidOn: "2032-04-01", allowOverpayment: true)
            check(near(try event("EC Mariage").deposit, 3100), "dépassement confirmé : acompte reçu = 3100")

            print("-- Annulation tracée d'un encaissement")
            payments = try db.clientPayments(eventID: mariage.id)
            let wrong = payments.first { near($0.amount, 1600) }!
            expectThrows("annulation sans motif refusée") { try db.cancelClientPayment(paymentID: wrong.id, reason: "  ") }
            try db.cancelClientPayment(paymentID: wrong.id, reason: "Erreur de saisie")
            mariage = try event("EC Mariage")
            check(near(mariage.deposit, 1500), "annulation : acompte reçu revenu à 1500")
            payments = try db.clientPayments(eventID: mariage.id)
            check(payments.count == 3 && payments.first { $0.id == wrong.id }!.cancelled, "encaissement annulé conservé et marqué")
            check(try db.clientLedger(eventID: mariage.id).entries.contains { $0.kind == .cancelledPayment && $0.cancelReason == "Erreur de saisie" },
                  "historique : annulation visible avec son motif")
            expectThrows("double annulation refusée") { try db.cancelClientPayment(paymentID: wrong.id, reason: "Encore") }
            check(scalarText(path, "SELECT printf('%.3f', SUM(amount)) FROM client_payments WHERE event_id=\(mariage.id) AND cancelled=0") == "1500.000",
                  "acompte reçu = somme des encaissements non annulés")
            expectThrows("montant nul refusé") {
                try db.recordClientPayment(eventID: mariage.id, amount: 0, method: "", note: "", paidOn: "2032-04-02")
            }
            expectThrows("date invalide refusée") {
                try db.recordClientPayment(eventID: mariage.id, amount: 10, method: "", note: "", paidOn: "2032-02-30")
            }

            print("-- Modification de prestation avec échéancier")
            expectThrows("modification de l'acompte refusée (géré par l'échéancier)") {
                try db.updateEvent(id: mariage.id, title: mariage.title, eventDate: mariage.eventDate, venue: "", startTime: "21:00",
                                   endTime: "02:00", venueAddress: "", clientID: clientID, totalAmount: 3000, deposit: 2000, status: "confirmed")
            }
            try db.updateEvent(id: mariage.id, title: "EC Mariage (modifié)", eventDate: mariage.eventDate, venue: "Salle EC", startTime: "21:00",
                               endTime: "02:00", venueAddress: "", clientID: clientID, totalAmount: 3200, deposit: 1500, status: "confirmed")
            check(try event("EC Mariage (modifié)").venue == "Salle EC", "les autres champs restent modifiables")

            print("-- Échéances prévues et statuts")
            try db.addEvent(title: "EC Échéancier", eventDate: "2032-09-10", venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: clientID, totalAmount: 4000, deposit: 0, status: "confirmed")
            let plan = try event("EC Échéancier")
            check(try !db.hasClientSchedule(eventID: plan.id), "acompte nul : aucun encaissement créé")
            try db.addClientInstallment(eventID: plan.id, dueOn: "2032-05-01", amount: 1000, note: "Acompte")
            try db.addClientInstallment(eventID: plan.id, dueOn: "2032-07-01", amount: 1000, note: "Complément")
            try db.addClientInstallment(eventID: plan.id, dueOn: "2032-09-01", amount: 2000, note: "Solde")
            expectThrows("échéance à date invalide refusée") {
                try db.addClientInstallment(eventID: plan.id, dueOn: "01/09/2032", amount: 100, note: "")
            }
            try db.recordClientPayment(eventID: plan.id, amount: 1500, method: "Espèces", note: "", paidOn: "2032-05-01")
            var lines = try db.installmentLines(eventID: plan.id, today: day("2032-06-15"))
            check(lines.map { $0.status } == [.paid, .partial, .upcoming], "au 15/06 : réglée, partielle, à venir")
            check(near(lines[1].remaining, 500), "échéance partielle : reste 500")
            lines = try db.installmentLines(eventID: plan.id, today: day("2032-07-15"))
            check(lines.map { $0.status } == [.paid, .overdue, .upcoming], "au 15/07 : réglée, en retard, à venir")
            expectThrows("acompte non modifiable dès qu'une échéance existe") {
                try db.updateEvent(id: plan.id, title: plan.title, eventDate: plan.eventDate, venue: "", startTime: "20:00", endTime: "23:00",
                                   venueAddress: "", clientID: clientID, totalAmount: 4000, deposit: 0, status: "confirmed")
            }

            let late = try db.installmentAlerts(today: day("2032-07-15")).filter { $0.eventID == plan.id }
            check(late.count == 1 && late[0].daysUntil == -14 && near(late[0].remaining, 500), "alerte : complément en retard de 14 jours, reste 500")
            let soon = try db.installmentAlerts(today: day("2032-08-28")).filter { $0.eventID == plan.id }
            check(soon.contains { $0.dueOn == "2032-09-01" && $0.daysUntil == 4 }, "alerte : solde dans 4 jours")
            let snapshot = try db.dashboardSnapshot(today: day("2032-07-15"))
            check(snapshot.alerts.contains { $0.message.hasPrefix("Échéance en retard") && $0.message.contains("EC Échéancier") && $0.eventID == plan.id },
                  "tableau de bord : « Échéance en retard » affichée")
            let solde = try db.clientInstallments(eventID: plan.id).first { $0.note == "Solde" }!
            try db.removeClientInstallment(id: solde.id)
            check(try db.clientInstallments(eventID: plan.id).count == 2, "échéance retirée (aucun encaissement touché)")
            check(near(try event("EC Échéancier").deposit, 1500), "acompte inchangé après retrait d'une échéance")

            print("-- Prestation annulée")
            try db.addEvent(title: "EC Annulée", eventDate: "2032-10-01", venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: clientID, totalAmount: 1000, deposit: 0, status: "cancelled")
            let cancelled = try event("EC Annulée")
            expectThrows("encaissement refusé sur une prestation annulée") {
                try db.recordClientPayment(eventID: cancelled.id, amount: 100, method: "", note: "", paidOn: "2032-04-01")
            }
            expectThrows("échéance refusée sur une prestation annulée") {
                try db.addClientInstallment(eventID: cancelled.id, dueOn: "2032-09-01", amount: 100, note: "")
            }

            print("-- Acompte antérieur à l'échéancier (prestation ancienne)")
            try db.addEvent(title: "EC Ancienne", eventDate: "2032-11-01", venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: clientID, totalAmount: 2000, deposit: 0, status: "confirmed")
            let old = try event("EC Ancienne")
            // Simule une prestation créée avant la version 0.11 : acompte présent sans encaissement détaillé.
            var writer: OpaquePointer?
            if sqlite3_open_v2(path, &writer, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK {
                sqlite3_exec(writer, "UPDATE events SET deposit = 700 WHERE id = \(old.id)", nil, nil, nil)
            }
            sqlite3_close(writer)
            var ledger = try db.clientLedger(eventID: old.id)
            check(near(ledger.legacyDeposit, 700) && ledger.entries.first?.kind == .legacyDeposit,
                  "ligne « Acompte enregistré avant l'échéancier » calculée (700)")
            check(scalarText(path, "SELECT COUNT(*) FROM client_payments WHERE event_id=\(old.id)") == "0", "rien n'est écrit pour l'acompte ancien")
            try db.recordClientPayment(eventID: old.id, amount: 300, method: "Chèque", note: "", paidOn: "2032-05-10")
            try db.updateEventStatus(id: old.id, status: "cancelled")
            try db.addEventRefund(eventID: old.id, amount: 200, note: "Virement")
            ledger = try db.clientLedger(eventID: old.id)
            check(near(try event("EC Ancienne").deposit, 800), "acompte reçu : 700 + 300 − 200 = 800")
            check(near(ledger.legacyDeposit, 700), "acompte ancien toujours 700 (= reçu − encaissements + remboursements)")
            check(ledger.entries.contains { $0.kind == .refund && near($0.amount, -200) }, "remboursement affiché en négatif")

            check(scalarText(path, "PRAGMA integrity_check") == "ok", "échéancier : intégrité SQLite")
            check(scalarText(path, "PRAGMA foreign_key_check") == "", "échéancier : aucune clé étrangère orpheline")
        } catch {
            check(false, "échéancier : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
