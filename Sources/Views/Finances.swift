import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct FinanceView: View {
    @State private var rows: [MusicEvent] = []
    @State private var errorMessage: String?
    @State private var refundEvent: MusicEvent?
    @State private var refundTotal: Double = 0

    private var activeRows: [MusicEvent] {
        rows.filter { $0.status != "cancelled" }
    }

    private var revenue: Double {
        activeRows.reduce(0) { $0 + $1.totalAmount }
    }

    private var deposits: Double {
        rows.reduce(0) { $0 + $1.deposit }
    }

    private var balances: Double {
        activeRows.reduce(0) { $0 + $1.balance }
    }

    private var expenses: Double {
        rows.reduce(0) { partial, event in
            let costs = Database.shared.eventCostTotals(eventID: event.id)
            // Même périmètre que l'écran Charges : cachets artistes inclus.
            return partial + costs.expenses + costs.staff + costs.rentals + costs.artists
        }
    }

    private var operatingResult: Double {
        revenue - expenses
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection
            metricsSection
            detailSection
            footerSection
        }
        .onAppear(perform: reload)
        .sheet(item: $refundEvent, onDismiss: reload) { event in
            RefundFormView(event: event) { amount, note in
                try Database.shared.addEventRefund(eventID: event.id, amount: amount, note: note)
            }
            .ssModalSurface()
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Vue financière").font(.title2.bold())
                Text("Synthèse des prestations enregistrées")
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button(action: reload) {
                Label("Actualiser", systemImage: "arrow.clockwise")
            }
        }
    }

    private var metricsSection: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ],
            spacing: 12
        ) {
            FinanceMetric(title: "Chiffre d'affaires prévu", value: revenue, tint: .blue)
            FinanceMetric(title: "Acomptes conservés", value: deposits, tint: .teal)
            FinanceMetric(title: "Remboursements effectués", value: refundTotal, tint: .orange)
            FinanceMetric(title: "Soldes à encaisser", value: balances, tint: .orange)
            FinanceMetric(title: "Charges enregistrées", value: expenses, tint: .red)
            FinanceMetric(
                title: "Résultat opérationnel provisoire",
                value: operatingResult,
                tint: operatingResult >= 0 ? .green : .red
            )
        }
    }

    @ViewBuilder
    private var detailSection: some View {
        Text("Détail par prestation").font(.headline)
        Text("Les prestations annulées sont exclues du chiffre d'affaires prévu. Les acomptes conservés diminuent automatiquement à chaque remboursement enregistré.")
            .font(.caption)
            .foregroundColor(SSTheme.textSecondary)

        if rows.isEmpty {
            EmptyState(
                title: "Aucune donnée financière",
                subtitle: "Créez une prestation dans Agenda pour commencer le suivi."
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 9) {
                    ForEach(rows) { event in
                        FinanceEventRow(event: event) {
                            refundEvent = event
                        }
                    }
                }
                .padding(2)
            }
            .background(SSTheme.background)
        }
    }

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Attention : le résultat est provisoire. Il inclut les cachets des artistes, le personnel, les locations et les dépenses saisies, mais pas les impôts ni les frais généraux non saisis.")
                .font(.caption)
                .foregroundColor(.secondary)
            if let errorMessage = errorMessage {
                Text(errorMessage).foregroundColor(.red)
            }
        }
    }

    private func reload() {
        do {
            rows = try Database.shared.events()
            refundTotal = try Database.shared.totalRefunds()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct FinanceEventRow: View {
    let event: MusicEvent
    let onRefund: () -> Void

    private var costs: (expenses: Double, staff: Double, rentals: Double, artists: Double) {
        Database.shared.eventCostTotals(eventID: event.id)
    }

    private var totalCosts: Double {
        // Même périmètre que l'écran Charges : cachets artistes inclus.
        let current = costs
        return current.expenses + current.staff + current.rentals + current.artists
    }

    private var refunds: [EventRefund] {
        (try? Database.shared.eventRefunds(eventID: event.id)) ?? []
    }

    private var refundedTotal: Double {
        refunds.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            titleLine
            Text("\(event.eventDate) • \(event.clientName.isEmpty ? "Client non précisé" : event.clientName)")
                .font(.caption)
                .foregroundColor(SSTheme.textSecondary)
            amountsLine

            if event.status == "cancelled" {
                refundLine
                refundHistory
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private var titleLine: some View {
        HStack {
            Text(event.title)
                .font(.headline)
                .foregroundColor(SSTheme.textPrimary)
            Spacer()
            Text(String(format: "%.3f DT", event.totalAmount))
                .font(.headline.monospacedDigit())
                .foregroundColor(SSTheme.textPrimary)
        }
    }

    private var amountsLine: some View {
        HStack {
            Text(String(format: "Acompte conservé %.3f DT", event.deposit))
            Text("•")
            Text(String(format: "Solde %.3f DT", event.balance))
            Spacer()
            Text(String(format: "Charges %.3f DT", totalCosts))
        }
        .font(.caption.monospacedDigit())
        .foregroundColor(SSTheme.textSecondary)
    }

    private var refundLine: some View {
        HStack {
            Text(String(format: "Remboursé : %.3f DT", refundedTotal))
                .font(.caption)
                .foregroundColor(SSTheme.textSecondary)
            Spacer()
            if event.deposit > moneyEpsilon {
                Button(action: onRefund) {
                    Label("Enregistrer un remboursement", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.borderedProminent)
                .tint(SSTheme.accent)
            } else {
                Text("Aucun acompte à rembourser")
                    .font(.caption)
                    .foregroundColor(SSTheme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var refundHistory: some View {
        ForEach(refunds) { refund in
            HStack {
                Text(refund.refundDate)
                Text(String(format: "• %.3f DT", refund.amount))
                if !refund.note.isEmpty {
                    Text("• " + refund.note).lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundColor(SSTheme.textSecondary)
        }
    }
}

struct RefundFormView: View {
    let event: MusicEvent
    let onSave: (Double, String) throws -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var amountText: String
    @State private var note = ""
    @State private var errorMessage: String?

    init(event: MusicEvent, onSave: @escaping (Double, String) throws -> Void) {
        self.event = event
        self.onSave = onSave
        _amountText = State(initialValue: String(format: "%.3f", event.deposit))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enregistrer un remboursement").font(.title2.bold())
            Text(event.title).font(.headline)
            Text("\(event.eventDate) • Acompte disponible : \(String(format: "%.3f", event.deposit)) DT")
                .font(.caption).foregroundColor(SSTheme.textSecondary)

            Text("Montant remboursé (DT)").font(.caption.bold())
            TextField("Ex. 500,000", text: $amountText)

            Text("Motif / référence (facultatif)").font(.caption.bold())
            TextField("Virement, espèces, référence…", text: $note)

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }

            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Valider le remboursement") { save() }
                    .buttonStyle(.borderedProminent)
                    .tint(SSTheme.accent)
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    private func save() {
        let normalized = amountText.replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(normalized), amount > 0 else {
            errorMessage = "Saisissez un montant valide supérieur à zéro."
            return
        }
        guard amount <= event.deposit + 0.0001 else {
            errorMessage = String(format: "Le montant ne peut pas dépasser %.3f DT.", event.deposit)
            return
        }
        do {
            try onSave(amount, note)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
