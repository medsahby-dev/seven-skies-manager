import Foundation

extension RegressionTests {
    static func lot5(path: String) {
        print("\n== Lot 5 : compteurs, lignes de charges, modifications")
        let db = Database.shared
        do {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            let future = formatter.string(from: Date().addingTimeInterval(30 * 86_400))
            let past = formatter.string(from: Date().addingTimeInterval(-30 * 86_400))
            let before = try db.upcomingEventsCount()
            try db.addEvent(title: "L5 à venir", eventDate: future, venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: nil, totalAmount: 1000, deposit: 0, status: "confirmed")
            try db.addEvent(title: "L5 annulée", eventDate: future, venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: nil, totalAmount: 1000, deposit: 0, status: "cancelled")
            try db.addEvent(title: "L5 passée", eventDate: past, venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: nil, totalAmount: 1000, deposit: 0, status: "confirmed")
            check(try db.upcomingEventsCount() == before + 1, "prestations à venir : seules les futures non annulées comptent")

            let eventID = try db.events().first { $0.title == "L5 à venir" }!.id
            try db.addExpense(eventID: eventID, category: "Repas", description: "L5 repas", supplier: "", amount: 90, paymentStatus: "paid")
            try db.addRentalExpense(eventID: eventID, supplier: "L5 sono", equipment: "Retours", rental: 100, delivery: 20, installation: 10)
            try db.addStaffExpense(eventID: eventID, name: "L5 Régisseur", role: "Régie", staffType: "permanent", fee: 150)
            try db.addStaffExpense(eventID: eventID, name: "L5 Porteur", role: "", staffType: "occasional", fee: 80)

            let staff = try db.staffAssignments(eventID: eventID)
            check(staff.count == 2, "liste du personnel de la prestation : 2 lignes")
            let rentals = try db.rentals(eventID: eventID)
            check(rentals.count == 1 && near(rentals[0].total, 130), "liste des locations : total 130")

            let paidStaff = staff.first { $0.name == "L5 Régisseur" }!
            try db.updateStaffPayment(eventStaffID: paidStaff.id, paymentAmount: 50, note: "Avance")
            expectThrows("affectation avec versement : suppression refusée") { try db.deleteStaffAssignment(id: paidStaff.id) }
            check(scalarText(path, "SELECT COUNT(*) FROM staff_payments WHERE event_staff_id=\(paidStaff.id)") == "1",
                  "versement conservé après le refus")
            let unpaid = staff.first { $0.name == "L5 Porteur" }!
            try db.deleteStaffAssignment(id: unpaid.id)
            check(try db.staffAssignments(eventID: eventID).count == 1, "affectation sans versement supprimée")

            let expenseID = try db.expenses(eventID: eventID).first!.id
            try db.deleteExpense(id: expenseID)
            check(try db.expenses(eventID: eventID).isEmpty, "dépense supprimée")
            expectThrows("suppression d'une dépense déjà supprimée signalée") { try db.deleteExpense(id: expenseID) }
            try db.deleteRental(id: rentals[0].id)
            check(try db.rentals(eventID: eventID).isEmpty, "location supprimée")
            check(near(db.eventCostTotals(eventID: eventID).rentals, 0) && near(db.eventCostTotals(eventID: eventID).expenses, 0),
                  "totaux mis à jour après suppression")

            try db.addArtist(name: "L5 Violoniste", role: "Violon", phone: "", fee: 200)
            let artist = try db.artists().first { $0.name == "L5 Violoniste" }!
            try db.addArtistFee(eventID: eventID, artistID: artist.id, artistName: artist.name, defaultFee: 200, agreedFee: 220, paidAmount: 0)
            try db.updateArtist(id: artist.id, name: "L5 Violoniste (soliste)", role: "Violon solo", phone: "50000000", fee: 260)
            let updated = try db.artists().first { $0.id == artist.id }!
            check(updated.name == "L5 Violoniste (soliste)" && near(updated.fee, 260) && updated.phone == "50000000", "artiste modifié")
            check(try db.eventArtistFees(eventID: eventID).first { $0.artistID == artist.id }!.artistName == "L5 Violoniste",
                  "cachet déjà affecté : nom d'origine et montant conservés")
            expectThrows("artiste sans nom refusé") { try db.updateArtist(id: artist.id, name: "  ", role: "", phone: "", fee: 0) }

            try db.addClient(name: "L5 Client", phone: "", email: "", notes: "")
            let client = try db.clients().first { $0.name == "L5 Client" }!
            try db.updateClient(id: client.id, name: "L5 Client SARL", phone: "71000000", email: "contact@example.com", notes: "Fidèle")
            let updatedClient = try db.clients().first { $0.id == client.id }!
            check(updatedClient.name == "L5 Client SARL" && updatedClient.email == "contact@example.com", "client modifié")
            expectThrows("client sans nom refusé") { try db.updateClient(id: client.id, name: "", phone: "", email: "", notes: "") }
            check(scalarText(path, "PRAGMA integrity_check") == "ok", "lot 5 : intégrité SQLite")
        } catch {
            check(false, "lot 5 : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
