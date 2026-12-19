import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Tableau de bord : lecture seule. Aucune table créée, aucune donnée modifiée.

struct DashboardClientBalance: Identifiable {
    let id: String
    let clientID: Int?
    let name: String
    let amount: Double
    let eventCount: Int
}

struct DashboardAlert: Identifiable {
    let id: String
    let symbol: String
    let message: String
    let eventID: Int?
}

struct DashboardSnapshot {
    var monthRevenue = 0.0
    var previousMonthRevenue = 0.0
    var receivableTotal = 0.0
    var receivables: [DashboardClientBalance] = []
    var payableTotal = 0.0
    var payables: [RemunerationRecord] = []
    var upcoming30Count = 0
    var upcoming30Pending = 0
    var week: [MusicEvent] = []
    var alerts: [DashboardAlert] = []
    var overpaidTotal = 0.0
    var overpaidCount = 0
    var hasAnyData = false

    // Variation du chiffre d'affaires par rapport au mois précédent (nil si le mois précédent est vide).
    var monthChangePercent: Double? {
        guard previousMonthRevenue > moneyEpsilon else { return nil }
        return (monthRevenue - previousMonthRevenue) / previousMonthRevenue * 100
    }
}

enum DashboardRules {
    static let upcomingWindowDays = 30
    static let weekWindowDays = 7
    static let depositWarningDays = 15
    static let backupWarningDays = 7
}

