import Foundation

extension RegressionTests {
    // Uniquement la fonction pure planReminders : aucune base, aucun Centre de notifications.
    static func testsRappels(path: String) {
        print("\n== Rappels")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Tunis")!
        let parser = DateFormatter()
        parser.calendar = calendar
        parser.timeZone = calendar.timeZone
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd HH:mm"
        func at(_ text: String) -> Date { parser.date(from: text)! }
        func event(_ id: Int, _ title: String, _ date: String, start: String = "21:00", end: String = "02:00",
                   venue: String = "Salle Démo", client: String = "Famille Démo",
                   total: Double = 3000, deposit: Double = 500, status: String = "confirmed") -> MusicEvent {
            MusicEvent(id: id, title: title, eventDate: date, venue: venue, startTime: start, endTime: end,
                       venueAddress: "", artistNames: [], clientID: nil, clientName: client,
                       totalAmount: total, deposit: deposit, status: status)
        }
        let now = at("2031-03-10 12:00")
        let defaults = ReminderSettings()

        // Veille à l'heure réglée, solde à J-7 09:00, jour J désactivé par défaut.
        let wedding = event(1, "Mariage Démo", "2031-03-20")
        var plan = planReminders(events: [wedding], settings: defaults, now: now, calendar: calendar)
        let eve = plan.first { $0.id == "ssm.reminder.eve.1" }
        check(eve?.fireDate == at("2031-03-19 18:00"), "veille : 19/03 à 18:00")
        check(eve?.body == "Demain : Mariage Démo à 21:00 — Salle Démo", "veille : texte complet")
        check(!plan.contains { $0.id.hasPrefix("ssm.reminder.day.") }, "jour J désactivé par défaut")
        let balance = plan.first { $0.id == "ssm.reminder.balance.1" }
        check(balance?.fireDate == at("2031-03-13 09:00"), "solde : 7 jours avant, à 09:00")
        check(balance?.body == "Solde à encaisser : Famille Démo — 2500.000 DT pour Mariage Démo du 20/03/2031",
              "solde : montant à 3 décimales et date")

        var custom = defaults
        custom.eveTime = "20:30"
        custom.dayEnabled = true
        custom.dayTime = "930"
        plan = planReminders(events: [wedding], settings: custom, now: now, calendar: calendar)
        check(plan.first { $0.id == "ssm.reminder.eve.1" }?.fireDate == at("2031-03-19 20:30"), "veille à l'heure réglée (20:30)")
        check(plan.first { $0.id == "ssm.reminder.day.1" }?.fireDate == at("2031-03-20 09:30"), "jour J activé : 20/03 à 09:30")

        // Solde nul, prestation annulée, horaires manquants, prestation après minuit.
        let paid = event(2, "Soirée payée", "2031-03-25", deposit: 3000)
        let cancelled = event(3, "Annulée", "2031-03-22", status: "cancelled")
        let noTime = event(4, "Sans horaire", "2031-03-24", start: "", end: "", venue: "")
        let lateNight = event(5, "Après minuit", "2031-03-27", start: "23:00", end: "03:00")
        plan = planReminders(events: [paid, cancelled, noTime, lateNight], settings: defaults, now: now, calendar: calendar)
        check(!plan.contains { $0.id == "ssm.reminder.balance.2" }, "pas de rappel de solde quand tout est encaissé")
        check(!plan.contains { $0.id.hasSuffix(".3") }, "prestation annulée ignorée")
        check(plan.first { $0.id == "ssm.reminder.eve.4" }?.body == "Demain : Sans horaire", "horaires manquants : rappel sans heure ni lieu")
        check(plan.first { $0.id == "ssm.reminder.eve.5" }?.fireDate == at("2031-03-26 18:00"),
              "après minuit : la veille se calcule sur la date de début")

        // Déclenchements passés ignorés ; prestation au-delà de 60 jours ignorée.
        let soon = event(6, "Demain midi", "2031-03-11")
        let far = event(7, "Lointaine", "2031-06-30")
        plan = planReminders(events: [soon, far], settings: defaults, now: now, calendar: calendar)
        check(plan.contains { $0.id == "ssm.reminder.eve.6" }, "veille encore à venir (ce soir 18:00) conservée")
        check(!plan.contains { $0.id == "ssm.reminder.balance.6" }, "rappel de solde déjà passé ignoré")
        check(!plan.contains { $0.id.hasSuffix(".7") }, "prestation au-delà de 60 jours ignorée")
        check(plan.allSatisfy { $0.fireDate > now }, "aucun déclenchement dans le passé")

        // Plafond de 60, trié par date, identifiants uniques et stables.
        let many = (0..<50).map { index -> MusicEvent in
            let day = calendar.date(byAdding: .day, value: 2 + index, to: now)!
            let key = String(parser.string(from: day).prefix(10))
            return event(100 + index, "Série \(index)", key)
        }
        let first = planReminders(events: many, settings: defaults, now: now, calendar: calendar)
        let second = planReminders(events: many.reversed(), settings: defaults, now: now, calendar: calendar)
        check(first.count == ReminderSettings.maximumPending, "plafond de 60 rappels respecté (\(first.count))")
        check(zip(first, first.dropFirst()).allSatisfy { $0.fireDate <= $1.fireDate }, "rappels triés du plus proche au plus lointain")
        check(Set(first.map { $0.id }).count == first.count, "identifiants uniques")
        check(first.map { $0.id } == second.map { $0.id }, "identifiants et ordre stables quel que soit l'ordre des prestations")
        check(first.allSatisfy { $0.id.hasPrefix("ssm.") }, "identifiants préfixés ssm.")

        var off = defaults
        off.enabled = false
        check(planReminders(events: [wedding], settings: off, now: now, calendar: calendar).isEmpty, "rappels désactivés : aucun plan")
        check(ReminderSettings.load(from: UserDefaults(suiteName: "ssm.tests.reminders.\(UUID().uuidString)")!) == ReminderSettings(),
              "réglages par défaut : veille 18:00, jour J désactivé, soldes à 7 jours")
    }
}
