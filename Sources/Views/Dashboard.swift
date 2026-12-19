import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Tableau de bord de pilotage : ce qui arrive, ce qu'on me doit, ce que je dois, ce qui cloche.
struct DashboardView: View {
    let refreshToken: UUID
    @State private var snapshot = DashboardSnapshot()
    @State private var errorMessage: String?
    @State private var selectedEvent: MusicEvent?
    @State private var selectedClient: Client?
    @State private var selectedPayable: RemunerationRecord?

    private let metricColumns = [GridItem(.adaptive(minimum: 165), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage = errorMessage {
                    Text(errorMessage).foregroundColor(SSTheme.danger)
                }
                LazyVGrid(columns: metricColumns, spacing: 12) {
                    metric("CA du mois", value: money(snapshot.monthRevenue), detail: monthChangeText,
                           symbol: "chart.bar", tint: SSTheme.accent)
                    metric("À encaisser", value: money(snapshot.receivableTotal),
                           detail: "\(snapshot.receivables.count) client(s)", symbol: "tray.and.arrow.down", tint: SSTheme.warning)
                    metric("À payer (artistes, staff)", value: money(snapshot.payableTotal),
                           detail: "\(snapshot.payables.count) rémunération(s)", symbol: "person.2", tint: SSTheme.textPrimary)
                    metric("30 prochains jours", value: "\(snapshot.upcoming30Count) prestation(s)",
                           detail: snapshot.upcoming30Pending > 0 ? "dont \(snapshot.upcoming30Pending) en attente" : "toutes confirmées",
                           symbol: "calendar", tint: SSTheme.success)
                }

                if !snapshot.hasAnyData {
                    welcomeCard
                }

                HStack(alignment: .top, spacing: 12) {
                    card(title: "Cette semaine", symbol: "calendar.badge.clock") {
                        if snapshot.week.isEmpty {
                            emptyLine("Aucune prestation dans les 7 prochains jours.")
                        } else {
                            ForEach(snapshot.week) { event in
                                Button { selectedEvent = event } label: { weekRow(event) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    card(title: "À vérifier", symbol: "exclamationmark.triangle") {
                        if snapshot.alerts.isEmpty {
                            Label("Rien à signaler", systemImage: "checkmark.circle")
                                .font(.callout).foregroundColor(SSTheme.success)
                        } else {
                            ForEach(snapshot.alerts) { alert in
                                Button { openAlert(alert) } label: {
                                    Label(alert.message, systemImage: alert.symbol)
                                        .font(.callout)
                                        .foregroundColor(SSTheme.warning)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    card(title: "À relancer", symbol: "phone.arrow.up.right") {
                        if snapshot.receivables.isEmpty {
                            emptyLine("Aucun solde client en attente.")
                        } else {
                            ForEach(snapshot.receivables.prefix(6)) { balance in
                                Button { openClient(balance) } label: {
                                    amountRow(balance.name,
                                              detail: "\(balance.eventCount) prestation(s)",
                                              amount: balance.amount, tint: SSTheme.warning)
                                }
                                .buttonStyle(.plain)
                            }
                            moreLine(snapshot.receivables.count - 6)
                        }
                    }
                    card(title: "À payer", symbol: "banknote") {
                        if snapshot.payables.isEmpty {
                            emptyLine("Toutes les rémunérations sont réglées.")
                        } else {
                            ForEach(snapshot.payables.prefix(6)) { record in
                                Button { selectedPayable = record } label: {
                                    amountRow(record.personName,
                                              detail: "\(record.eventTitle) • \(record.eventDate)",
                                              amount: record.remaining, tint: SSTheme.textPrimary)
                                }
                                .buttonStyle(.plain)
                            }
                            moreLine(snapshot.payables.count - 6)
                        }
                    }
                }
            }
            .padding(.bottom, 8)
        }
        .id(refreshToken)
        .onAppear(perform: reload)
        .sheet(item: $selectedEvent, onDismiss: reload) { event in
            EventDetailView(event: event) { reload() }
        }
        .sheet(item: $selectedClient, onDismiss: reload) { client in
            ClientDetailView(client: client).ssCompactModalSurface()
        }
        .sheet(item: $selectedPayable, onDismiss: reload) { record in
            RemunerationPaymentForm(record: record) { amount, note in
                if record.source == "artist" {
                    try Database.shared.updateArtistFeePayment(id: record.sourceID, paymentAmount: amount, note: note)
                } else {
                    try Database.shared.updateStaffPayment(eventStaffID: record.sourceID, paymentAmount: amount, note: note)
                }
            }
            .ssModalSurface()
        }
    }

    // MARK: Données

    private func reload() {
        do {
            snapshot = try Database.shared.dashboardSnapshot()
            errorMessage = nil
        } catch {
            errorMessage = "Lecture du tableau de bord impossible : \(error.localizedDescription)"
        }
    }

    private func openAlert(_ alert: DashboardAlert) {
        guard let id = alert.eventID else { return }
        selectedEvent = try? Database.shared.events().first { $0.id == id }
    }

    private func openClient(_ balance: DashboardClientBalance) {
        guard let id = balance.clientID else { return }
        selectedClient = try? Database.shared.clients().first { $0.id == id }
    }

    private var monthChangeText: String {
        guard let change = snapshot.monthChangePercent else { return "mois précédent : aucune prestation" }
        return (change >= 0 ? "+" : "") + String(format: "%.0f %% vs mois précédent", change)
    }

    private func money(_ value: Double) -> String { String(format: "%.3f DT", value) }

    // MARK: Composants

    private func metric(_ title: String, value: String, detail: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(.caption).foregroundColor(SSTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 86, alignment: .leading)
        .ssCard(padding: 14, radius: 13)
    }

    private func card<Content: View>(title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: symbol).font(.headline).foregroundColor(SSTheme.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .ssCard(padding: 16, radius: 13)
    }

    private func weekRow(_ event: MusicEvent) -> some View {
        let statusText = event.status == "confirmed" ? "Confirmée" : "En attente"
        let statusColor = event.status == "confirmed" ? SSTheme.success : SSTheme.warning
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.callout.weight(.semibold)).foregroundColor(SSTheme.textPrimary).lineLimit(1)
                Text([dayLabel(event.eventDate), event.startTime, event.venue].filter { !$0.isEmpty }.joined(separator: " • "))
                    .font(.caption).foregroundColor(SSTheme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(statusText)
                .font(.caption.weight(.semibold)).foregroundColor(statusColor)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(statusColor.opacity(0.12)).clipShape(Capsule())
        }
        .contentShape(Rectangle())
        .padding(.vertical, 3)
    }

    private func amountRow(_ name: String, detail: String, amount: Double, tint: Color) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.callout).foregroundColor(SSTheme.textPrimary).lineLimit(1)
                Text(detail).font(.caption).foregroundColor(SSTheme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(money(amount)).font(.callout.monospacedDigit()).foregroundColor(tint)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text).font(.callout).foregroundColor(SSTheme.textSecondary)
    }

    @ViewBuilder
    private func moreLine(_ remaining: Int) -> some View {
        if remaining > 0 {
            Text("+ \(remaining) autre(s)").font(.caption).foregroundColor(SSTheme.textSecondary)
        }
    }

    private func dayLabel(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date).capitalized
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bienvenue dans Seven Skies Manager").font(.title3.bold())
            Text("Pour commencer : ajoutez vos artistes, puis vos clients, puis créez une prestation depuis l'Agenda. Le tableau de bord se remplira automatiquement.")
                .font(.callout).foregroundColor(SSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Label("Données enregistrées localement sur ce Mac", systemImage: "checkmark.circle.fill")
                .font(.callout).foregroundColor(SSTheme.success)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 13)
    }
}
