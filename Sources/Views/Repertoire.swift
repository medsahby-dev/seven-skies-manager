import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Écran Répertoire musical

let songStyleSuggestions = ["Tarab", "Mezoued", "Malouf", "Chaâbi", "Oriental", "Variété orientale",
                            "Variété internationale", "Andalou", "Autre"]
let songKeySuggestions = ["Rast", "Bayati", "Hijaz", "Saba", "Nahawand", "Kurd", "Sikah", "Ajam", "Majeur", "Mineur"]

struct RepertoireView: View {
    @State private var rows: [Song] = []
    @State private var styles: [String] = []
    @State private var searchText = ""
    @State private var styleFilter = ""
    @State private var showArchived = false
    @State private var showingAdd = false
    @State private var editingSong: Song?
    @State private var pendingAction: SongAction?
    @State private var errorMessage: String?

    private enum SongAction: Identifiable {
        case archive(Song)
        case delete(Song)
        var id: String {
            switch self {
            case .archive(let song): return "archive-\(song.id)"
            case .delete(let song): return "delete-\(song.id)"
            }
        }
    }

    private var totalDuration: Int { rows.filter { !$0.archived }.reduce(0) { $0 + $1.durationSeconds } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Répertoire musical").font(.title2.bold())
                    Text("Morceaux de la troupe, styles et maqams, programmes des prestations")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Button { showingAdd = true } label: { Label("Ajouter un morceau", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("Rechercher (titre, interprète, maqam, notes)…", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(9)
                .background(SSTheme.input)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(SSTheme.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))

                SSDropdown(title: "Tous les styles", selection: $styleFilter,
                           options: [SSDropdownOption(title: "Tous les styles", value: "")] +
                                    styles.map { SSDropdownOption(title: $0, value: $0) })
                    .frame(width: 210)

                Toggle("Afficher les archivés", isOn: $showArchived)
                    .toggleStyle(.checkbox)
                    .fixedSize()
            }

            HStack {
                Text("\(rows.count) morceau(x)").font(.caption).foregroundColor(SSTheme.textSecondary)
                Spacer()
                Text("Durée totale (hors archivés) : \(formattedSongDuration(totalDuration))")
                    .font(.caption.monospacedDigit()).foregroundColor(SSTheme.textSecondary)
            }

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.callout).foregroundColor(SSTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if rows.isEmpty {
                EmptyState(title: searchText.isEmpty && styleFilter.isEmpty ? "Aucun morceau enregistré" : "Aucun résultat",
                           subtitle: searchText.isEmpty && styleFilter.isEmpty
                            ? "Ajoutez les morceaux que joue la troupe pour composer les programmes des prestations."
                            : "Essayez un autre mot ou un autre style.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { song in songCard(song) }
                    }
                    .padding(2)
                }
                .background(SSTheme.background)
            }
        }
        .onAppear(perform: reload)
        .onChange(of: searchText) { _ in reload() }
        .onChange(of: styleFilter) { _ in reload() }
        .onChange(of: showArchived) { _ in reload() }
        .sheet(isPresented: $showingAdd) {
            SongForm(song: nil) { values in
                try Database.shared.addSong(title: values.title, performer: values.performer, style: values.style,
                                            musicalKey: values.musicalKey, tempoBPM: values.tempoBPM,
                                            durationSeconds: values.durationSeconds, notes: values.notes)
                reload()
            }
        }
        .sheet(item: $editingSong) { song in
            SongForm(song: song) { values in
                try Database.shared.updateSong(id: song.id, title: values.title, performer: values.performer,
                                               style: values.style, musicalKey: values.musicalKey,
                                               tempoBPM: values.tempoBPM, durationSeconds: values.durationSeconds,
                                               notes: values.notes)
                reload()
            }
        }
        .alert(item: $pendingAction) { action in
            switch action {
            case .archive(let song):
                return Alert(title: Text(song.archived ? "Désarchiver ce morceau ?" : "Archiver ce morceau ?"),
                             message: Text(song.archived
                                ? "« \(song.title) » réapparaîtra dans le répertoire et pourra être ajouté aux programmes."
                                : "« \(song.title) » sera masqué du répertoire. Les programmes où il figure restent intacts."),
                             primaryButton: .default(Text(song.archived ? "Désarchiver" : "Archiver")) { toggleArchive(song) },
                             secondaryButton: .cancel(Text("Annuler")))
            case .delete(let song):
                return Alert(title: Text("Supprimer ce morceau ?"),
                             message: Text("« \(song.title) » sera supprimé définitivement. Un morceau présent dans un programme ne peut pas être supprimé : archivez-le."),
                             primaryButton: .destructive(Text("Supprimer")) { delete(song) },
                             secondaryButton: .cancel(Text("Annuler")))
            }
        }
    }

    private func songCard(_ song: Song) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button { editingSong = song } label: {
                HStack(spacing: 12) {
                    Image(systemName: "music.note")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(song.archived ? SSTheme.textSecondary : SSTheme.accent)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(song.title).font(.headline)
                                .foregroundColor(song.archived ? SSTheme.textSecondary : SSTheme.textPrimary)
                            if song.archived {
                                Text("ARCHIVÉ").font(.system(size: 9, weight: .bold)).foregroundColor(SSTheme.warning)
                            }
                        }
                        Text(songDetails(song)).font(.caption).foregroundColor(SSTheme.textSecondary).lineLimit(1)
                    }
                    Spacer()
                    Text(formattedSongDuration(song.durationSeconds))
                        .font(.callout.monospacedDigit()).foregroundColor(SSTheme.textPrimary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Modifier le morceau")

            Button { pendingAction = .archive(song) } label: {
                Image(systemName: song.archived ? "tray.and.arrow.up" : "archivebox")
                    .foregroundColor(SSTheme.textSecondary)
            }
            .buttonStyle(.borderless)
            .help(song.archived ? "Désarchiver" : "Archiver")

            Button { pendingAction = .delete(song) } label: {
                Image(systemName: "trash").foregroundColor(SSTheme.danger)
            }
            .buttonStyle(.borderless)
            .help("Supprimer")
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private func songDetails(_ song: Song) -> String {
        var parts: [String] = []
        if !song.performer.isEmpty { parts.append(song.performer) }
        if !song.style.isEmpty { parts.append(song.style) }
        if !song.musicalKey.isEmpty { parts.append(song.musicalKey) }
        if let tempo = song.tempoBPM { parts.append("\(tempo) BPM") }
        return parts.isEmpty ? "Aucun détail renseigné" : parts.joined(separator: " • ")
    }

    private func toggleArchive(_ song: Song) {
        do {
            try Database.shared.setSongArchived(id: song.id, archived: !song.archived)
            reload()
        } catch { errorMessage = error.localizedDescription }
    }

    private func delete(_ song: Song) {
        do {
            try Database.shared.deleteSong(id: song.id)
            reload()
        } catch { errorMessage = error.localizedDescription }
    }

    private func reload() {
        do {
            rows = try Database.shared.songs(search: searchText, style: styleFilter, includeArchived: showArchived)
            styles = Array(Set(try Database.shared.songStyles())).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            if !styleFilter.isEmpty && !styles.contains(styleFilter) { styles.append(styleFilter) }
            errorMessage = nil
        } catch {
            errorMessage = "Lecture du répertoire impossible : \(error.localizedDescription)"
        }
    }
}

