import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct EventsView: View {
    @State private var rows: [MusicEvent] = []
    @State private var showingAdd = false
    @State private var selectedEvent: MusicEvent?
    @State private var eventForCharges: MusicEvent?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Prestations et réservations").font(.title2.bold())
                    Text("Mariages, soirées privées et concerts").foregroundColor(.secondary)
                }
                Spacer()
                Button { showingAdd = true } label: {
                    Label("Nouvelle prestation", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            if rows.isEmpty {
                EmptyState(title: "Aucune prestation enregistrée",
                           subtitle: "Créez votre première réservation pour un mariage ou une soirée.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { event in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(event.title).font(.headline).foregroundColor(SSTheme.textPrimary)
                                    Spacer()
                                    Text(event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 9).padding(.vertical, 4)
                                        .background(event.status == "confirmed" ? Color.green.opacity(0.15) : event.status == "cancelled" ? Color.red.opacity(0.12) : Color.orange.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                Text("\(event.eventDate) • \(event.startTime.isEmpty ? "Horaire non renseigné" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime)) • \(event.venue)")
                                    .font(.caption).foregroundColor(SSTheme.textSecondary)
                                HStack {
                                    Text(event.clientName.isEmpty ? "Client non précisé" : event.clientName)
                                        .foregroundColor(SSTheme.textPrimary)
                                    Spacer()
                                    Text(String(format: "Total %.3f DT  •  Acompte %.3f DT  •  Solde %.3f DT",
                                                event.totalAmount, event.deposit, event.balance))
                                        .font(.caption.monospacedDigit()).foregroundColor(SSTheme.textSecondary)
                                }
                                HStack {
                                    Spacer()
                                    Button("Détails") { selectedEvent = event }
                                        .buttonStyle(.bordered).controlSize(.small)
                                    Button("Gérer les charges") { eventForCharges = event }
                                        .buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .ssCard(padding: 0, radius: 10)
                        }
                    }
                    .padding(2)
                }
                .background(SSTheme.background)
            }
            if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.red) }
        }
        .onAppear(perform: reload)
        .sheet(isPresented: $showingAdd) {
            EventForm { title, date, venue, startTime, endTime, address, clientID, total, deposit, status in
                do {
                    try Database.shared.addEvent(title: title, eventDate: date, venue: venue,
                                                 startTime: startTime, endTime: endTime,
                                                 venueAddress: address, clientID: clientID,
                                                 totalAmount: total, deposit: deposit, status: status)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedEvent) { event in
            EventDetailView(event: event) { reload() }
        }
        .sheet(item: $eventForCharges) { event in
            EventChargesView(event: event).ssModalSurface()
        }
    }

    private func reload() {
        do {
            rows = try Database.shared.events()
            errorMessage = nil
        } catch {
            errorMessage = "Lecture des prestations impossible : \(error.localizedDescription)"
        }
    }
}

