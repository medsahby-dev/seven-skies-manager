import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct EventChargesView: View {
    @Environment(\.presentationMode) private var presentationMode
    let event: MusicEvent
    @State private var expenses: [EventExpense] = []
    @State private var showingExpense = false
    @State private var showingStaff = false
    @State private var showingRental = false
    @State private var showingArtist = false
    @State private var showingEnsemble = false
    @State private var selectedFeeForPayment: EventArtistFee?
    @State private var selectedFeeForEdit: EventArtistFee?
    @State private var selectedFeeForHistory: EventArtistFee?
    @State private var artistFees: [EventArtistFee] = []
    @State private var staffLines: [EventStaffAssignment] = []
    @State private var rentalLines: [EventRental] = []
    @State private var pendingDeletion: ChargeDeletion?
    @State private var totals = (expenses: 0.0, staff: 0.0, rentals: 0.0, artists: 0.0)
    @State private var errorMessage: String?

    // Ligne de charge dont la suppression attend confirmation.
    private enum ChargeDeletion: Identifiable {
        case expense(EventExpense)
        case rental(EventRental)
        case staff(EventStaffAssignment)

        var id: String {
            switch self {
            case .expense(let item): return "expense-\(item.id)"
            case .rental(let item): return "rental-\(item.id)"
            case .staff(let item): return "staff-\(item.id)"
            }
        }

        var label: String {
            switch self {
            case .expense(let item): return "la dépense « \(item.description) »"
            case .rental(let item): return "la location « \(item.equipment) » (\(item.supplier))"
            case .staff(let item): return "l'affectation de \(item.name)"
            }
        }
    }

    private var totalCosts: Double { totals.expenses + totals.staff + totals.rentals + totals.artists }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Charges — \(event.title)").ssModalTitle()
            Text("\(event.eventDate) • \(event.startTime.isEmpty ? "Horaire non renseigné" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime)) • \(event.venue)")
                .foregroundColor(.secondary)
            if !event.venueAddress.isEmpty {
                Text(event.venueAddress).font(.caption).foregroundColor(.secondary)
            }
            HStack(spacing: 10) {
                Button("Ajouter une dépense") { showingExpense = true }
                Button("Ajouter du staff") { showingStaff = true }
                Button("Location sonorisation") { showingRental = true }
                Button("Affecter un artiste") { showingArtist = true }
                Button("Affecter une formation") { showingEnsemble = true }
            }
            .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            List {
                Section("Dépenses diverses") {
                    if expenses.isEmpty {
                        Text("Aucune dépense diverse").foregroundColor(.secondary)
                    } else {
                        ForEach(expenses) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.description).font(.headline)
                                    Text("\(item.category) • \(item.supplier) • \(item.paymentStatus)")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.3f DT", item.amount))
                                deleteButton(.expense(item))
                            }
                        }
                    }
                }
                Section("Cachets des artistes") {
                    if artistFees.isEmpty {
                        Text("Aucun artiste affecté à cette prestation").foregroundColor(.secondary)
                    } else {
                        ForEach(artistFees) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.artistName).font(.headline)
                                    Text(String(format: "Convenu %.3f DT • Payé %.3f DT • Reste %.3f DT",
                                                item.agreedFee, item.paidAmount, item.remaining))
                                        .font(.caption).foregroundColor(.secondary)
                                    if item.overpayment > moneyEpsilon {
                                        Label(String(format: "Trop-perçu %.3f DT", item.overpayment),
                                              systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(SSTheme.warning)
                                    }
                                }
                                Spacer()
                                Button("Modifier") { selectedFeeForEdit = item }
                                    .buttonStyle(.bordered)
                                Button("Paiement") { selectedFeeForPayment = item }
                                    .buttonStyle(.bordered)
                                Button("Historique") { selectedFeeForHistory = item }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }
                Section("Personnel") {
                    if staffLines.isEmpty {
                        Text("Aucun membre du personnel affecté").foregroundColor(.secondary)
                    } else {
                        ForEach(staffLines) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name).font(.headline)
                                    Text([item.role, item.staffType == "permanent" ? "Permanent" : "Occasionnel"]
                                            .filter { !$0.isEmpty }.joined(separator: " • "))
                                        .font(.caption).foregroundColor(.secondary)
                                    Text(String(format: "Convenu %.3f DT • Payé %.3f DT", item.agreedFee, item.paidAmount))
                                        .font(.caption).foregroundColor(.secondary)
                                    if item.overpayment > moneyEpsilon {
                                        Label(String(format: "Trop-perçu %.3f DT", item.overpayment),
                                              systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
                                    }
                                }
                                Spacer()
                                if item.paidAmount > 0.0001 {
                                    Text("Versements dans Rémunérations")
                                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                                } else {
                                    deleteButton(.staff(item))
                                }
                            }
                        }
                    }
                }
                Section("Locations de matériel") {
                    if rentalLines.isEmpty {
                        Text("Aucune location enregistrée").foregroundColor(.secondary)
                    } else {
                        ForEach(rentalLines) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.equipment).font(.headline)
                                    Text(item.supplier + String(format: " • location %.3f + livraison %.3f + installation %.3f DT",
                                                item.rentalAmount, item.deliveryAmount, item.installationAmount))
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.3f DT", item.total))
                                deleteButton(.rental(item))
                            }
                        }
                    }
                }
                Section("Récapitulatif") {
                    HStack { Text("Cachets artistes"); Spacer(); Text(String(format: "%.3f DT", totals.artists)) }
                    HStack { Text("Dépenses diverses"); Spacer(); Text(String(format: "%.3f DT", totals.expenses)) }
                    HStack { Text("Staff"); Spacer(); Text(String(format: "%.3f DT", totals.staff)) }
                    HStack { Text("Locations"); Spacer(); Text(String(format: "%.3f DT", totals.rentals)) }
                    HStack {
                        Text("Total des charges").bold()
                        Spacer()
                        Text(String(format: "%.3f DT", totalCosts)).bold()
                    }
                    HStack {
                        Text("Résultat opérationnel provisoire")
                        Spacer()
                        Text(String(format: "%.3f DT", event.totalAmount - totalCosts))
                            .foregroundColor(event.totalAmount - totalCosts >= 0 ? .green : .red)
                    }
                }
            }
            .listStyle(.inset)
            .background(SSTheme.surface)
            .cornerRadius(10)
            if let errorMessage = errorMessage { Text(errorMessage).font(.system(size: 13)).foregroundColor(SSTheme.danger) }
            HStack {
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }
        }
        .padding(24).frame(minWidth: 760, minHeight: 560)
        .onAppear(perform: reload)
        .sheet(isPresented: $showingExpense) {
            ExpenseForm { category, description, supplier, amount, status in
                do {
                    try Database.shared.addExpense(eventID: event.id, category: category,
                        description: description, supplier: supplier, amount: amount, paymentStatus: status)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingStaff) {
            StaffExpenseForm { name, role, type, fee in
                do {
                    try Database.shared.addStaffExpense(eventID: event.id, name: name,
                        role: role, staffType: type, fee: fee)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingRental) {
            RentalForm { supplier, equipment, rental, delivery, installation in
                do {
                    try Database.shared.addRentalExpense(eventID: event.id, supplier: supplier,
                        equipment: equipment, rental: rental, delivery: delivery, installation: installation)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingEnsemble, onDismiss: reload) {
            AssignEnsembleSheet(event: event) { reload() }
        }
        .sheet(isPresented: $showingArtist) {
            ArtistFeeForm { artistID, artistName, defaultFee, agreedFee, paidAmount in
                do {
                    try Database.shared.addArtistFee(eventID: event.id, artistID: artistID,
                        artistName: artistName, defaultFee: defaultFee,
                        agreedFee: agreedFee, paidAmount: paidAmount)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedFeeForPayment) { fee in
            ArtistFeePaymentForm(fee: fee) { paymentAmount, note in
                do {
                    try Database.shared.updateArtistFeePayment(id: fee.id,
                        paymentAmount: paymentAmount, note: note)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedFeeForEdit) { fee in
            ArtistFeeEditForm(fee: fee) { newFee, note in
                do {
                    try Database.shared.updateArtistAgreedFee(id: fee.id, newFee: newFee, note: note)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedFeeForHistory) { fee in
            ArtistFeeHistoryView(fee: fee).ssModalSurface()
        }
        .alert(item: $pendingDeletion) { deletion in
            Alert(title: Text("Supprimer cette ligne ?"),
                  message: Text("Vous allez supprimer \(deletion.label). Cette suppression est définitive."),
                  primaryButton: .destructive(Text("Supprimer")) { performDeletion(deletion) },
                  secondaryButton: .cancel(Text("Annuler")))
        }
    }

    private func deleteButton(_ deletion: ChargeDeletion) -> some View {
        Button { pendingDeletion = deletion } label: {
            Image(systemName: "trash").foregroundColor(SSTheme.danger)
        }
        .buttonStyle(.borderless)
        .help("Supprimer cette ligne")
    }

    private func performDeletion(_ deletion: ChargeDeletion) {
        do {
            switch deletion {
            case .expense(let item): try Database.shared.deleteExpense(id: item.id)
            case .rental(let item): try Database.shared.deleteRental(id: item.id)
            case .staff(let item): try Database.shared.deleteStaffAssignment(id: item.id)
            }
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
        reload()
    }

    private func reload() {
        do {
            expenses = try Database.shared.expenses(eventID: event.id)
            artistFees = try Database.shared.eventArtistFees(eventID: event.id)
            staffLines = try Database.shared.staffAssignments(eventID: event.id)
            rentalLines = try Database.shared.rentals(eventID: event.id)
        } catch {
            errorMessage = "Lecture des charges impossible : \(error.localizedDescription)"
        }
        totals = Database.shared.eventCostTotals(eventID: event.id)
    }
}

struct ArtistFeeForm: View {
    let save: (Int, String, Double, Double, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var artists: [Artist] = []
    @State private var selectedArtistID = 0
    @State private var agreedFee = ""
    @State private var paidAmount = "0"
    @State private var confirmingOverpayment = false

    private var selectedArtist: Artist? { artists.first(where: { $0.id == selectedArtistID }) }
    private var agreedValue: Double? { parsedAmount(agreedFee, allowEmpty: false) }
    private var paidValue: Double? { parsedAmount(paidAmount) }
    private var excess: Double {
        guard let agreed = agreedValue, let paid = paidValue else { return 0 }
        return max(0, paid - agreed)
    }
    private var canSave: Bool { selectedArtist != nil && agreedValue != nil && paidValue != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Affecter un artiste").font(.title2.bold())
            if artists.isEmpty {
                Text("Ajoutez d'abord un artiste dans le menu Artistes.")
                    .foregroundColor(.secondary)
            } else {
                Picker("Artiste", selection: $selectedArtistID) {
                    ForEach(artists) { artist in
                        Text(artist.name).tag(artist.id)
                    }
                }
                if let artist = selectedArtist {
                    Text(String(format: "Cachet habituel : %.3f DT", artist.fee))
                        .font(.caption).foregroundColor(.secondary)
                }
                TextField("Cachet convenu pour cet événement (DT)", text: $agreedFee)
                TextField("Montant déjà payé (DT)", text: $paidAmount)
                if agreedValue == nil || paidValue == nil {
                    Text("Montant invalide : saisissez des nombres positifs.")
                        .font(.caption).foregroundColor(SSTheme.danger)
                }
                SSOverpaymentNotice(excess: excess,
                    detail: "Le montant déjà payé dépasse le cachet convenu. Il sera enregistré après confirmation.")
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    if excess > moneyEpsilon { confirmingOverpayment = true } else { commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
            }
        }
        .padding(24).frame(width: 460)
        .ssModalSurface()
        .alert("Enregistrer un trop-perçu ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer le trop-perçu") { commit() }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Le montant déjà payé dépasse de %.3f DT le cachet convenu.", excess))
        }
        .onAppear {
            artists = (try? Database.shared.artistChoices()) ?? []
            if let first = artists.first {
                selectedArtistID = first.id
                agreedFee = String(format: "%.3f", first.fee)
            }
        }
    }

    private func commit() {
        guard let artist = selectedArtist, let agreed = agreedValue, let paid = paidValue else { return }
        save(artist.id, artist.name, artist.fee, agreed, paid)
        presentationMode.wrappedValue.dismiss()
    }
}

struct ArtistFeeEditForm: View {
    let fee: EventArtistFee
    let save: (Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amount = ""
    @State private var note = ""
    @State private var confirmingOverpayment = false

    private var newFee: Double? { parsedAmount(amount, allowEmpty: false) }
    private var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    // Trop-perçu qui résulterait du nouveau cachet, au-delà de celui qui existe déjà.
    private var resultingExcess: Double {
        guard let value = newFee else { return 0 }
        return max(0, fee.paidAmount - value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Modifier le cachet — \(fee.artistName)").font(.title2.bold())
            Text(String(format: "Ancien cachet : %.3f DT • Déjà payé : %.3f DT", fee.agreedFee, fee.paidAmount))
                .foregroundColor(.secondary)
            TextField("Nouveau cachet convenu (DT)", text: $amount)
            TextField("Motif de la modification *", text: $note)
            if newFee == nil {
                Text("Cachet invalide : saisissez un nombre positif.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            } else if !hasNote {
                Text("Le motif est obligatoire : il est conservé dans l'historique du cachet.")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
            SSOverpaymentNotice(excess: resultingExcess,
                detail: "Le nouveau cachet est inférieur aux sommes déjà versées. La différence apparaîtra comme trop-perçu.")
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    if resultingExcess > fee.overpayment + moneyEpsilon { confirmingOverpayment = true } else { commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(newFee == nil || !hasNote)
            }
        }
        .padding(24).frame(width: 440)
        .ssModalSurface()
        .alert("Créer un trop-perçu ?", isPresented: $confirmingOverpayment) {
            Button("Confirmer le nouveau cachet") { commit() }
            Button("Corriger", role: .cancel) {}
        } message: {
            Text(String(format: "Avec ce cachet, l'artiste aura reçu %.3f DT de plus que le montant convenu.", resultingExcess))
        }
        .onAppear { amount = String(format: "%.3f", fee.agreedFee) }
    }

    private func commit() {
        guard let value = newFee, hasNote else { return }
        save(value, note.trimmingCharacters(in: .whitespacesAndNewlines))
        presentationMode.wrappedValue.dismiss()
    }
}

struct ArtistFeeHistoryView: View {
    @Environment(\.presentationMode) private var presentationMode
    let fee: EventArtistFee
    @State private var rows: [ArtistFeeHistoryEntry] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Historique — \(fee.artistName)").font(.title2.bold())
            Text(String(format: "Cachet actuel : %.3f DT • Payé : %.3f DT • Reste : %.3f DT",
                        fee.agreedFee, fee.paidAmount, fee.remaining))
                .font(.caption).foregroundColor(.secondary)
            if fee.overpayment > moneyEpsilon {
                Label(String(format: "Trop-perçu : %.3f DT", fee.overpayment), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
            }
            if rows.isEmpty {
                Text("Aucun mouvement enregistré pour le moment.")
                    .foregroundColor(.secondary)
            } else {
                List(rows) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.entryType).font(.headline)
                            Text([row.createdAt, row.note].filter { !$0.isEmpty }.joined(separator: " • "))
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text(String(format: "%+.3f DT", row.amount))
                            .monospacedDigit()
                    }
                }
            }
            HStack { Spacer(); Button("Fermer") { presentationMode.wrappedValue.dismiss() } }
        }
        .padding(20).frame(minWidth: 560, minHeight: 380)
        .onAppear { rows = (try? Database.shared.artistFeeHistory(id: fee.id)) ?? [] }
    }
}

struct ArtistFeePaymentForm: View {
    let fee: EventArtistFee
    let save: (Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var paymentAmount = ""
    @State private var note = ""
    @State private var confirmingOverpayment = false

    private var enteredAmount: Double? { parsedAmount(paymentAmount, allowEmpty: false) }
    private var remaining: Double { max(0, fee.agreedFee - fee.paidAmount) }
    private var isValid: Bool {
        guard let amount = enteredAmount else { return false }
        return amount > 0
    }
    // Part du versement qui dépasse le reste à payer (même règle que le module Rémunérations).
    private var excess: Double {
        guard let amount = enteredAmount else { return 0 }
        return max(0, amount - remaining)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enregistrer un versement — \(fee.artistName)").font(.title2.bold())
            Text(String(format: "Cachet convenu : %.3f DT", fee.agreedFee))
                .foregroundColor(.secondary)
            Text(String(format: "Déjà payé : %.3f DT", fee.paidAmount))
                .foregroundColor(.secondary)
            Text(String(format: "Reste à payer : %.3f DT", remaining))
                .fontWeight(.semibold)
            TextField("Montant du nouveau versement (DT)", text: $paymentAmount)
            TextField("Note / mode de paiement (facultatif)", text: $note)
            Text("Saisissez uniquement le montant que vous versez maintenant.")
                .font(.caption).foregroundColor(.secondary)
            SSOverpaymentNotice(excess: excess)
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    if excess > moneyEpsilon { confirmingOverpayment = true } else { commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValid)
            }
        }
        .padding(24).frame(width: 440)
        .ssModalSurface()
        .alert("Verser plus que le reste à payer ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer le trop-perçu") { commit() }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Ce versement dépasse le reste à payer de %.3f DT. L'excédent sera enregistré comme trop-perçu.", excess))
        }
        .onAppear { paymentAmount = remaining > moneyEpsilon ? String(format: "%.3f", remaining) : "" }
    }

    private func commit() {
        guard let amount = enteredAmount, amount > 0 else { return }
        save(amount, note)
        presentationMode.wrappedValue.dismiss()
    }
}

struct ExpenseForm: View {
    let save: (String, String, String, Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var category = "Transport"
    @State private var description = ""
    @State private var supplier = ""
    @State private var amount = ""
    @State private var status = "pending"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nouvelle dépense").font(.title2.bold())
            Picker("Catégorie", selection: $category) {
                ForEach(["Transport", "Repas", "Hébergement", "Communication", "Sous-traitance", "Autre"], id: \.self) { Text($0) }
            }
            TextField("Description", text: $description)
            TextField("Fournisseur", text: $supplier)
            TextField("Montant (DT)", text: $amount)
            Picker("Paiement", selection: $status) {
                Text("En attente").tag("pending")
                Text("Payé").tag("paid")
                Text("Partiellement payé").tag("partial")
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let value = parsedAmount(amount, allowEmpty: false), value > 0 else { return }
                    save(category, description, supplier, value, status)
                    presentationMode.wrappedValue.dismiss()
                }.disabled(description.trimmingCharacters(in: .whitespaces).isEmpty || (parsedAmount(amount, allowEmpty: false) ?? 0) <= 0)
            }
        }.padding(24).frame(width: 420)
        .ssModalSurface()
    }
}

struct StaffExpenseForm: View {
    let save: (String, String, String, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var role = ""
    @State private var type = "occasional"
    @State private var fee = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Affecter un membre du staff").font(.title2.bold())
            TextField("Nom complet", text: $name)
            TextField("Fonction (sonorisation, matériel, manutention…)", text: $role)
            Picker("Type de collaboration", selection: $type) {
                Text("Permanent").tag("permanent")
                Text("Occasionnel").tag("occasional")
            }
            TextField("Rémunération (DT)", text: $fee)
            if parsedAmount(fee) == nil {
                Text("Rémunération invalide : saisissez un nombre positif.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let feeValue = parsedAmount(fee) else { return }
                    save(name, role, type, feeValue)
                    presentationMode.wrappedValue.dismiss()
                }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || parsedAmount(fee) == nil)
            }
        }.padding(24).frame(width: 420)
        .ssModalSurface()
    }
}

struct RentalForm: View {
    let save: (String, String, Double, Double, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var supplier = ""
    @State private var equipment = "Sonorisation complète"
    @State private var rental = ""
    @State private var delivery = "0"
    @State private var installation = "0"
    private func number(_ value: String) -> Double {
        parsedAmount(value) ?? 0
    }
    // Une saisie illisible n'est plus convertie en 0 en silence : l'enregistrement est bloqué.
    private var hasInvalidAmount: Bool {
        parsedAmount(rental) == nil || parsedAmount(delivery) == nil || parsedAmount(installation) == nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Location externe de sonorisation").font(.title2.bold())
            TextField("Prestataire / fournisseur", text: $supplier)
            TextField("Matériel loué", text: $equipment)
            TextField("Prix de location (DT)", text: $rental)
            TextField("Livraison (DT)", text: $delivery)
            TextField("Installation (DT)", text: $installation)
            Text("Total location : \(String(format: "%.3f DT", number(rental) + number(delivery) + number(installation)))")
                .font(.headline).foregroundColor(.teal)
            if hasInvalidAmount {
                Text("Un des montants est invalide : saisissez des nombres positifs.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard !hasInvalidAmount else { return }
                    save(supplier, equipment, number(rental), number(delivery), number(installation))
                    presentationMode.wrappedValue.dismiss()
                }.disabled(supplier.trimmingCharacters(in: .whitespaces).isEmpty || number(rental) <= 0 || hasInvalidAmount)
            }
        }.padding(24).frame(width: 440)
        .ssModalSurface()
    }
}