// MARK: - Formulaire d'un morceau

struct SongFormValues {
    let title: String
    let performer: String
    let style: String
    let musicalKey: String
    let tempoBPM: Int?
    let durationSeconds: Int
    let notes: String
}

struct SongForm: View {
    let song: Song?
    let save: (SongFormValues) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var title = ""
    @State private var performer = ""
    @State private var style = ""
    @State private var musicalKey = ""
    @State private var tempo = ""
    @State private var duration = ""
    @State private var notes = ""
    @State private var didLoad = false
    @State private var errorMessage: String?

    private var parsedTempo: Int?? {
        let value = tempo.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return .some(nil) }
        guard let number = Int(value), (20...300).contains(number) else { return nil }
        return .some(number)
    }
    private var parsedDuration: Int? { parsedSongDuration(duration) }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && parsedTempo != nil && parsedDuration != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(song == nil ? "Nouveau morceau" : "Modifier le morceau").ssModalTitle()
            TextField("Titre *", text: $title)
            TextField("Interprète / auteur", text: $performer)
            HStack(spacing: 8) {
                TextField("Style", text: $style)
                suggestionMenu(songStyleSuggestions) { style = $0 }
            }
            HStack(spacing: 8) {
                TextField("Tonalité ou maqam", text: $musicalKey)
                suggestionMenu(songKeySuggestions) { musicalKey = $0 }
            }
            HStack(spacing: 10) {
                TextField("Tempo (BPM, facultatif)", text: $tempo)
                TextField("Durée (ex. 4:30)", text: $duration)
            }
            if parsedTempo == nil {
                Text("Tempo invalide : nombre entier entre 20 et 300, ou laissez vide.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            if parsedDuration == nil {
                Text("Durée invalide : utilisez minutes:secondes, par exemple 4:30.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            } else if let seconds = parsedDuration, seconds > 0 {
                Text("Durée retenue : \(formattedSongDuration(seconds))")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
            TextField("Notes (arrangement, chanteur, moment de la soirée…)", text: $notes)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") { commit() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!canSave)
            }
        }
        .padding(24).frame(width: 480)
        .ssModalSurface()
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let song = song {
                title = song.title
                performer = song.performer
                style = song.style
                musicalKey = song.musicalKey
                tempo = song.tempoBPM.map { String($0) } ?? ""
                duration = song.durationSeconds > 0 ? formattedSongDuration(song.durationSeconds) : ""
                notes = song.notes
            }
        }
    }

    private func suggestionMenu(_ items: [String], pick: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(items, id: \.self) { item in
                Button(item) { pick(item) }
            }
        } label: {
            Image(systemName: "list.bullet")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Choisir une suggestion")
    }

    private func commit() {
        guard let durationValue = parsedDuration, let tempoValue = parsedTempo else { return }
        do {
            try save(SongFormValues(title: title, performer: performer, style: style, musicalKey: musicalKey,
                                    tempoBPM: tempoValue, durationSeconds: durationValue, notes: notes))
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