struct EventDetailView: View {
    @State var event: MusicEvent
    let onUpdated: () -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var showingEdit = false
    @State private var errorMessage: String?
    @State private var showingCancelConfirmation = false
    @State private var showingCharges = false
    @State private var showingSetlist = false
    @State private var showingPayments = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(event.title).font(.title2.bold())
                    Text("Fiche de prestation • #\(event.id)").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }
            Divider()
            Group {
                detailLine("Date", event.eventDate)
                detailLine("Horaires", event.startTime.isEmpty ? "Non renseignés" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime))
                detailLine("Client", event.clientName.isEmpty ? "Non renseigné" : event.clientName)
                detailLine("Salle / lieu", event.venue.isEmpty ? "Non renseigné" : event.venue)
                detailLine("Adresse", event.venueAddress.isEmpty ? "Non renseignée" : event.venueAddress)
                detailLine("Artistes affectés", event.artistNames.isEmpty ? "À définir" : event.artistNames.joined(separator: ", "))
                detailLine("Statut", event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente")
            }
            Divider()
            Text("SITUATION FINANCIÈRE").font(.caption.bold()).foregroundColor(.secondary)
            HStack(spacing: 10) {
                metric("Total", event.totalAmount)
                metric("Acompte", event.deposit)
                metric("Solde", event.balance)
            }
            if let errorMessage = errorMessage { Text(errorMessage).font(.caption).foregroundColor(.red) }
            Spacer(minLength: 4)
            HStack {
                Button("Exporter le contrat PDF") { exportContract() }
                Button("Gérer les charges") {
                    showingCharges = true
                }
                .buttonStyle(.bordered)
                Button("Programme musical") { showingSetlist = true }
                    .buttonStyle(.bordered)
                Button("Encaissements") { showingPayments = true }
                    .buttonStyle(.bordered)
                Spacer()
                if event.status != "cancelled" {
                    Button("Annuler la prestation") { showingCancelConfirmation = true }
                        .foregroundColor(.red)
                }
                Button("Modifier") { showingEdit = true }.buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(24)
        .frame(minWidth: 650, idealWidth: 720, minHeight: 520, idealHeight: 600)
        .ssModalSurface()
        .sheet(isPresented: $showingEdit) {
            EventEditForm(event: event) { title, date, venue, start, end, address, clientID, total, deposit, status in
                do {
                    try Database.shared.updateEvent(id: event.id, title: title, eventDate: date,
                                                    venue: venue, startTime: start, endTime: end,
                                                    venueAddress: address, clientID: clientID,
                                                    totalAmount: total, deposit: deposit, status: status)
                    if let refreshed = try Database.shared.events().first(where: { $0.id == event.id }) {
                        event = refreshed
                    }
                    onUpdated()
                    showingEdit = false
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingCharges) {
            EventChargesView(event: event).ssModalSurface()
        }
        .sheet(isPresented: $showingSetlist) {
            SetlistView(event: event)
        }
        .sheet(isPresented: $showingPayments, onDismiss: {
            // Les encaissements modifient l'acompte reçu : la fiche et la liste sont rafraîchies.
            if let refreshed = try? Database.shared.events().first(where: { $0.id == event.id }) { event = refreshed }
            onUpdated()
        }) {
            ClientPaymentsView(event: event)
        }
        .confirmationDialog("Annuler cette prestation ?", isPresented: $showingCancelConfirmation, titleVisibility: .visible) {
            Button("Confirmer l'annulation", role: .destructive) {
                do {
                    try Database.shared.updateEventStatus(id: event.id, status: "cancelled")
                    if let refreshed = try Database.shared.events().first(where: { $0.id == event.id }) { event = refreshed }
                    onUpdated()
                } catch { errorMessage = error.localizedDescription }
            }
            Button("Ne pas annuler", role: .cancel) {}
        } message: {
            Text("La prestation sera marquée comme annulée. Elle et ses données financières resteront dans l'historique.")
        }
    }

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).foregroundColor(.secondary).frame(width: 145, alignment: .leading)
            Text(value).frame(maxWidth: .infinity, alignment: .leading)
        }.font(.callout)
    }

    private func metric(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(String(format: "%.3f DT", value)).font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(11)
        .background(SSTheme.accentSoft).clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func exportContract() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "Contrat-SevenSkies-\(event.id).pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = ContractDocument.text(for: event,
                                         bandName: ContractSettings.bandName,
                                         terms: ContractSettings.terms)
        if !ContractDocument.writePDF(text: text, to: url) {
            errorMessage = "Export PDF impossible : le fichier n'a pas pu être créé."
        }
    }
}

