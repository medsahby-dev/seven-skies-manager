import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Écran Documents : registre numéroté des devis, reçus, contrats et récapitulatifs

struct DocumentsView: View {
    @State private var rows: [DocumentRecord] = []
    @State private var typeFilter = "all"
    @State private var searchText = ""
    @State private var showingNew = false
    @State private var cancelling: DocumentRecord?
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    private var typeOptions: [SSDropdownOption<String>] {
        [SSDropdownOption(title: "Tous les types", value: "all")]
            + DocumentType.allCases.map { SSDropdownOption(title: $0.title, value: $0.rawValue) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Documents").font(.title2.bold())
                    Text("Devis, reçus, contrats et récapitulatifs, numérotés et conservés")
                        .foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Button { showingNew = true } label: { Label("Nouveau document", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            HStack(spacing: 10) {
                SSDropdown(title: "Type", selection: $typeFilter, options: typeOptions)
                    .frame(width: 230)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("Rechercher (numéro, client, prestation)…", text: $searchText)
                        .textFieldStyle(.plain)
                }
                .padding(9)
                .background(SSTheme.input)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(SSTheme.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            if let infoMessage = infoMessage {
                Text(infoMessage).font(.caption).foregroundColor(SSTheme.success)
            }

            if rows.isEmpty {
                EmptyState(title: searchText.isEmpty && typeFilter == "all" ? "Aucun document" : "Aucun résultat",
                           subtitle: "Les documents générés depuis cet écran apparaîtront ici avec leur numéro.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(rows) { record in
                            documentRow(record)
                        }
                    }
                    .padding(2)
                }
            }
        }
        .onAppear(perform: reload)
        .onChange(of: typeFilter) { _ in reload() }
        .onChange(of: searchText) { _ in reload() }
        .sheet(isPresented: $showingNew, onDismiss: reload) {
            NewDocumentForm { number in
                infoMessage = "Document \(number) enregistré."
            }
            .ssModalSurface()
        }
        .sheet(item: $cancelling, onDismiss: reload) { record in
            CancelDocumentForm(record: record) { reason in
                try Database.shared.cancelDocument(id: record.id, reason: reason)
            }
            .ssModalSurface()
        }
    }

    private func documentRow(_ record: DocumentRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(record.number).font(.headline.monospacedDigit())
                    .foregroundColor(record.cancelled ? SSTheme.textSecondary : SSTheme.textPrimary)
                    .strikethrough(record.cancelled)
                Text(record.type.title.uppercased())
                    .font(.system(size: 9, weight: .bold)).foregroundColor(SSTheme.accent)
                if record.cancelled {
                    Text("ANNULÉ")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(SSTheme.danger.opacity(0.12))
                        .foregroundColor(SSTheme.danger)
                        .clipShape(Capsule())
                }
                Spacer()
                if record.type == .paymentReceipt || record.type == .depositReceipt || record.amount > 0 {
                    Text(DocumentRenderer.money(record.amount)).font(.callout.monospacedDigit())
                }
            }
            Text([DocumentRenderer.displayDate(DocumentRenderer.issueDate(fromRegistry: record.createdAt)),
                  record.clientName.isEmpty ? "Client non précisé" : record.clientName,
                  record.eventTitle].filter { !$0.isEmpty }.joined(separator: " • "))
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            if !record.note.isEmpty {
                Text(record.note).font(.caption).foregroundColor(SSTheme.textSecondary).lineLimit(2)
            }
            HStack(spacing: 8) {
                Spacer()
                if record.fileExists {
                    Button("Ouvrir") { NSWorkspace.shared.open(URL(fileURLWithPath: record.filePath)) }
                        .buttonStyle(.bordered).controlSize(.small)
                    Button("Afficher dans le Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: record.filePath)])
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                } else {
                    Label("Fichier introuvable", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundColor(SSTheme.warning)
                    Button("Régénérer") { regenerate(record) }
                        .buttonStyle(.bordered).controlSize(.small)
                        .help("Recrée le PDF avec le même numéro")
                }
                if !record.cancelled {
                    Button("Annuler") { cancelling = record }
                        .buttonStyle(.bordered).controlSize(.small)
                        .foregroundColor(SSTheme.danger)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private func reload() {
        do {
            rows = try Database.shared.documents(type: DocumentType(rawValue: typeFilter), search: searchText)
            errorMessage = nil
        } catch {
            errorMessage = "Lecture du registre impossible : \(error.localizedDescription)"
        }
    }

    /// Recrée le PDF d'un document du registre, avec le même numéro et la même date d'émission.
    private func regenerate(_ record: DocumentRecord) {
        infoMessage = nil
        guard let eventID = record.eventID,
              let event = (try? Database.shared.events())?.first(where: { $0.id == eventID }) else {
            errorMessage = "La prestation de ce document est introuvable : régénération impossible."
            return
        }
        guard let url = DocumentExport.askDestination(suggestedName: record.number) else { return }
        let text = DocumentRenderer.text(type: record.type, number: record.number, event: event,
                                         costs: Database.shared.eventCostTotals(eventID: event.id),
                                         amount: record.amount,
                                         issuedOn: DocumentRenderer.issueDate(fromRegistry: record.createdAt))
        guard DocumentRenderer.writePDF(text: text, to: url) else {
            errorMessage = "Le PDF n'a pas pu être écrit à cet emplacement."
            return
        }
        do {
            try Database.shared.updateDocumentFilePath(id: record.id, path: url.path)
            infoMessage = "Document \(record.number) régénéré."
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
        reload()
    }
}

enum DocumentExport {
    static func askDestination(suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = suggestedName + ".pdf"
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }
}

// MARK: - Nouveau document

struct NewDocumentForm: View {
    let onSaved: (String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var events: [MusicEvent] = []
    @State private var eventID = -1
    @State private var type: DocumentType = .quote
    @State private var amountText = ""
    @State private var errorMessage: String?

    private var selectedEvent: MusicEvent? { events.first { $0.id == eventID } }
    private var paymentAmount: Double? { parsedAmount(amountText, allowEmpty: false) }

    private var documentAmount: Double {
        guard let event = selectedEvent else { return 0 }
        switch type {
        case .quote, .contract, .summary: return event.totalAmount
        case .depositReceipt: return event.deposit
        case .paymentReceipt: return paymentAmount ?? 0
        }
    }

    private var canSave: Bool {
        guard selectedEvent != nil else { return false }
        if type == .paymentReceipt { return (paymentAmount ?? 0) > 0 }
        if type == .depositReceipt { return (selectedEvent?.deposit ?? 0) > 0 }
        return true
    }

    private var previewText: String {
        guard let event = selectedEvent else { return "Choisissez une prestation." }
        return DocumentRenderer.text(type: type, number: "(numéro attribué à l'enregistrement)", event: event,
                                     costs: Database.shared.eventCostTotals(eventID: event.id),
                                     amount: paymentAmount ?? 0, issuedOn: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nouveau document").ssModalTitle()
            if events.isEmpty {
                Text("Créez d'abord une prestation dans l'Agenda ou l'écran Prestations.")
                    .foregroundColor(SSTheme.textSecondary)
            } else {
                Text("PRESTATION").ssModalSection()
                SSDropdown(title: "Prestation", selection: $eventID,
                           options: events.map { SSDropdownOption(title: "\($0.eventDate) — \($0.title)"
                                                                    + ($0.clientName.isEmpty ? "" : " (\($0.clientName))"),
                                                                  value: $0.id) })
                Text("TYPE DE DOCUMENT").ssModalSection()
                SSDropdown(title: "Type", selection: $type,
                           options: DocumentType.allCases.map { SSDropdownOption(title: $0.title, value: $0) })
                if type == .paymentReceipt {
                    TextField("Montant encaissé (DT)", text: $amountText)
                    Text("Le reçu mentionne ce montant et le solde restant. Il ne modifie pas l'acompte enregistré de la prestation.")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                if type == .depositReceipt, let event = selectedEvent, event.deposit <= 0 {
                    Text("Aucun acompte n'est enregistré pour cette prestation.")
                        .font(.caption).foregroundColor(SSTheme.warning)
                }
                Text("APERÇU").ssModalSection()
                ScrollView {
                    Text(previewText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(SSTheme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(minHeight: 220)
                .background(SSTheme.surface)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SSTheme.border, lineWidth: 1))
                .cornerRadius(8)
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer le PDF…") { save() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!canSave)
            }
        }
        .padding(24)
        .frame(minWidth: 620, idealWidth: 660, minHeight: 600, idealHeight: 660)
        .onAppear {
            events = (try? Database.shared.events()) ?? []
            if eventID == -1, let first = events.first { eventID = first.id }
        }
    }

    private func save() {
        guard let event = selectedEvent, canSave else { return }
        guard let url = DocumentExport.askDestination(suggestedName: "\(type.prefix)-\(event.title)") else { return }
        do {
            let issued = Date()
            let number = try Database.shared.createDocument(type: type, eventID: event.id,
                                                            clientName: event.clientName, amount: documentAmount)
            let text = DocumentRenderer.text(type: type, number: number, event: event,
                                             costs: Database.shared.eventCostTotals(eventID: event.id),
                                             amount: paymentAmount ?? 0, issuedOn: issued)
            guard DocumentRenderer.writePDF(text: text, to: url) else {
                // Le numéro reste au registre ; le PDF pourra être régénéré depuis la liste.
                errorMessage = "Le document \(number) est inscrit au registre, mais le PDF n'a pas pu être écrit. Utilisez « Régénérer »."
                return
            }
            if let record = try Database.shared.documents(search: number).first(where: { $0.number == number }) {
                try Database.shared.updateDocumentFilePath(id: record.id, path: url.path)
            }
            onSaved(number)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Annulation d'un document (motif obligatoire)

struct CancelDocumentForm: View {
    let record: DocumentRecord
    let onConfirm: (String) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var reason = ""
    @State private var confirming = false
    @State private var errorMessage: String?

    private var hasReason: Bool { !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Annuler le document \(record.number)").ssModalTitle()
            Text("Le document reste au registre avec son numéro, marqué « annulé ». Son numéro ne sera jamais réutilisé.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("Motif de l'annulation *", text: $reason)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
                Button("Annuler le document") { confirming = true }
                    .buttonStyle(.borderedProminent).tint(SSTheme.danger)
                    .disabled(!hasReason)
            }
        }
        .padding(24).frame(width: 480)
        .alert("Confirmer l'annulation ?", isPresented: $confirming) {
            Button("Annuler le document", role: .destructive) { commit() }
            Button("Ne pas annuler", role: .cancel) {}
        } message: {
            Text("Le document \(record.number) sera marqué comme annulé. Cette action est définitive.")
        }
    }

    private func commit() {
        do {
            try onConfirm(reason)
            presentationMode.wrappedValue.dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

// MARK: - Carte « Coordonnées de la troupe » (écran Paramètres)

struct OrganizationSettingsCard: View {
    @AppStorage(OrganizationSettings.addressKey) private var address = ""
    @AppStorage(OrganizationSettings.phoneKey) private var phone = ""
    @AppStorage(OrganizationSettings.emailKey) private var email = ""
    @AppStorage(OrganizationSettings.taxIDKey) private var taxID = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Coordonnées de la troupe", systemImage: "building.2").font(.headline)
            Text("Elles apparaissent en tête des devis, reçus et récapitulatifs.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            TextField("Adresse", text: $address)
            HStack(spacing: 10) {
                TextField("Téléphone", text: $phone)
                TextField("Adresse e-mail", text: $email)
            }
            TextField("Matricule fiscal (facultatif)", text: $taxID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }
}
