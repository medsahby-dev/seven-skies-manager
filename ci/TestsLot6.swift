import Foundation

// Lot 6 : prestation remboursée protégée, corrections tracées des versements, charges utilisées par Finances.
// S'exécute sur la base des scénarios complémentaires : toutes les vérifications portent sur les lignes créées ici.
extension RegressionTests {
    static func lot6(path: String) {
        print("\n== Lot 6")
        let db = Database.shared
        do {
            check(scalarText(path, "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='remuneration_corrections'") == "1",
                  "lot 6 : table remuneration_corrections créée (migration additive)")

            try db.addClient(name: "Client Lot6", phone: "", email: "", notes: "")
            let clientID = try db.addOrFindClient(name: "Client Lot6")
            try db.addArtist(name: "Artiste Lot6", role: "Violon", phone: "", fee: 300)
            let artist = try db.artists().first { $0.name == "Artiste Lot6" }!
            try db.addEvent(title: "Prestation Lot6", eventDate: "2027-09-10", venue: "Salle Lot6",
                            startTime: "21:00", endTime: "23:00", venueAddress: "",
                            clientID: clientID, totalAmount: 2000, deposit: 600, status: "confirmed")
            let event = try db.events().first { $0.title == "Prestation Lot6" }!
            try db.addArtistFee(eventID: event.id, artistID: artist.id, artistName: artist.name,
                                defaultFee: 300, agreedFee: 300, paidAmount: 0)
            let feeID = try db.eventArtistFees(eventID: event.id).first { $0.artistID == artist.id }!.id
            try db.addStaffExpense(eventID: event.id, name: "Staff Lot6", role: "Lumière", staffType: "occasional", fee: 100)
            let staffID = Int(scalarText(path, "SELECT id FROM event_staff WHERE staff_name='Staff Lot6'")) ?? -1

            print("\n-- Corrections tracées")
            try db.updateArtistFeePayment(id: feeID, paymentAmount: 500, note: "Saisie 500 au lieu de 300")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(feeID)") == "overpaid",
                  "lot 6 : versement erroné de 500 pour un cachet de 300 = overpaid")
            try db.correctRemunerationPayment(source: "artist", sourceID: feeID, amount: -200, note: "Saisie erronée")
            var fee = try db.eventArtistFees(eventID: event.id).first { $0.id == feeID }!
            check(near(fee.paidAmount, 300) && near(fee.overpayment, 0), "lot 6 : correction de -200 → payé 300, plus de trop-perçu")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE id=\(feeID)") == "paid", "lot 6 : statut recalculé : paid")
            check(scalarText(path, "SELECT COUNT(*) FROM artist_payments WHERE artist_fee_id=\(feeID)") == "1",
                  "lot 6 : le versement d'origine est conservé (rien n'est effacé)")

            let history = try db.remunerationPaymentHistory(source: "artist", sourceID: feeID)
            check(history.contains { $0.id < 0 && near($0.amount, -200) && $0.note.hasPrefix("Correction : ") },
                  "lot 6 : la correction apparaît dans l'historique des versements")
            check(Set(history.map { $0.id }).count == history.count, "lot 6 : aucun identifiant en double dans l'historique")
            check(try db.artistFeeHistory(id: feeID).contains { $0.entryType == "Correction" && near($0.amount, -200) },
                  "lot 6 : la correction apparaît dans l'historique du cachet")

            try db.correctRemunerationPayment(source: "artist", sourceID: feeID, amount: 50, note: "Prime oubliée")
            fee = try db.eventArtistFees(eventID: event.id).first { $0.id == feeID }!
            check(near(fee.paidAmount, 350) && near(fee.overpayment, 50), "lot 6 : correction positive +50 → payé 350, trop-perçu 50")

            expectThrows("lot 6 : correction rendant le payé négatif refusée") {
                try db.correctRemunerationPayment(source: "artist", sourceID: feeID, amount: -1000, note: "Erreur")
            }
            expectThrows("lot 6 : correction sans motif refusée") {
                try db.correctRemunerationPayment(source: "artist", sourceID: feeID, amount: -10, note: "   ")
            }
            expectThrows("lot 6 : correction nulle refusée") {
                try db.correctRemunerationPayment(source: "artist", sourceID: feeID, amount: 0, note: "Rien")
            }
            expectThrows("lot 6 : rémunération inconnue refusée") {
                try db.correctRemunerationPayment(source: "artist", sourceID: 999_999, amount: -10, note: "Inconnue")
            }
            fee = try db.eventArtistFees(eventID: event.id).first { $0.id == feeID }!
            check(near(fee.paidAmount, 350), "lot 6 : les corrections refusées n'ont rien modifié (payé 350)")

            try db.updateStaffPayment(eventStaffID: staffID, paymentAmount: 100, note: "Paiement")
            try db.correctRemunerationPayment(source: "staff", sourceID: staffID, amount: -40, note: "Avance rendue")
            check(scalarText(path, "SELECT printf('%.2f', paid_amount) || '|' || payment_status FROM event_staff WHERE id=\(staffID)") == "60.00|partial",
                  "lot 6 : staff — correction négative possible malgré CHECK(amount > 0) sur staff_payments : payé 60, partial")
            check(try db.remunerationPaymentHistory(source: "staff", sourceID: staffID).contains { $0.id < 0 && near($0.amount, -40) },
                  "lot 6 : correction staff visible dans l'historique")

            check(scalarText(path, """
                SELECT COUNT(*) FROM artist_fees af WHERE af.id = \(feeID) AND abs(af.paid_amount
                  - (SELECT COALESCE(SUM(amount),0) FROM artist_payments p WHERE p.artist_fee_id = af.id)
                  - (SELECT COALESCE(SUM(amount),0) FROM remuneration_corrections c WHERE c.source='artist' AND c.source_id = af.id)) < 0.001
                """) == "1", "lot 6 : artiste — payé = versements + corrections")
            check(scalarText(path, """
                SELECT COUNT(*) FROM event_staff es WHERE es.id = \(staffID) AND abs(es.paid_amount
                  - (SELECT COALESCE(SUM(amount),0) FROM staff_payments p WHERE p.event_staff_id = es.id)
                  - (SELECT COALESCE(SUM(amount),0) FROM remuneration_corrections c WHERE c.source='staff' AND c.source_id = es.id)) < 0.001
                """) == "1", "lot 6 : staff — payé = versements + corrections")

            print("\n-- Charges utilisées par Finances")
            let totals = db.eventCostTotals(eventID: event.id)
            check(near(totals.artists, 350), "lot 6 : charges artistes = 350 (versé après corrections > convenu 300)")
            check(near(totals.staff, 100), "lot 6 : charges staff = 100 (convenu > versé 60)")

            print("\n-- Prestation remboursée protégée")
            try db.updateEventStatus(id: event.id, status: "cancelled")
            try db.addEventRefund(eventID: event.id, amount: 100, note: "Virement")
            expectThrows("lot 6 : une prestation remboursée ne peut pas repasser en confirmée") {
                try db.updateEvent(id: event.id, title: event.title, eventDate: event.eventDate, venue: event.venue,
                                   startTime: event.startTime, endTime: event.endTime, venueAddress: event.venueAddress,
                                   clientID: clientID, totalAmount: 2000, deposit: 500, status: "confirmed")
            }
            expectThrows("lot 6 : l'acompte d'une prestation remboursée ne peut plus être modifié") {
                try db.updateEvent(id: event.id, title: event.title, eventDate: event.eventDate, venue: event.venue,
                                   startTime: event.startTime, endTime: event.endTime, venueAddress: event.venueAddress,
                                   clientID: clientID, totalAmount: 2000, deposit: 600, status: "cancelled")
            }
            var stored = try db.events().first { $0.id == event.id }!
            check(stored.status == "cancelled" && near(stored.deposit, 500), "lot 6 : statut et acompte inchangés après les refus")
            try db.updateEvent(id: event.id, title: "Prestation Lot6 (annulée)", eventDate: event.eventDate, venue: "Autre salle",
                               startTime: event.startTime, endTime: event.endTime, venueAddress: event.venueAddress,
                               clientID: clientID, totalAmount: 2000, deposit: 500, status: "cancelled")
            stored = try db.events().first { $0.id == event.id }!
            check(stored.title == "Prestation Lot6 (annulée)" && stored.venue == "Autre salle",
                  "lot 6 : les autres informations restent modifiables")
            check(near(try db.eventRefundTotal(eventID: event.id), 100), "lot 6 : remboursement conservé")
        } catch {
            check(false, "lot 6 : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
