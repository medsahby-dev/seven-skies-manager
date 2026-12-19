import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct ArtistsView: View {
    let onChange: () -> Void
    @State private var rows: [Artist] = []
    @State private var showingAdd = false
    @State private var showingEnsembles = false
    @State private var editingArtist: Artist?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Membres de Seven Skies").font(.title2.bold())
                Spacer()
                Button { showingEnsembles = true } label: { Label("Formations", systemImage: "person.3.sequence") }
                    .help("Groupes d'artistes habituels, affectables en un clic")
                    .sheet(isPresented: $showingEnsembles) { EnsemblesView() }
                Button { showingAdd = true } label: { Label("Ajouter un artiste", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
            if rows.isEmpty {
                EmptyState(title: "Aucun artiste enregistré", subtitle: "Ajoutez les musiciens et chanteurs de la troupe.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { artist in
                            Button { editingArtist = artist } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(artist.name).font(.headline).foregroundColor(SSTheme.textPrimary)
                                        Text([artist.role, artist.phone].filter { !$0.isEmpty }.joined(separator: " • "))
                                            .font(.caption).foregroundColor(SSTheme.textSecondary)
                                    }
                                    Spacer()
                                    Text(String(format: "%.3f DT", artist.fee))
                                        .font(.callout.monospacedDigit()).foregroundColor(SSTheme.textPrimary)
                                    Image(systemName: "pencil")
                                        .font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
                                }
                                .contentShape(Rectangle())
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .ssCard(padding: 0, radius: 11)
                            }
                            .buttonStyle(.plain)
                            .help("Modifier la fiche de l'artiste")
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
            ArtistForm { name, role, phone, fee in
                do {
                    try Database.shared.addArtist(name: name, role: role, phone: phone, fee: fee)
                    reload()
                    onChange()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $editingArtist) { artist in
            ArtistForm(artist: artist) { name, role, phone, fee in
                do {
                    try Database.shared.updateArtist(id: artist.id, name: name, role: role, phone: phone, fee: fee)
                    reload()
                    onChange()
                } catch { errorMessage = error.localizedDescription }
            }
        }
    }

    private func reload() {
        do {
            rows = try Database.shared.artists()
            errorMessage = nil
        } catch {
            // Une erreur de lecture est affichée : une liste vide laisserait croire que les données ont disparu.
            errorMessage = "Lecture des artistes impossible : \(error.localizedDescription)"
        }
    }
}

struct ArtistForm: View {
    var artist: Artist? = nil
    let save: (String, String, String, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var role = ""
    @State private var phone = ""
    @State private var fee = ""
    @State private var didLoad = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(artist == nil ? "Nouvel artiste" : "Modifier l'artiste").font(.title2.bold())
            if artist != nil {
                Text("Les cachets déjà affectés aux prestations ne changent pas.")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
            TextField("Nom complet *", text: $name)
            TextField("Rôle / instrument", text: $role)
            TextField("Téléphone", text: $phone)
            TextField("Cachet habituel (DT)", text: $fee)
            if parsedAmount(fee) == nil {
                Text("Cachet invalide : saisissez un nombre positif, par exemple 300 ou 300,500.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let feeValue = parsedAmount(fee) else { return }
                    save(name.trimmingCharacters(in: .whitespacesAndNewlines), role, phone, feeValue)
                    presentationMode.wrappedValue.dismiss()
                }.buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedAmount(fee) == nil)
            }
        }
        .padding(24).frame(width: 420)
        .ssModalSurface()
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let artist = artist {
                name = artist.name
                role = artist.role
                phone = artist.phone
                fee = String(format: "%.3f", artist.fee)
            }
        }
    }
}
