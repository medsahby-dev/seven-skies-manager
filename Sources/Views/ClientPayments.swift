import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Fenêtre « Encaissements » d'une prestation : historique, nouvel encaissement, annulation tracée, échéancier prévu.
struct ClientPaymentsView: View {
    @State var event: MusicEvent
    @Environment(\.presentationMode) private var presentationMode

    @State private var entries: [ClientLedgerEntry] = []
    @State private var lines: [InstallmentLine] = []
    @State private var errorMessage: String?

    // Nouvel encaissement
    @State private var amountText = ""
    @State private var paidOn = Database.isoDayKey(Date())
    @State private var method = Database.clientPaymentMethods[0]
    @State private var note = ""
    @State private var confirmingOverpayment = false

    // Annulation d'un encaissement
    @State private var cancellingEntry: ClientLedgerEntry?
    @State private var cancelReason = ""
    @State private var confirmingCancel = false

    // Nouvelle échéance
    @State private var installmentDate = ""
    @State private var installmentAmount = ""
    @State private var installmentNote = ""

    private var balance: Double { event.totalAmount - event.deposit }
    private var enteredAmount: Double? { parsedAmount(amountText, allowEmpty: false) }
    private var excess: Double {
        guard let amount = enteredAmount, event.totalAmount > moneyEpsilon else { return 0 }
        return max(0, amount - max(0, balance))
    }
    private var plannedTotal: Double { lines.reduce(0) { $0 + $1.installment.amount } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Encaissements — \(event.title)").ssModalTitle()
                    Text([displayDate(event.eventDate), event.clientName.isEmpty ? "Client non précisé" : event.clientName]
                            .joined(separator: " • "))
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
            }
            HStack(spacing: 10) {
                metric("Total", event.totalAmount, tint: SSTheme.textPrimary)
                metric("Reçu", event.deposit, tint: SSTheme.success)
                if balance < -moneyEpsilon {
                    metric("Trop-perçu", -balance, tint: SSTheme.warning)
                } else {
                    metric("Solde", balance, tint: balance > moneyEpsilon ? SSTheme.warning : SSTheme.success)
                }
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    historyCard
                    if cancellingEntry != nil { cancelCard }
                    if event.status != "cancelled" {
                        newPaymentCard
                    } else {
                        Label("Prestation annulée : aucun nouvel encaissement. Les remboursements se saisissent dans Finances.",
                              systemImage: "info.circle")
                            .font(.caption).foregroundColor(SSTheme.textSecondary)
                    }
                    installmentsCard
                }
                .padding(.vertical, 2)
            }
            HStack {
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(22)
        .frame(width: 700, height: 680)
        .ssModalSurface()
        .onAppear(perform: reload)
        .confirmationDialog("Enregistrer un trop-perçu ?", isPresented: $confirmingOverpayment, titleVisibility: .visible) {
            Button("Enregistrer le trop-perçu") { savePayment(allowOverpayment: true) }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Cet encaissement dépasse le solde restant de %.3f DT.", excess))
        }
        .confirmationDialog("Annuler cet encaissement ?", isPresented: $confirmingCancel, titleVisibility: .visible) {
            Button("Annuler l'encaissement", role: .destructive) { performCancel() }
            Button("Ne pas annuler", role: .cancel) {}
        } message: {
            Text("L'encaissement restera visible dans l'historique, barré, avec son motif. L'acompte reçu sera diminué d'autant.")
        }
    }

    // MARK: Cartes

    private var historyCard: some View {
        card(title: "Historique", symbol: "list.bullet.rectangle") {
            if entries.isEmpty {
                Text("Aucun encaissement enregistré.").font(.callout).foregroundColor(SSTheme.textSecondary)
            } else {
                ForEach(entries) { entry in
                    historyRow(entry)
                    if entry.id != entries.last?.id { Divider() }
                }
            }
        }
    }

    private func historyRow(_ entry: ClientLedgerEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon(for: entry.kind))
                .foregroundColor(color(for: entry.kind))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.note.isEmpty ? "Encaissement" : entry.note)
                    .font(.callout).foregroundColor(SSTheme.textPrimary)
                Text([entry.date.isEmpty ? "" : displayDate(entry.date), entry.method].filter { !$0.isEmpty }.joined(separator: " • "))
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
                if entry.kind == .cancelledPayment {
                    Text("Annulé : \(entry.cancelReason)").font(.caption).foregroundColor(SSTheme.danger)
                }
            }
            Spacer(minLength: 6)
            Text(ledgerAmountText(for: entry))
                .font(.callout.monospacedDigit())
                .strikethrough(entry.kind == .cancelledPayment)
                .foregroundColor(color(for: entry.kind))
            if entry.kind == .payment && event.status != "cancelled" {
                Button("Annuler") {
                    cancellingEntry = entry
                    cancelReason = ""
                }
                .buttonStyle(.borderless)
                .foregroundColor(SSTheme.danger)
                .help("Annuler un encaissement saisi par erreur (la ligne est conservée)")
            }
        }
        .padding(.vertical, 3)
    }

    private var cancelCard: some View {
        card(title: "Annuler un encaissement", symbol: "arrow.uturn.backward.circle") {
            if let entry = cancellingEntry {
                Text("Encaissement du " + displayDate(entry.date) + String(format: " : %.3f DT", entry.originalAmount))
                    .font(.callout)
                TextField("Motif de l'annulation (obligatoire)", text: $cancelReason)
                HStack {
                    Spacer()
                    Button("Fermer") { cancellingEntry = nil }
                    Button("Annuler l'encaissement…") { confirmingCancel = true }
                        .buttonStyle(.bordered).tint(SSTheme.danger)
                        .disabled(cancelReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var newPaymentCard: some View {
        card(title: "Enregistrer un encaissement", symbol: "plus.circle") {
            HStack(spacing: 10) {
                TextField("Montant (DT)", text: $amountText)
                TextField("Date (AAAA-MM-JJ)", text: $paidOn)
            }
            HStack(spacing: 10) {
                SSDropdown(title: "Mode", selection: $method,
                           options: Database.clientPaymentMethods.map { SSDropdownOption(title: $0, value: $0) })
                    .frame(width: 170)
                TextField("Note (facultatif)", text: $note)
            }
            SSOverpaymentNotice(excess: excess,
                                detail: "L'encaissement dépasse le solde de la prestation. Il sera enregistré après confirmation.")
            HStack {
                if enteredAmount == nil && !amountText.isEmpty {
                    Text("Montant invalide.").font(.caption).foregroundColor(SSTheme.danger)
                }
                Spacer()
                Button("Enregistrer l'encaissement") {
                    if excess > moneyEpsilon { confirmingOverpayment = true } else { savePayment(allowOverpayment: false) }
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                .disabled((enteredAmount ?? 0) <= 0 || !isValidISODate(paidOn))
            }
        }
    }

    private var installmentsCard: some View {
        card(title: "Échéancier prévu", symbol: "calendar.badge.clock") {
            if lines.isEmpty {
                Text("Aucune échéance prévue. Ajoutez par exemple l'acompte, un complément et le solde avec leurs dates.")
                    .font(.callout).foregroundColor(SSTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(lines) { line in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(displayDate(line.installment.dueOn)).font(.callout.weight(.semibold))
                            if !line.installment.note.isEmpty {
                                Text(line.installment.note).font(.caption).foregroundColor(SSTheme.textSecondary)
                            }
                        }
                        Spacer()
                        Text(String(format: "%.3f DT", line.installment.amount)).font(.callout.monospacedDigit())
                        statusChip(line)
                        Button { removeInstallment(line) } label: {
                            Image(systemName: "trash").foregroundColor(SSTheme.danger)
                        }
                        .buttonStyle(.borderless)
                        .help("Retirer cette échéance (aucun encaissement n'est supprimé)")
                    }
                }
                if abs(plannedTotal - event.totalAmount) > moneyEpsilon {
                    Label(String(format: "Total prévu : %.3f DT, différent du total de la prestation (%.3f DT).", plannedTotal, event.totalAmount),
                          systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundColor(SSTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if event.status != "cancelled" {
                Divider()
                HStack(spacing: 10) {
                    TextField("Date (AAAA-MM-JJ)", text: $installmentDate)
                    TextField("Montant (DT)", text: $installmentAmount)
                    TextField("Note (ex. complément)", text: $installmentNote)
                    Button("Ajouter") { addInstallment() }
                        .buttonStyle(.bordered)
                        .disabled(!isValidISODate(installmentDate) || (parsedAmount(installmentAmount, allowEmpty: false) ?? 0) <= 0)
                }
            }
        }
    }

    // MARK: Actions

    private func reload() {
        do {
            if let refreshed = try Database.shared.events().first(where: { $0.id == event.id }) { event = refreshed }
            entries = try Database.shared.clientLedger(eventID: event.id).entries
            lines = try Database.shared.installmentLines(eventID: event.id)
            if amountText.isEmpty || enteredAmount == nil {
                amountText = balance > moneyEpsilon ? String(format: "%.3f", balance) : ""
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func savePayment(allowOverpayment: Bool) {
        guard let amount = enteredAmount, amount > 0 else { return }
        do {
            try Database.shared.recordClientPayment(eventID: event.id, amount: amount, method: method, note: note,
                                                    paidOn: paidOn, allowOverpayment: allowOverpayment)
            errorMessage = nil
            note = ""
            amountText = ""
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func performCancel() {
        guard let entry = cancellingEntry, let paymentID = entry.paymentID else { return }
        do {
            try Database.shared.cancelClientPayment(paymentID: paymentID, reason: cancelReason)
            cancellingEntry = nil
            cancelReason = ""
            errorMessage = nil
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func addInstallment() {
        guard let amount = parsedAmount(installmentAmount, allowEmpty: false), amount > 0 else { return }
        do {
            try Database.shared.addClientInstallment(eventID: event.id, dueOn: installmentDate, amount: amount, note: installmentNote)
            installmentDate = ""
            installmentAmount = ""
            installmentNote = ""
            errorMessage = nil
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removeInstallment(_ line: InstallmentLine) {
        do {
            try Database.shared.removeClientInstallment(id: line.installment.id)
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Présentation

    private func metric(_ title: String, _ value: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundColor(SSTheme.textSecondary)
            Text(String(format: "%.3f DT", value))
                .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundColor(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(SSTheme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func card<Content: View>(title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: symbol).font(.headline).foregroundColor(SSTheme.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 14, radius: 12)
    }

    private func statusChip(_ line: InstallmentLine) -> some View {
        let color: Color
        switch line.status {
        case .paid: color = SSTheme.success
        case .partial: color = SSTheme.accent
        case .upcoming: color = SSTheme.textSecondary
        case .overdue: color = SSTheme.danger
        }
        let text = line.status == .partial
            ? line.status.label + String(format: " (reste %.3f)", line.remaining)
            : line.status.label
        return Text(text)
            .font(.caption.weight(.semibold)).foregroundColor(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.12)).clipShape(Capsule())
    }

    private func icon(for kind: ClientLedgerKind) -> String {
        switch kind {
        case .payment: return "arrow.down.circle"
        case .cancelledPayment: return "xmark.circle"
        case .refund: return "arrow.uturn.backward.circle"
        case .legacyDeposit: return "clock.arrow.circlepath"
        }
    }

    private func color(for kind: ClientLedgerKind) -> Color {
        switch kind {
        case .payment, .legacyDeposit: return SSTheme.success
        case .cancelledPayment: return SSTheme.textSecondary
        case .refund: return SSTheme.danger
        }
    }

    private func ledgerAmountText(for entry: ClientLedgerEntry) -> String {
        switch entry.kind {
        case .refund: return String(format: "−%.3f DT", entry.originalAmount)
        default: return String(format: "+%.3f DT", entry.originalAmount)
        }
    }

    private func displayDate(_ key: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return key }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter.string(from: date)
    }
}