struct EventEditForm: View {
    let event: MusicEvent
    let save: (String, String, String, String, String, String, Int?, Double, Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var title: String
    @State private var date: String
    @State private var venue: String
    @State private var start: String
    @State private var end: String
    @State private var address: String
    @State private var clientID: Int
    @State private var clientMode: String = "existing"
    @State private var newClientName = ""
    @State private var total: String
    @State private var deposit: String
    @State private var status: String
    @State private var clients: [(id: Int, name: String)] = []
    @State private var errorMessage: String?
    // Remboursements déjà enregistrés : le statut et l'acompte sont alors verrouillés (voir Database.updateEvent).
    @State private var hasRefunds = false
    // Encaissements ou échéances enregistrés : l'acompte se gère alors depuis « Encaissements ».
    @State private var hasSchedule = false

    init(event: MusicEvent, save: @escaping (String, String, String, String, String, String, Int?, Double, Double, String) -> Void) {
        self.event = event
        self.save = save
        _title = State(initialValue: event.title)
        _date = State(initialValue: event.eventDate)
        _venue = State(initialValue: event.venue)
        _start = State(initialValue: event.startTime)
        _end = State(initialValue: event.endTime)
        _address = State(initialValue: event.venueAddress)
        _clientID = State(initialValue: event.clientID ?? -1)
        _total = State(initialValue: String(format: "%.3f", event.totalAmount))
        _deposit = State(initialValue: String(format: "%.3f", event.deposit))
        _status = State(initialValue: event.status)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Modifier la prestation").ssModalTitle()

            GroupBox("Informations générales") {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Type de prestation", text: $title)
                    TextField("Date (AAAA-MM-JJ)", text: $date)
                    HStack(spacing: 14) {
                        ClockTimeField(title: "Début", value: $start)
                        ClockTimeField(title: "Fin", value: $end)
                    }
                    TextField("Salle / lieu", text: $venue)
                    TextField("Adresse complète", text: $address)
                }
            }

            GroupBox("Client") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Mode client", selection: $clientMode) {
                        Text("Client existant").tag("existing")
                        Text("Nouveau client").tag("new")
                    }
                    if clientMode == "existing" {
                        Picker("Client", selection: $clientID) {
                            Text("Non renseigné").tag(-1)
                            ForEach(clients, id: \.id) { client in
                                Text(client.name).tag(client.id)
                            }
                        }
                    } else {
                        TextField("Nom du nouveau client *", text: $newClientName)
                        Text("Le nouveau client sera ajouté au carnet et trié alphabétiquement.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }

            GroupBox("Statut et règlement") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Statut", selection: $status) {
                        Text("En attente").tag("pending")
                        Text("Confirmée").tag("confirmed")
                        Text("Annulée").tag("cancelled")
                    }
                    .disabled(hasRefunds)
                    TextField("Montant total (DT)", text: $total)
                    TextField("Acompte reçu (DT)", text: $deposit)
                        .disabled(hasRefunds || hasSchedule)
                    if hasSchedule && !hasRefunds {
                        Label("L'acompte est géré par l'échéancier : utilisez « Encaissements » depuis la fiche de la prestation.",
                              systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundColor(SSTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if hasRefunds {
                        Label("Un remboursement a été enregistré : la prestation reste annulée et l'acompte ne se modifie plus ici.",
                              systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundColor(SSTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(.red)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    // Mêmes contrôles qu'à la création : date réelle, horaires lisibles, montants valides.
                    // Acompte verrouillé (échéancier ou remboursement) : il n'est pas comparé au total, il peut
                    // légitimement le dépasser (trop-perçu confirmé dans Encaissements).
                    let depositLocked = hasSchedule || hasRefunds
                    if let problem = eventInputError(date: date, start: start, end: end,
                                                     total: total, deposit: depositLocked ? "0" : deposit) {
                        errorMessage = problem
                        return
                    }
                    guard let normalizedStart = normalizedClockTime(start),
                          let normalizedEnd = normalizedClockTime(end),
                          let totalValue = parsedAmount(total),
                          let depositValue = depositLocked ? Optional(event.deposit) : parsedAmount(deposit) else {
                        errorMessage = "Vérifiez les horaires et les montants saisis."
                        return
                    }
                    do {
                        let selectedClientID: Int?
                        if clientMode == "new" {
                            selectedClientID = try Database.shared.addOrFindClient(name: newClientName)
                        } else {
                            selectedClientID = clientID >= 0 ? clientID : nil
                        }
                        save(title.trimmingCharacters(in: .whitespacesAndNewlines),
                             date.trimmingCharacters(in: .whitespacesAndNewlines),
                             venue, normalizedStart, normalizedEnd, address,
                             selectedClientID,
                             totalValue, depositValue, status)
                        presentationMode.wrappedValue.dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date.isEmpty ||
                          (clientMode == "new" && newClientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(24).frame(width: 600)
        .ssModalSurface()
        .onAppear {
            clients = (try? Database.shared.clientChoices()) ?? []
            if event.clientID == nil { clientMode = "existing" }
            hasRefunds = ((try? Database.shared.eventRefundTotal(eventID: event.id)) ?? 0) > 0.0001
            hasSchedule = (try? Database.shared.hasClientSchedule(eventID: event.id)) ?? false
        }
    }

}

struct EventForm: View {
    let save: (String, String, String, String, String, String, Int?, Double, Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var title = "Mariage"
    @State private var date: String
    @State private var venue = ""
    @State private var startTime = "20:00"
    @State private var endTime = "01:00"
    @State private var venueAddress = ""
    @State private var clientMode = "existing"
    @State private var clientID = -1
    @State private var newClientName = ""
    @State private var total = ""
    @State private var deposit = ""
    @State private var status = "pending"
    @State private var clients: [(id: Int, name: String)] = []
    @State private var errorMessage: String?

    init(initialDate: String = ISO8601DateFormatter().string(from: Date()).components(separatedBy: "T").first ?? "",
         save: @escaping (String, String, String, String, String, String, Int?, Double, Double, String) -> Void) {
        self.save = save
        _date = State(initialValue: initialDate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nouvelle prestation").ssModalTitle()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Group {
                        Text("INFORMATIONS GÉNÉRALES")
                            .ssModalSection()
                        TextField("Type de prestation (mariage, soirée…)", text: $title)
                        TextField("Date (AAAA-MM-JJ)", text: $date)
                    }

                    Divider()

                    Group {
                        Text("HORAIRES ET LIEU")
                            .ssModalSection()
                        HStack(spacing: 14) {
                            ClockTimeField(title: "Début", value: $startTime)
                            ClockTimeField(title: "Fin", value: $endTime)
                        }
                        TextField("Salle / lieu", text: $venue)
                        TextField("Adresse complète", text: $venueAddress)
                    }

                    Divider()

                    Group {
                        Text("CLIENT ET FINANCES")
                            .ssModalSection()
                        SSDropdown(
                            title: "Mode client",
                            selection: $clientMode,
                            options: [
                                SSDropdownOption(title: "Client existant", value: "existing"),
                                SSDropdownOption(title: "Nouveau client", value: "new")
                            ]
                        )
                        if clientMode == "existing" {
                            SSDropdown(
                                title: "Client",
                                selection: $clientID,
                                options: [SSDropdownOption(title: "Non renseigné", value: -1)] + clients.map {
                                    SSDropdownOption(title: $0.name, value: $0.id)
                                }
                            )
                        } else {
                            TextField("Nom / raison sociale du nouveau client *", text: $newClientName)
                        }
                        Text("Les nouveaux clients seront ajoutés automatiquement au carnet des clients.")
                            .font(.caption).foregroundColor(.secondary)
                        TextField("Montant total (DT)", text: $total)
                        TextField("Acompte reçu (DT)", text: $deposit)
                        SSDropdown(
                            title: "Statut",
                            selection: $status,
                            options: [
                                SSDropdownOption(title: "En attente", value: "pending"),
                                SSDropdownOption(title: "Confirmée", value: "confirmed"),
                                SSDropdownOption(title: "Annulée", value: "cancelled")
                            ]
                        )
                    }
                    if let errorMessage = errorMessage {
                        Text(errorMessage).font(.caption).foregroundColor(.red)
                    }
                }
                .padding(.vertical, 8)
            }

            Divider()
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") { saveEvent() }
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date.isEmpty ||
                              (clientMode == "new" && newClientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(24)
        .frame(minWidth: 560, idealWidth: 600, minHeight: 620, idealHeight: 680)
        .ssModalSurface()
        .onAppear { reloadClients() }
    }

    private func reloadClients() {
        clients = ((try? Database.shared.clientChoices()) ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private func saveEvent() {
        if let problem = eventInputError(date: date, start: startTime, end: endTime,
                                         total: total, deposit: deposit) {
            errorMessage = problem
            return
        }
        guard let normalizedStart = normalizedClockTime(startTime),
              let normalizedEnd = normalizedClockTime(endTime),
              let totalValue = parsedAmount(total),
              let depositValue = parsedAmount(deposit) else {
            errorMessage = "Vérifiez les horaires et les montants saisis."
            return
        }
        do {
            let resolvedClientID: Int?
            if clientMode == "new" {
                resolvedClientID = try Database.shared.addOrFindClient(name: newClientName)
                reloadClients()
            } else {
                resolvedClientID = clientID >= 0 ? clientID : nil
            }
            save(title.trimmingCharacters(in: .whitespacesAndNewlines),
                 date.trimmingCharacters(in: .whitespacesAndNewlines),
                 venue, normalizedStart, normalizedEnd, venueAddress,
                 resolvedClientID,
                 totalValue,
                 depositValue,
                 status)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
