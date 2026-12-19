import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Rappels macOS (notifications locales, sans Internet)

/// Réglages des rappels, stockés dans les préférences (clés `ssm.reminders.*`), jamais dans la base.
struct ReminderSettings: Equatable {
    static let enabledKey = "ssm.reminders.enabled"
    static let eveEnabledKey = "ssm.reminders.eve.enabled"
    static let eveTimeKey = "ssm.reminders.eve.time"
    static let dayEnabledKey = "ssm.reminders.day.enabled"
    static let dayTimeKey = "ssm.reminders.day.time"
    static let balanceEnabledKey = "ssm.reminders.balance.enabled"
    static let balanceDaysKey = "ssm.reminders.balance.days"

    static let defaultEveTime = "18:00"
    static let defaultDayTime = "10:00"
    static let defaultBalanceDays = 7
    /// Heure fixe des rappels de solde.
    static let balanceTime = "09:00"
    /// Fenêtre de planification et plafond du système pour les notifications en attente.
    static let horizonDays = 60
    static let maximumPending = 60

    var enabled = true
    var eveEnabled = true
    var eveTime = ReminderSettings.defaultEveTime
    var dayEnabled = false
    var dayTime = ReminderSettings.defaultDayTime
    var balanceEnabled = true
    var balanceDays = ReminderSettings.defaultBalanceDays

    static func load(from defaults: UserDefaults = .standard) -> ReminderSettings {
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        func time(_ key: String, _ fallback: String) -> String {
            guard let raw = defaults.string(forKey: key), let normalized = normalizedClockTime(raw), !normalized.isEmpty else { return fallback }
            return normalized
        }
        var settings = ReminderSettings()
        settings.enabled = bool(enabledKey, true)
        settings.eveEnabled = bool(eveEnabledKey, true)
        settings.eveTime = time(eveTimeKey, defaultEveTime)
        settings.dayEnabled = bool(dayEnabledKey, false)
        settings.dayTime = time(dayTimeKey, defaultDayTime)
        settings.balanceEnabled = bool(balanceEnabledKey, true)
        let days = defaults.object(forKey: balanceDaysKey) as? Int ?? defaultBalanceDays
        settings.balanceDays = min(max(days, 1), 30)
        return settings
    }
}

/// Un rappel à programmer : identifiant stable (préfixe `ssm.`), date de déclenchement, texte en français.
struct ReminderPlan: Identifiable, Equatable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
}

/// Planificateur PUR : aucune lecture de la base ni du système, entièrement testable.
/// - Prestations non annulées dont la date est comprise entre aujourd'hui et aujourd'hui + 60 jours.
/// - Une prestation après minuit garde la date de son début (event_date).
/// - Les déclenchements déjà passés sont ignorés ; au plus 60 rappels, les plus proches d'abord.
func planReminders(events: [MusicEvent], settings: ReminderSettings, now: Date,
                   calendar: Calendar = Calendar.current) -> [ReminderPlan] {
    guard settings.enabled else { return [] }
    let parser = DateFormatter()
    parser.calendar = calendar
    parser.timeZone = calendar.timeZone
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.dateFormat = "yyyy-MM-dd"
    let display = DateFormatter()
    display.calendar = calendar
    display.timeZone = calendar.timeZone
    display.locale = Locale(identifier: "fr_FR")
    display.dateFormat = "dd/MM/yyyy"

    let startOfToday = calendar.startOfDay(for: now)
    guard let horizon = calendar.date(byAdding: .day, value: ReminderSettings.horizonDays, to: startOfToday) else { return [] }

    func at(_ day: Date, _ clock: String) -> Date? {
        guard let normalized = normalizedClockTime(clock), !normalized.isEmpty else { return nil }
        let parts = normalized.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
    }
    func describe(_ event: MusicEvent) -> String {
        var text = event.title
        if let time = normalizedClockTime(event.startTime), !time.isEmpty { text += " à \(time)" }
        if !event.venue.trimmingCharacters(in: .whitespaces).isEmpty { text += " — \(event.venue)" }
        return text
    }

    var plans: [ReminderPlan] = []
    for event in events where event.status != "cancelled" {
        guard let day = parser.date(from: event.eventDate).map({ calendar.startOfDay(for: $0) }),
              day >= startOfToday, day <= horizon else { continue }

        if settings.eveEnabled, let eve = calendar.date(byAdding: .day, value: -1, to: day),
           let fire = at(eve, settings.eveTime) {
            plans.append(ReminderPlan(id: "ssm.reminder.eve.\(event.id)", fireDate: fire,
                                      title: "Prestation demain", body: "Demain : \(describe(event))"))
        }
        if settings.dayEnabled, let fire = at(day, settings.dayTime) {
            plans.append(ReminderPlan(id: "ssm.reminder.day.\(event.id)", fireDate: fire,
                                      title: "Prestation aujourd'hui", body: "Aujourd'hui : \(describe(event))"))
        }
        if settings.balanceEnabled, event.balance > moneyEpsilon,
           let before = calendar.date(byAdding: .day, value: -settings.balanceDays, to: day),
           let fire = at(before, ReminderSettings.balanceTime) {
            let client = event.clientName.trimmingCharacters(in: .whitespaces).isEmpty ? "client non précisé" : event.clientName
            plans.append(ReminderPlan(
                id: "ssm.reminder.balance.\(event.id)", fireDate: fire, title: "Solde à encaisser",
                body: "Solde à encaisser : \(client) — \(String(format: "%.3f DT", event.balance)) pour \(event.title) du \(display.string(from: day))"))
        }
    }
    return Array(plans
        .filter { $0.fireDate > now }
        .sorted { $0.fireDate == $1.fireDate ? $0.id < $1.id : $0.fireDate < $1.fireDate }
        .prefix(ReminderSettings.maximumPending))
}

