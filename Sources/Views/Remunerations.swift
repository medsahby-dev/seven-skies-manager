import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct RemunerationView: View {
    @State private var rows: [RemunerationRecord] = []
    @State private var selectedRecord: RemunerationRecord?
    @State private var historyRecord: RemunerationRecord?
    @State private var showBatchPayment = false
    @State private var errorMessage: String?

    private var totalDue: Double { rows.reduce(0) { $0 + $1.agreedFee } }
    private var totalPaid: Double { rows.reduce(0) { $0 + $1.paidAmount } }
    private var totalRemaining: Double { rows.reduce(0) { $0 + $1.remaining } }
    // Trop-perçus (option A) : affichés à part, jamais déduits en silence du reste à payer des autres personnes.
    private var totalOverpaid: Double { rows.reduce(0) { $0 + $1.overpayment } }
    private var overpaidCount: Int { rows.filter { $0.overpayment > moneyEpsilon }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Rémunérations").font(.title2.bold())
                    Text("Suivi des cachets et versements par prestation")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Button("Paiement groupé") { showBatchPayment = true }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!rows.contains(where: { $0.remaining > moneyEpsilon }))
                    .sheet(isPresented: $showBatchPayment, onDismiss: reload) {
                        RemunerationBatchPaymentForm(records: rows.filter { $0.remaining > moneyEpsilon }) { items in
                            try Database.shared.recordRemunerationBatchPayments(items)
                        }
                        .ssModalSurface()
                    }
                Button(action: reload) { Label("Actualiser", systemImage: "arrow.clockwise") }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                FinanceMetric(title: "Total convenu", value: totalDue, tint: .blue)
                FinanceMetric(title: "Total déjà payé", value: totalPaid, tint: SSTheme.success)
                FinanceMetric(title: "Reste à payer", value: totalRemaining, tint: SSTheme.warning)
            }
            if totalOverpaid > moneyEpsilon {
                Label(String(format: "Trop-perçus enregistrés : %.3f DT (%ld rémunération(s)). Ils sont inclus dans « Total déjà payé » et ne réduisent pas le reste à payer.",
                             totalOverpaid, overpaidCount),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(SSTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).foregroundColor(SSTheme.danger)
            }
            if rows.isEmpty {
                EmptyState(title: "Aucune rémunération enregistrée",
                           subtitle: "Les cachets des artistes et les affectations du staff apparaîtront ici.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { item in
                            remunerationRow(item)
                        }
                    }.padding(2)
                }
            }
        }
        .onAppear(perform: reload)
        .sheet(item: $selectedRecord, onDismiss: reload) { item in
            RemunerationPaymentForm(record: item) { amount, note in
                if item.source == "artist" {
                    try Database.shared.updateArtistFeePayment(id: item.sourceID, paymentAmount: amount, note: note)
                } else {
                    try Database.shared.updateStaffPayment(eventStaffID: item.sourceID, paymentAmount: amount, note: note)
                }
            }
            .ssModalSurface()
        }
        .sheet(item: $historyRecord, onDismiss: reload) { item in
            RemunerationHistoryView(record: item)
                .ssModalSurface()
        }
    }

    private func remunerationRow(_ item: RemunerationRecord) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.personName).font(.headline)
                    Text([item.role, item.eventTitle, item.eventDate].filter { !$0.isEmpty }.joined(separator: " • "))
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Text(item.source == "artist" ? "ARTISTE" : "STAFF")
                    .font(.system(size: 9, weight: .bold)).foregroundColor(SSTheme.accent)
            }
            HStack {
                Text(String(format: "Convenu %.3f DT", item.agreedFee))
                Text("•")
                Text(String(format: "Payé %.3f DT", item.paidAmount))
                Text("•")
                if item.overpayment > moneyEpsilon {
                    Text(String(format: "Trop-perçu %.3f DT", item.overpayment))
                        .foregroundColor(SSTheme.warning)
                } else {
                    Text(String(format: "Reste %.3f DT", item.remaining))
                        .foregroundColor(item.remaining > moneyEpsilon ? SSTheme.warning : SSTheme.success)
                }
                Spacer()
                Button("Historique") { historyRecord = item }
                    .buttonStyle(.bordered).controlSize(.small)
                if item.remaining > moneyEpsilon {
                    Button("Enregistrer un versement") { selectedRecord = item }
                        .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                } else if item.overpayment > moneyEpsilon {
                    Label("Trop-perçu", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundColor(SSTheme.warning)
                } else {
                    Label("Réglé", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundColor(SSTheme.success)
                }
            }
            .font(.caption.monospacedDigit())
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private func reload() {
        do {
            rows = try Database.shared.remunerationRecords()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RemunerationBatchPaymentForm: View {
    let records: [RemunerationRecord]
    let onSave: ([RemunerationBatchPayment]) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amounts: [String: String] = [:]
    @State private var note = "Paiement groupé"
    @State private var errorMessage: String?
    @State private var confirmingOverpayment = false

    private func enteredAmount(for record: RemunerationRecord) -> Double? {
        guard let raw = amounts[record.id] else { return nil }
        return parsedAmount(raw, allowEmpty: false)
    }

    private var payments: [RemunerationBatchPayment] {
        records.compactMap { record in
            guard let value = enteredAmount(for: record), value > 0 else { return nil }
            return RemunerationBatchPayment(id: record.id, source: record.source,
                sourceID: record.sourceID, amount: value, note: note.isEmpty ? "Paiement groupé" : note)
        }
    }

    private var invalidAmountExists: Bool {
        records.contains { record in
            guard let raw = amounts[record.id], !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
            guard let value = parsedAmount(raw, allowEmpty: false) else { return true }
            return value <= 0
        }
    }

    // Trop-perçu créé par la ligne saisie (option A : accepté après confirmation).
    private func excess(for record: RemunerationRecord) -> Double {
        guard let value = enteredAmount(for: record) else { return 0 }
        return max(0, value - record.remaining)
    }
    private var overpaidLines: [RemunerationRecord] { records.filter { excess(for: $0) > moneyEpsilon } }
    private var totalExcess: Double { records.reduce(0) { $0 + excess(for: $1) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paiement groupé").font(.title2.bold())
            Text("Saisissez un montant pour chaque personne à payer. Laissez les autres lignes vides.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(records) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(record.personName).font(.subheadline.weight(.semibold))
                                    Text("\(record.source == "artist" ? "Artiste" : "Staff") • \(record.eventTitle)")
                                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "Solde %.3f DT", record.remaining))
                                    .font(.caption.monospacedDigit()).foregroundColor(SSTheme.warning)
                            }
                            TextField("Montant à verser (DT)", text: amountBinding(for: record))
                            SSOverpaymentNotice(excess: excess(for: record))
                        }
                        .padding(10).ssCard(padding: 0, radius: 9)
                    }
                }
            }
            TextField("Note commune / mode de paiement", text: $note)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Text("Total à verser : \(String(format: "%.3f", payments.reduce(0) { $0 + $1.amount })) DT")
                    .font(.subheadline.bold())
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer les versements") { save() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(payments.isEmpty || invalidAmountExists)
            }
        }
        .padding(22).frame(width: 560, height: 560)
        .alert("Enregistrer des trop-perçus ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer les versements") { commit() }
            Button("Corriger les montants", role: .cancel) {}
        } message: {
            Text("\(overpaidLines.count) versement(s) dépassent le reste à payer, pour un trop-perçu total de "
                 + String(format: "%.3f DT", totalExcess)
                 + " : " + overpaidLines.map { $0.personName }.joined(separator: ", ") + ".")
        }
        .onAppear {
            amounts = Dictionary(uniqueKeysWithValues: records.map { ($0.id, "") })
        }
    }

    private func amountBinding(for record: RemunerationRecord) -> Binding<String> {
        Binding(get: { amounts[record.id] ?? "" }, set: { amounts[record.id] = $0 })
    }

    private func save() {
        guard !payments.isEmpty, !invalidAmountExists else {
            errorMessage = "Vérifiez les montants saisis avant de continuer."
            return
        }
        if !overpaidLines.isEmpty {
            confirmingOverpayment = true
        } else {
            commit()
        }
    }

    private func commit() {
        do {
            try onSave(payments)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RemunerationHistoryView: View {
    let record: RemunerationRecord
    @Environment(\.presentationMode) private var presentationMode
    @State private var entries: [RemunerationHistoryEntry] = []
    @State private var errorMessage: String?
    @State private var showingCorrection = false
    // Corrections enregistrées depuis l'ouverture de cette fenêtre (le record reçu est une copie figée).
    @State private var correctionDelta: Double = 0

    private var historyTotal: Double { entries.reduce(0) { $0 + $1.amount } }
    private var currentPaid: Double { record.paidAmount + correctionDelta }
    private var currentOverpayment: Double { max(0, currentPaid - record.agreedFee) }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Historique des versements").font(.title2.bold())
            Text(record.personName).font(.headline)
            Text("\(record.eventTitle) • \(record.eventDate)")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Total enregistré").font(.caption).foregroundColor(SSTheme.textSecondary)
                    Text(String(format: "%.3f DT", historyTotal)).font(.title3.bold())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Cachet convenu").font(.caption).foregroundColor(SSTheme.textSecondary)
                    Text(String(format: "%.3f DT", record.agreedFee)).font(.title3.bold())
                }
            }
            if currentOverpayment > moneyEpsilon {
                Label(String(format: "Trop-perçu : %.3f DT versés au-delà du montant convenu.", currentOverpayment),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
            }
            Divider()
            if let errorMessage = errorMessage {
                Text(errorMessage).foregroundColor(SSTheme.danger)
            } else if entries.isEmpty {
                EmptyState(title: "Aucun versement", subtitle: "Aucun paiement n'est encore enregistré pour cette rémunération.")
                    .frame(height: 130)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(entries) { entry in
                            HStack(alignment: .top, spacing: 12) {
                                // Les corrections ont un identifiant négatif (voir remunerationPaymentHistory).
                                Image(systemName: entry.id < 0 ? "arrow.uturn.backward.circle" : "banknote")
                                    .foregroundColor(entry.id < 0 ? SSTheme.warning : SSTheme.success)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.note.isEmpty ? "Versement" : entry.note).font(.subheadline.weight(.semibold))
                                    Text(entry.paidAt).font(.caption).foregroundColor(SSTheme.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "%.3f DT", entry.amount))
                                    .font(.subheadline.monospacedDigit().bold())
                            }
                            .padding(11)
                            .ssCard(padding: 0, radius: 9)
                        }
                    }
                }
            }
            HStack {
                Button("Corriger un versement") { showingCorrection = true }
                    .buttonStyle(.bordered)
                    .help("Ajoute une correction tracée (positive ou négative) sans effacer l'historique.")
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(22).frame(width: 520, height: 460)
        .onAppear(perform: loadHistory)
        .sheet(isPresented: $showingCorrection) {
            RemunerationCorrectionForm(personName: record.personName, currentPaid: currentPaid,
                                       agreedFee: record.agreedFee) { amount, note in
                try Database.shared.correctRemunerationPayment(source: record.source, sourceID: record.sourceID,
                                                               amount: amount, note: note)
                correctionDelta += amount
                loadHistory()
            }
            .ssModalSurface()
        }
    }

    private func loadHistory() {
        do {
            entries = try Database.shared.remunerationPaymentHistory(source: record.source, sourceID: record.sourceID)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// Correction tracée d'un versement : montant signé (négatif pour retirer une somme saisie à tort), motif obligatoire.
struct RemunerationCorrectionForm: View {
    let personName: String
    let currentPaid: Double
    let agreedFee: Double
    let onSave: (Double, String) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amountText = ""
    @State private var note = ""
    @State private var errorMessage: String?
    @State private var confirming = false

    // Montant signé : "-50", "-50,5", "+20" ou "20".
    private var amount: Double? {
        let cleaned = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "+", with: "")
        guard let value = Double(cleaned), value.isFinite, abs(value) > 0.0001 else { return nil }
        return value
    }
    private var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var resultingPaid: Double? { amount.map { currentPaid + $0 } }
    private var isValid: Bool {
        guard let paid = resultingPaid else { return false }
        return hasNote && paid >= -0.0001
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Corriger un versement — \(personName)").font(.title2.bold())
            Text(String(format: "Déjà payé : %.3f DT • Montant convenu : %.3f DT", currentPaid, agreedFee))
                .foregroundColor(SSTheme.textSecondary)
            TextField("Montant de la correction (DT), ex. -50 pour retirer 50", text: $amountText)
            TextField("Motif de la correction *", text: $note)
            Text("Rien n'est effacé : la correction s'ajoute à l'historique avec son motif.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            if let paid = resultingPaid {
                if paid < -0.0001 {
                    Text(String(format: "Impossible : le montant payé deviendrait négatif (%.3f DT).", paid))
                        .font(.caption).foregroundColor(SSTheme.danger)
                } else {
                    Text(String(format: "Après correction : payé %.3f DT, ", paid)
                         + (paid > agreedFee + moneyEpsilon
                                ? String(format: "trop-perçu %.3f DT", paid - agreedFee)
                                : String(format: "reste à payer %.3f DT", max(0, agreedFee - paid))))
                        .font(.callout.weight(.semibold))
                }
            } else if !amountText.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Montant invalide : saisissez un nombre différent de zéro, par exemple -50.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer la correction") { confirming = true }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!isValid)
            }
        }
        .padding(24).frame(width: 480)
        .alert("Enregistrer cette correction ?", isPresented: $confirming) {
            Button("Enregistrer") { save() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(String(format: "Correction de %+.3f DT pour ", amount ?? 0)
                 + personName + ". Elle restera visible dans l'historique.")
        }
    }

    private func save() {
        guard let value = amount, isValid else { return }
        do {
            try onSave(value, note.trimmingCharacters(in: .whitespacesAndNewlines))
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RemunerationPaymentForm: View {
    let record: RemunerationRecord
    let onSave: (Double, String) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amountText = ""
    @State private var note = ""
    @State private var errorMessage: String?
    @State private var confirmingOverpayment = false

    private var amount: Double? { parsedAmount(amountText, allowEmpty: false) }
    private var isValid: Bool {
        guard let amount = amount else { return false }
        return amount > 0
    }
    // Part du versement qui dépasse le reste à payer (option A : acceptée après confirmation).
    private var excess: Double {
        guard let amount = amount else { return 0 }
        return max(0, amount - record.remaining)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Versement — \(record.personName)").font(.title2.bold())
            Text("\(record.eventTitle) • \(record.eventDate)")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text(String(format: "Montant convenu : %.3f DT", record.agreedFee))
            Text(String(format: "Déjà payé : %.3f DT", record.paidAmount))
            Text(String(format: "Reste à payer : %.3f DT", record.remaining))
                .fontWeight(.semibold).foregroundColor(SSTheme.warning)
            TextField("Montant versé maintenant (DT)", text: $amountText)
            TextField("Note / mode de paiement (facultatif)", text: $note)
            SSOverpaymentNotice(excess: excess)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") { save() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!isValid)
            }
        }
        .padding(24).frame(width: 460)
        .ssModalSurface()
        .alert("Verser plus que le reste à payer ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer le trop-perçu") { commit() }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Ce versement dépasse le reste à payer de %.3f DT. L'excédent sera enregistré comme trop-perçu.", excess))
        }
        .onAppear { amountText = String(format: "%.3f", record.remaining) }
    }

    private func save() {
        guard amount != nil, isValid else {
            errorMessage = "Saisissez un montant valide, supérieur à zéro."
            return
        }
        if excess > moneyEpsilon {
            confirmingOverpayment = true
        } else {
            commit()
        }
    }

    private func commit() {
        guard let value = amount, isValid else { return }
        do {
            try onSave(value, note.isEmpty ? "Versement enregistré" : note)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