extension Database {
    /// Instantané du tableau de bord. `today` est injectable pour les tests.
    func dashboardSnapshot(today: Date = Date()) throws -> DashboardSnapshot {
        let calendar = Calendar(identifier: .gregorian)
        let keyFormatter = DateFormatter()
        keyFormatter.locale = Locale(identifier: "en_US_POSIX")
        keyFormatter.dateFormat = "yyyy-MM-dd"
        let startOfToday = calendar.startOfDay(for: today)
        func key(_ date: Date) -> String { keyFormatter.string(from: date) }
        func shifted(_ days: Int) -> String {
            key(calendar.date(byAdding: .day, value: days, to: startOfToday) ?? startOfToday)
        }

        let todayKey = key(startOfToday)
        let weekEnd = shifted(DashboardRules.weekWindowDays)
        let upcomingEnd = shifted(DashboardRules.upcomingWindowDays)
        let depositLimit = shifted(DashboardRules.depositWarningDays)
        let comps = calendar.dateComponents([.year, .month], from: startOfToday)
        let monthStart = calendar.date(from: comps) ?? startOfToday
        let nextMonthStart = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let previousMonthStart = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart

        let events = try self.events()
        let records = try remunerationRecords()
        var snapshot = DashboardSnapshot()
        snapshot.hasAnyData = !events.isEmpty || !records.isEmpty || counts().artists > 0 || counts().clients > 0
        let active = events.filter { $0.status != "cancelled" }

        // Chiffre d'affaires par mois de prestation (prestations non annulées).
        snapshot.monthRevenue = active
            .filter { $0.eventDate >= key(monthStart) && $0.eventDate < key(nextMonthStart) }
            .reduce(0) { $0 + $1.totalAmount }
        snapshot.previousMonthRevenue = active
            .filter { $0.eventDate >= key(previousMonthStart) && $0.eventDate < key(monthStart) }
            .reduce(0) { $0 + $1.totalAmount }

        // Soldes clients à encaisser (prestations non annulées), regroupés par client.
        var grouped: [String: DashboardClientBalance] = [:]
        for event in active where event.balance > moneyEpsilon {
            let groupKey = event.clientID.map { "client-\($0)" } ?? "event-\(event.id)"
            let name = event.clientName.isEmpty ? "Client non précisé (\(event.title))" : event.clientName
            let previous = grouped[groupKey]
            grouped[groupKey] = DashboardClientBalance(
                id: groupKey, clientID: event.clientID, name: previous?.name ?? name,
                amount: (previous?.amount ?? 0) + event.balance,
                eventCount: (previous?.eventCount ?? 0) + 1)
        }
        snapshot.receivables = grouped.values.sorted { $0.amount > $1.amount }
        snapshot.receivableTotal = snapshot.receivables.reduce(0) { $0 + $1.amount }

        // Rémunérations restant à verser.
        snapshot.payables = records.filter { $0.remaining > moneyEpsilon }.sorted { $0.remaining > $1.remaining }
        snapshot.payableTotal = snapshot.payables.reduce(0) { $0 + $1.remaining }
        let overpaid = records.filter { $0.overpayment > moneyEpsilon }
        snapshot.overpaidCount = overpaid.count
        snapshot.overpaidTotal = overpaid.reduce(0) { $0 + $1.overpayment }

        // Prestations à venir.
        let upcoming = active
            .filter { $0.eventDate >= todayKey && $0.eventDate <= upcomingEnd }
            .sorted { ($0.eventDate, $0.startTime) < ($1.eventDate, $1.startTime) }
        snapshot.upcoming30Count = upcoming.count
        snapshot.upcoming30Pending = upcoming.filter { $0.status == "pending" }.count
        snapshot.week = upcoming.filter { $0.eventDate <= weekEnd }

        // Points à vérifier.
        let display = DateFormatter()
        display.locale = Locale(identifier: "fr_FR")
        display.dateFormat = "dd/MM"
        func label(_ event: MusicEvent) -> String {
            let date = keyFormatter.date(from: event.eventDate).map { display.string(from: $0) } ?? event.eventDate
            return "« \(event.title) » du \(date)"
        }
        var alerts: [DashboardAlert] = []
        for event in upcoming {
            if event.artistNames.isEmpty {
                alerts.append(DashboardAlert(id: "artists-\(event.id)", symbol: "person.fill.questionmark",
                                             message: "\(label(event)) : aucun artiste affecté", eventID: event.id))
            }
            if event.startTime.isEmpty || event.endTime.isEmpty {
                alerts.append(DashboardAlert(id: "times-\(event.id)", symbol: "clock.badge.exclamationmark",
                                             message: "\(label(event)) : horaires manquants", eventID: event.id))
            }
            if event.eventDate <= depositLimit && event.deposit <= moneyEpsilon && event.totalAmount > moneyEpsilon {
                alerts.append(DashboardAlert(id: "deposit-\(event.id)", symbol: "banknote",
                                             message: "\(label(event)) : aucun acompte reçu", eventID: event.id))
            }
        }
        // Échéancier client : échéances non couvertes en retard ou à moins de 7 jours.
        for (index, item) in try installmentAlerts(today: today, withinDays: 7).enumerated() {
            let who = item.clientName.isEmpty ? "« \(item.eventTitle) »" : "\(item.clientName) (« \(item.eventTitle) »)"
            let amount = String(format: "%.3f DT", item.remaining)
            let message: String
            if item.daysUntil < 0 {
                message = "Échéance en retard : \(who) — \(amount)"
            } else if item.daysUntil == 0 {
                message = "Échéance aujourd'hui : \(who) — \(amount)"
            } else {
                message = "Échéance dans \(item.daysUntil) jour(s) : \(who) — \(amount)"
            }
            alerts.append(DashboardAlert(id: "installment-\(item.eventID)-\(item.dueOn)-\(index)",
                                         symbol: item.daysUntil < 0 ? "exclamationmark.circle" : "clock",
                                         message: message, eventID: item.eventID))
        }
        if snapshot.overpaidCount > 0 {
            alerts.append(DashboardAlert(id: "overpaid", symbol: "exclamationmark.triangle",
                message: String(format: "%ld trop-perçu(s) enregistré(s) : %.3f DT au total", snapshot.overpaidCount, snapshot.overpaidTotal),
                eventID: nil))
        }
        if snapshot.hasAnyData, let warning = backupWarning(now: today) {
            alerts.append(DashboardAlert(id: "backup", symbol: "externaldrive.badge.exclamationmark", message: warning, eventID: nil))
        }
        snapshot.alerts = alerts
        return snapshot
    }

    /// Message si la sauvegarde la plus récente du dossier Sauvegardes date de plus de 7 jours (ou s'il n'y en a aucune).
    func backupWarning(now: Date) -> String? {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: backupFolderURL, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let dates = files
            .filter { $0.pathExtension == "sqlite" }
            .compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        guard let newest = dates.max() else { return "Aucune sauvegarde trouvée : faites-en une depuis Paramètres." }
        let days = Int(now.timeIntervalSince(newest) / 86_400)
        return days > DashboardRules.backupWarningDays ? "Dernière sauvegarde il y a \(days) jours" : nil
    }
}