// MARK: - Programmation dans le Centre de notifications

/// Programme le plan dans le Centre de notifications de macOS.
/// Jamais utilisé par les tests : un exécutable hors paquet .app n'a pas accès aux notifications.
final class ReminderScheduler: ObservableObject {
    static let shared = ReminderScheduler()

    enum Authorization: Equatable { case unknown, notDetermined, denied, authorized, unavailable }

    @Published private(set) var authorization: Authorization = .unknown

    private init() {}

    /// Garde-fou : uniquement depuis l'application empaquetée (.app avec identifiant).
    var isAvailable: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    private var center: UNUserNotificationCenter? { isAvailable ? UNUserNotificationCenter.current() : nil }

    func refreshAuthorization() {
        guard let center = center else { publish(.unavailable); return }
        center.getNotificationSettings { settings in
            self.publish(Self.map(settings.authorizationStatus))
        }
    }

    /// Demande explicite (bouton des Paramètres), puis reprogrammation.
    func requestAuthorization() {
        guard let center = center else { publish(.unavailable); return }
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in
            self.refreshAuthorization()
            DispatchQueue.main.async { self.reschedule() }
        }
    }

    /// Recalcule et programme tous les rappels. Silencieux si les notifications sont refusées.
    /// En mode base de test, aucune demande d'autorisation n'est affichée automatiquement.
    func reschedule() {
        guard let center = center else { return }
        let settings = ReminderSettings.load()
        let events = (try? Database.shared.events()) ?? []
        let plan = planReminders(events: events, settings: settings, now: Date())
        center.getNotificationSettings { notificationSettings in
            let status = Self.map(notificationSettings.authorizationStatus)
            self.publish(status)
            switch status {
            case .authorized:
                self.apply(plan, on: center)
            case .notDetermined where settings.enabled && !plan.isEmpty && !Database.shared.isUsingCustomDatabasePath:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    self.refreshAuthorization()
                    if granted { self.apply(plan, on: center) }
                }
            default:
                break
            }
        }
    }

    func sendTestNotification() {
        guard let center = center else { return }
        let content = UNMutableNotificationContent()
        content.title = "Seven Skies Manager"
        content.body = "Les rappels fonctionnent : vous serez prévenu avant vos prestations."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "ssm.test",
                                            content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false))
        center.add(request, withCompletionHandler: nil)
    }

    private func apply(_ plan: [ReminderPlan], on center: UNUserNotificationCenter) {
        let wanted = Set(plan.map { $0.id })
        center.getPendingNotificationRequests { pending in
            // Retire les anciens rappels de l'application qui ne font plus partie du plan.
            let stale = pending.map { $0.identifier }
                .filter { $0.hasPrefix("ssm.") && $0 != "ssm.test" && !wanted.contains($0) }
            if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
            let calendar = Calendar.current
            for item in plan {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: item.fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                // Même identifiant = remplacement : aucun doublon possible.
                center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger),
                           withCompletionHandler: nil)
            }
        }
    }

    private func publish(_ value: Authorization) {
        DispatchQueue.main.async { self.authorization = value }
    }

    private static func map(_ status: UNAuthorizationStatus) -> Authorization {
        switch status {
        case .authorized, .provisional: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .unknown
        }
    }
}
