import Foundation

extension RegressionTests {
    static func testsDashboard(path: String) {
        print("\n== Tableau de bord")
        let db = Database.shared
        do {
            // Date de référence lointaine : seules les données de ce scénario tombent dans ses fenêtres.
            let parser = DateFormatter()
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.dateFormat = "yyyy-MM-dd"
            let today = parser.date(from: "2031-03-10")!

            try db.addClient(name: "TB Famille Test", phone: "", email: "", notes: "")
            let clientID = try db.clients().first { $0.name == "TB Famille Test" }!.id
            try db.addEvent(title: "TB Février", eventDate: "2031-02-20", venue: "", startTime: "21:00", endTime: "01:00",
                            venueAddress: "", clientID: clientID, totalAmount: 2000, deposit: 2000, status: "confirmed")
            try db.addEvent(title: "TB Mariage semaine", eventDate: "2031-03-12", venue: "Salle TB", startTime: "21:00", endTime: "02:00",
                            venueAddress: "", clientID: clientID, totalAmount: 3000, deposit: 500, status: "confirmed")
            try db.addEvent(title: "TB Soirée sans horaire", eventDate: "2031-03-20", venue: "", startTime: "", endTime: "",
                            venueAddress: "", clientID: clientID, totalAmount: 1500, deposit: 0, status: "pending")
            try db.addEvent(title: "TB Annulée", eventDate: "2031-03-15", venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: clientID, totalAmount: 9000, deposit: 0, status: "cancelled")
            try db.addEvent(title: "TB Lointaine", eventDate: "2031-05-01", venue: "", startTime: "20:00", endTime: "23:00",
                            venueAddress: "", clientID: clientID, totalAmount: 1000, deposit: 0, status: "confirmed")
            let events = try db.events()
            let weekEvent = events.first { $0.title == "TB Mariage semaine" }!
            try db.addArtist(name: "TB Chanteur", role: "Chant", phone: "", fee: 400)
            let singer = try db.artists().first { $0.name == "TB Chanteur" }!
            try db.addArtistFee(eventID: weekEvent.id, artistID: singer.id, artistName: singer.name,
                                defaultFee: 400, agreedFee: 450, paidAmount: 100)

            let snap = try db.dashboardSnapshot(today: today)
            check(near(snap.monthRevenue, 4500), "CA de mars = 3000 + 1500 (annulée et autres mois exclues)")
            check(near(snap.previousMonthRevenue, 2000), "CA de février = 2000")
            check(snap.monthChangePercent.map { near($0, 125) } ?? false, "variation +125 %")
            check(snap.upcoming30Count == 2 && snap.upcoming30Pending == 1, "30 prochains jours : 2 prestations dont 1 en attente")
            check(snap.week.map { $0.title } == ["TB Mariage semaine"], "cette semaine : seulement la prestation du 12")
            let mine = snap.receivables.first { $0.clientID == clientID }
            check(mine.map { near($0.amount, 2500 + 1500 + 1000) && $0.eventCount == 3 } ?? false,
                  "à encaisser par client : 5000 sur 3 prestations (annulée exclue)")
            check(zip(snap.receivables, snap.receivables.dropFirst()).allSatisfy { $0.amount >= $1.amount }, "soldes triés du plus grand au plus petit")
            let payable = snap.payables.first { $0.personName == "TB Chanteur" }
            check(payable.map { near($0.remaining, 350) } ?? false, "à payer : TB Chanteur 350")
            let messages = snap.alerts.map { $0.message }
            check(messages.contains { $0.contains("TB Soirée sans horaire") && $0.contains("horaires manquants") }, "alerte : horaires manquants")
            check(messages.contains { $0.contains("TB Soirée sans horaire") && $0.contains("aucun artiste") }, "alerte : aucun artiste affecté")
            check(messages.contains { $0.contains("TB Soirée sans horaire") && $0.contains("aucun acompte") }, "alerte : acompte non reçu à moins de 15 jours")
            check(!messages.contains { $0.contains("TB Mariage semaine") }, "aucune alerte pour la prestation complète")
            check(!messages.contains { $0.contains("TB Lointaine") }, "pas d'alerte au-delà de 30 jours")
            check(!messages.contains { $0.contains("TB Annulée") }, "pas d'alerte pour une prestation annulée")

            // Lecture seule : aucune ligne n'est modifiée par le calcul du tableau de bord.
            let before = scalarText(path, "SELECT (SELECT COUNT(*) FROM events)||'-'||(SELECT COUNT(*) FROM artist_payments)||'-'||(SELECT printf('%.3f', SUM(paid_amount)) FROM artist_fees)")
            _ = try db.dashboardSnapshot(today: today)
            check(scalarText(path, "SELECT (SELECT COUNT(*) FROM events)||'-'||(SELECT COUNT(*) FROM artist_payments)||'-'||(SELECT printf('%.3f', SUM(paid_amount)) FROM artist_fees)") == before,
                  "tableau de bord en lecture seule")
        } catch {
            check(false, "tableau de bord : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
