import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct ClientsView: View {
    let onChange: () -> Void
    @State private var rows: [Client] = []
    @State private var showingAdd = false
    @State private var selectedClient: Client?
    @State private var searchText = ""
    @State private var errorMessage: String?

    private var filteredRows: [Client] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return rows }
        return rows.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.phone.localizedCaseInsensitiveContains(query) ||
            $0.email.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Carnet des clients").font(.title2.bold())
                Spacer()
                Button { showingAdd = true } label: { Label("Ajouter un client", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Rechercher un client (nom, téléphone, e-mail)…", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(SSTheme.input)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(SSTheme.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))

            if filteredRows.isEmpty {
                EmptyState(title: rows.isEmpty ? "Aucun client enregistré" : "Aucun résultat",
                           subtitle: rows.isEmpty ? "Constituez votre carnet de contacts et retrouvez l'historique des demandes." : "Essayez un autre nom ou numéro de téléphone.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredRows) { client in
                            Button { selectedClient = client } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "person.crop.circle.fill")
                                        .font(.system(size: 28)).foregroundColor(SSTheme.accent)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(client.name).font(.headline).foregroundColor(SSTheme.textPrimary)
                                        let contact = [client.phone, client.email].filter { !$0.isEmpty }.joined(separator: " • ")
                                        Text(contact.isEmpty ? "Aucune coordonnée renseignée" : contact)
                                            .font(.caption).foregroundColor(SSTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
                                }
                                .contentShape(Rectangle())
                                .padding(13)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .ssCard(padding: 0, radius: 10)
                            }
                            .buttonStyle(.plain)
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
            ClientForm { name, phone, email, notes in
                do {
                    try Database.shared.addClient(name: name, phone: phone, email: email, notes: notes)
                    reload()
                    onChange()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedClient, onDismiss: reload) { client in
            ClientDetailView(client: client).ssCompactModalSurface()
        }
    }

    private func reload() {
        rows = ((try? Database.shared.clients()) ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

struct ClientDetailView: View {
    @State var client: Client
    @Environment(\.presentationMode) private var presentationMode
    @State private var events: [MusicEvent] = []
    @State private var errorMessage: String?
    @State private var showingEdit = false

    private var activeEvents: [MusicEvent] { events.filter { $0.status != "cancelled" } }
    // Les acomptes restent comptabilisés comme sommes reçues, même si la prestation est annulée.
    // Le suivi des remboursements n'existe pas encore dans le modèle de données.
    private var totalAmount: Double { activeEvents.reduce(0) { $0 + $1.totalAmount } }
    private var totalDeposits: Double { events.reduce(0) { $0 + $1.deposit } }
    private var totalBalance: Double { activeEvents.reduce(0) { $0 + $1.balance } }

    // Une fiche courte reste compacte ; l'historique défile au-delà de 3 à 4 cartes.
    private var historyViewportHeight: CGFloat {
        guard !events.isEmpty else { return 92 }
        return min(CGFloat(events.count) * 104, 360)
    }

    private var detailWindowHeight: CGFloat {
        min(390 + historyViewportHeight, 760)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(client.name).font(.title2.bold())
                    Text("Fiche client").font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
                Button("Modifier") { showingEdit = true }
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }

            VStack(alignment: .leading, spacing: 7) {
                if !client.phone.isEmpty { Label(client.phone, systemImage: "phone") }
                if !client.email.isEmpty { Label(client.email, systemImage: "envelope") }
                if !client.notes.isEmpty { Label(client.notes, systemImage: "note.text") }
                if client.phone.isEmpty && client.email.isEmpty && client.notes.isEmpty {
                    Text("Aucune coordonnée ou note renseignée.").foregroundColor(.secondary)
                }
            }
            .font(.callout)

            Divider()
            Text("SITUATION FINANCIÈRE").font(.caption.bold()).foregroundColor(.secondary)
            HStack(spacing: 10) {
                clientMetric("Prestations non annulées", value: totalAmount)
                clientMetric("Acomptes enregistrés", value: totalDeposits)
                clientMetric("Solde à encaisser", value: totalBalance)
            }
            Text("Les prestations annulées sont exclues du total et du solde. Les acomptes enregistrés restent comptabilisés tant qu'aucun remboursement n'est saisi.")
                .font(.caption)
                .foregroundColor(SSTheme.textSecondary)

            Divider()
            HStack {
                Text("Historique des prestations").font(.headline)
                Spacer()
                Text("\(events.count) prestation(s)").font(.caption).foregroundColor(.secondary)
            }
            if events.isEmpty {
                EmptyState(title: "Aucune prestation", subtitle: "Les prestations associées à ce client apparaîtront ici.")
                    .frame(height: historyViewportHeight)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(events) { event in
                            VStack(alignment: .leading, spacing: 9) {
                                HStack {
                                    Text(event.title).font(.headline)
                                        .foregroundColor(SSTheme.textPrimary)
                                    Spacer()
                                    Text(event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(event.status == "confirmed" ? SSTheme.success : event.status == "cancelled" ? SSTheme.danger : SSTheme.warning)
                                }
                                Text("\(event.eventDate) • \(event.venue.isEmpty ? "Lieu non renseigné" : event.venue)")
                                    .font(.caption)
                                    .foregroundColor(SSTheme.textSecondary)
                                HStack {
                                    Text(String(format: "Total %.2f DT", event.totalAmount))
                                    Spacer()
                                    Text(String(format: "Acompte %.2f DT", event.deposit))
                                    Spacer()
                                    Text(String(format: "Solde %.2f DT", event.balance))
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundColor(SSTheme.textPrimary)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SSTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(SSTheme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: historyViewportHeight)
                .background(SSTheme.background)
            }
            if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.red) }
        }
        .padding(22)
        .frame(minWidth: 680, idealWidth: 760, minHeight: 430,
               idealHeight: detailWindowHeight, maxHeight: 780)
        .onAppear { reload() }
        .sheet(isPresented: $showingEdit) {
            ClientForm(client: client) { name, phone, email, notes in
                do {
                    try Database.shared.updateClient(id: client.id, name: name, phone: phone, email: email, notes: notes)
                    if let refreshed = try Database.shared.clients().first(where: { $0.id == client.id }) {
                        client = refreshed
                    }
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
    }

    private func clientMetric(_ title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(String(format: "%.2f DT", value)).font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(SSTheme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func reload() {
        do { events = try Database.shared.clientEvents(clientID: client.id) }
        catch { errorMessage = error.localizedDescription }
    }
}

struct ClientForm: View {
    var client: Client? = nil
    let save: (String, String, String, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var notes = ""
    @State private var didLoad = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(client == nil ? "Nouveau client" : "Modifier le client").font(.title2.bold())
            TextField("Nom / raison sociale *", text: $name)
            TextField("Téléphone", text: $phone)
            TextField("Adresse e-mail", text: $email)
            TextField("Notes", text: $notes)
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    save(name.trimmingCharacters(in: .whitespacesAndNewlines), phone, email, notes)
                    presentationMode.wrappedValue.dismiss()
                }.buttonStyle(.borderedProminent).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).frame(width: 420)
        .ssModalSurface()
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let client = client {
                name = client.name
                phone = client.phone
                email = client.email
                notes = client.notes
            }
        }
    }
}
