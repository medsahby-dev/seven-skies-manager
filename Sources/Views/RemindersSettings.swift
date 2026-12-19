import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Carte Paramètres : rappels macOS (veille, jour J, soldes clients).
struct RemindersSettingsCard: View {
    @AppStorage(ReminderSettings.enabledKey) private var enabled = true
    @AppStorage(ReminderSettings.eveEnabledKey) private var eveEnabled = true
    @AppStorage(ReminderSettings.eveTimeKey) private var eveTime = ReminderSettings.defaultEveTime
    @AppStorage(ReminderSettings.dayEnabledKey) private var dayEnabled = false
    @AppStorage(ReminderSettings.dayTimeKey) private var dayTime = ReminderSettings.defaultDayTime
    @AppStorage(ReminderSettings.balanceEnabledKey) private var balanceEnabled = true
    @AppStorage(ReminderSettings.balanceDaysKey) private var balanceDays = ReminderSettings.defaultBalanceDays
    @ObservedObject private var scheduler = ReminderScheduler.shared
    @State private var upcoming: [ReminderPlan] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Rappels", systemImage: "bell.badge").font(.headline)
            Text("Notifications du Mac avant vos prestations et pour les soldes à encaisser. Elles fonctionnent sans Internet, même application fermée.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Toggle("Activer les rappels", isOn: $enabled)
            Group {
                HStack {
                    Toggle("La veille d'une prestation, à", isOn: $eveEnabled)
                    timePicker($eveTime, fallback: ReminderSettings.defaultEveTime).disabled(!eveEnabled)
                }
                HStack {
                    Toggle("Le jour même, à", isOn: $dayEnabled)
                    timePicker($dayTime, fallback: ReminderSettings.defaultDayTime).disabled(!dayEnabled)
                }
                HStack {
                    Toggle("Solde client à encaisser", isOn: $balanceEnabled)
                    Stepper(value: $balanceDays, in: 1...30) {
                        Text("\(balanceDays) jour(s) avant, à \(ReminderSettings.balanceTime)")
                            .foregroundColor(balanceEnabled ? SSTheme.textPrimary : SSTheme.textSecondary)
                    }
                    .disabled(!balanceEnabled)
                }
            }
            .disabled(!enabled)

            Divider()
            authorizationRow

            if enabled && !upcoming.isEmpty {
                Text("Prochains rappels").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
                ForEach(upcoming) { plan in
                    HStack(alignment: .top, spacing: 8) {
                        Text(Self.format(plan.fireDate))
                            .font(.caption.monospacedDigit()).foregroundColor(SSTheme.textSecondary)
                            .frame(width: 140, alignment: .leading)
                        Text(plan.body).font(.caption).foregroundColor(SSTheme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else if enabled {
                Text("Aucun rappel prévu dans les 60 prochains jours.")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
        .onAppear {
            scheduler.refreshAuthorization()
            refreshPreview()
        }
        .onChange(of: enabled) { _ in settingsChanged() }
        .onChange(of: eveEnabled) { _ in settingsChanged() }
        .onChange(of: eveTime) { _ in settingsChanged() }
        .onChange(of: dayEnabled) { _ in settingsChanged() }
        .onChange(of: dayTime) { _ in settingsChanged() }
        .onChange(of: balanceEnabled) { _ in settingsChanged() }
        .onChange(of: balanceDays) { _ in settingsChanged() }
    }

    @ViewBuilder
    private var authorizationRow: some View {
        HStack(spacing: 10) {
            switch scheduler.authorization {
            case .authorized:
                Label("Notifications autorisées", systemImage: "checkmark.circle.fill")
                    .font(.callout).foregroundColor(SSTheme.success)
            case .denied:
                Label("Notifications refusées dans macOS", systemImage: "bell.slash")
                    .font(.callout).foregroundColor(SSTheme.warning)
                Button("Ouvrir les Préférences Système") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
                        NSWorkspace.shared.open(url)
                    }
                }
            case .notDetermined, .unknown:
                Label("Autorisation non encore donnée", systemImage: "bell")
                    .font(.callout).foregroundColor(SSTheme.textSecondary)
                Button("Autoriser les notifications") { scheduler.requestAuthorization() }
            case .unavailable:
                Label("Notifications indisponibles dans ce mode de lancement", systemImage: "bell.slash")
                    .font(.callout).foregroundColor(SSTheme.textSecondary)
            }
            Spacer()
            Button("Envoyer une notification de test") { scheduler.sendTestNotification() }
                .disabled(scheduler.authorization != .authorized)
        }
    }

    private func timePicker(_ value: Binding<String>, fallback: String) -> some View {
        let dateBinding = Binding<Date>(
            get: { Self.date(from: value.wrappedValue) ?? Self.date(from: fallback) ?? Date() },
            set: { newDate in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                value.wrappedValue = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
            })
        return DatePicker("", selection: dateBinding, displayedComponents: .hourAndMinute)
            .labelsHidden()
            .frame(width: 90)
    }

    private static func date(from clock: String) -> Date? {
        guard let normalized = normalizedClockTime(clock), !normalized.isEmpty else { return nil }
        let parts = normalized.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Calendar.current.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: Date())
    }

    private static func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "EEE d MMM à HH:mm"
        return formatter.string(from: date)
    }

    private func settingsChanged() {
        refreshPreview()
        ReminderScheduler.shared.reschedule()
    }

    private func refreshPreview() {
        let events = (try? Database.shared.events()) ?? []
        upcoming = Array(planReminders(events: events, settings: ReminderSettings.load(), now: Date()).prefix(5))
    }
}
