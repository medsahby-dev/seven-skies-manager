import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Programme musical d'une prestation

/// Durée prévue d'une prestation en secondes, d'après ses horaires (une fin avant le début = après minuit).
func plannedEventSeconds(start: String, end: String) -> Int? {
    guard let s = normalizedClockTime(start), let e = normalizedClockTime(end), !s.isEmpty, !e.isEmpty else { return nil }
    func minutes(_ value: String) -> Int {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }
    var delta = minutes(e) - minutes(s)
    if delta <= 0 { delta += 24 * 60 }
    return delta * 60
}

/// Texte du programme, utilisé pour l'export PDF.
func setlistDocumentText(event: MusicEvent, items: [SetlistItem]) -> String {
    let total = items.reduce(0) { $0 + $1.durationSeconds }
    var lines: [String] = []
    lines.append("PROGRAMME MUSICAL")
    lines.append(event.title)
    lines.append("\(event.eventDate) • \(event.startTime.isEmpty ? "Horaire non renseigné" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime))")
    if !event.venue.isEmpty { lines.append(event.venue) }
    if !event.clientName.isEmpty { lines.append("Client : \(event.clientName)") }
    lines.append("")
    for (index, item) in items.enumerated() {
        var line = "\(index + 1). \(item.title)"
        if !item.performer.isEmpty { line += " — \(item.performer)" }
        if !item.musicalKey.isEmpty { line += " [\(item.musicalKey)]" }
        line += "   \(formattedSongDuration(item.durationSeconds))"
        lines.append(line)
        if !item.note.isEmpty { lines.append("     \(item.note)") }
    }
    lines.append("")
    lines.append("\(items.count) morceau(x) • durée totale \(formattedSongDuration(total))")
    return lines.joined(separator: "\n")
}

struct SetlistView: View {
    let event: MusicEvent
    @Environment(\.presentationMode) private var presentationMode
    @State private var items: [SetlistItem] = []
    @State private var showingPicker = false
    @State private var editingNote: SetlistItem?
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    private var totalSeconds: Int { items.reduce(0) { $0 + $1.durationSeconds } }
    private var plannedSeconds: Int? { plannedEventSeconds(start: event.startTime, end: event.endTime) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Programme musical — \(event.title)").ssModalTitle()
            Text("\(event.eventDate) • \(event.startTime.isEmpty ? "Horaire non renseigné" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime))")
                .font(.caption).foregroundColor(SSTheme.textSecondary)

            HStack(spacing: 10) {
                durationBadge(title: "Programme", seconds: totalSeconds, tint: SSTheme.accent)
                if let planned = plannedSeconds {
                    durationBadge(title: "Prestation prévue", seconds: planned, tint: SSTheme.textPrimary)
                }
                Spacer()
                Button { showingPicker = true } label: { Label("Ajouter des morceaux", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            if let planned = plannedSeconds, totalSeconds > planned {
                Label("Le programme (\(formattedSongDuration(totalSeconds))) dépasse la durée prévue de la prestation (\(formattedSongDuration(planned))).",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else if plannedSeconds == nil {
                Text("Renseignez les horaires de la prestation pour comparer la durée du programme.")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }

            if items.isEmpty {
                EmptyState(title: "Programme vide",
                           subtitle: "Ajoutez des morceaux du répertoire, puis ordonnez-les pour la soirée.")
                    .frame(minHeight: 180)
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            row(item, index: index)
                        }
                    }
                    .padding(2)
                }
            }

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            if let infoMessage = infoMessage {
                Text(infoMessage).font(.caption).foregroundColor(SSTheme.success)
            }
            HStack {
                Button("Exporter le programme (PDF)") { exportPDF() }
                    .disabled(items.isEmpty)
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(24)
        .frame(minWidth: 680, idealWidth: 720, minHeight: 540, idealHeight: 620)
        .ssModalSurface()
        .onAppear(perform: reload)
        .sheet(isPresented: $showingPicker, onDismiss: reload) {
            SetlistSongPicker(eventID: event.id)
        }
        .sheet(item: $editingNote, onDismiss: reload) { item in
            SetlistNoteForm(item: item)
        }
    }

    private func durationBadge(title: String, seconds: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundColor(SSTheme.textSecondary)
            Text(formattedSongDuration(seconds))
                .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundColor(tint)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(SSTheme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func row(_ item: SetlistItem, index: Int) -> some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundColor(SSTheme.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(.headline)
                let details = [item.performer, item.musicalKey].filter { !$0.isEmpty }.joined(separator: " • ")
                if !details.isEmpty {
                    Text(details).font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                if !item.note.isEmpty {
                    Label(item.note, systemImage: "text.bubble")
                        .font(.caption).foregroundColor(SSTheme.textPrimary)
                }
            }
            Spacer()
            Text(formattedSongDuration(item.durationSeconds))
                .font(.callout.monospacedDigit())
            Button { editingNote = item } label: { Image(systemName: "square.and.pencil") }
                .buttonStyle(.borderless).help("Note (ex. Entrée des mariés)")
            Button { move(item, by: -1) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless).disabled(index == 0).help("Monter")
            Button { move(item, by: 1) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless).disabled(index == items.count - 1).help("Descendre")
            Button { remove(item) } label: { Image(systemName: "minus.circle").foregroundColor(SSTheme.danger) }
                .buttonStyle(.borderless).help("Retirer du programme")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 9)
    }

    private func move(_ item: SetlistItem, by offset: Int) {
        do { try Database.shared.moveSetlistItem(itemID: item.id, eventID: event.id, offset: offset); reload() }
        catch { errorMessage = error.localizedDescription }
    }

    private func remove(_ item: SetlistItem) {
        do { try Database.shared.removeFromSetlist(itemID: item.id, eventID: event.id); reload() }
        catch { errorMessage = error.localizedDescription }
    }

    private func reload() {
        do {
            items = try Database.shared.setlist(eventID: event.id)
            errorMessage = nil
        } catch {
            errorMessage = "Lecture du programme impossible : \(error.localizedDescription)"
        }
    }

    private func exportPDF() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "Programme-SevenSkies-\(event.id).pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if ContractDocument.writePDF(text: setlistDocumentText(event: event, items: items), to: url) {
            infoMessage = "Programme exporté : \(url.lastPathComponent)"
            errorMessage = nil
        } else {
            errorMessage = "Export PDF du programme impossible."
        }
    }
}

// MARK: - Choix des morceaux à ajouter

struct SetlistSongPicker: View {
    let eventID: Int
    @Environment(\.presentationMode) private var presentationMode
    @State private var songs: [Song] = []
    @State private var searchText = ""
    @State private var added: [Int: Int] = [:]
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ajouter au programme").ssModalTitle()
            TextField("Rechercher un morceau…", text: $searchText)
            if songs.isEmpty {
                EmptyState(title: "Aucun morceau disponible",
                           subtitle: "Ajoutez des morceaux dans le menu Répertoire musical (les morceaux archivés ne sont pas proposés).")
                    .frame(minHeight: 160)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(songs) { song in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.subheadline.weight(.semibold))
                                    Text([song.performer, song.style, song.musicalKey].filter { !$0.isEmpty }.joined(separator: " • "))
                                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                                }
                                Spacer()
                                Text(formattedSongDuration(song.durationSeconds)).font(.caption.monospacedDigit())
                                if let count = added[song.id] {
                                    Text("Ajouté ×\(count)").font(.caption).foregroundColor(SSTheme.success)
                                }
                                Button("Ajouter") { add(song) }
                                    .buttonStyle(.bordered).controlSize(.small)
                            }
                            .padding(9)
                            .ssCard(padding: 0, radius: 8)
                        }
                    }
                    .padding(2)
                }
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Terminé") { presentationMode.wrappedValue.dismiss() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(22).frame(width: 560, height: 520)
        .ssModalSurface()
        .onAppear(perform: reload)
        .onChange(of: searchText) { _ in reload() }
    }

    private func add(_ song: Song) {
        do {
            try Database.shared.addToSetlist(eventID: eventID, songID: song.id)
            added[song.id, default: 0] += 1
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    private func reload() {
        do { songs = try Database.shared.songs(search: searchText, includeArchived: false) }
        catch { errorMessage = error.localizedDescription }
    }
}

// MARK: - Note d'un élément du programme

struct SetlistNoteForm: View {
    let item: SetlistItem
    @Environment(\.presentationMode) private var presentationMode
    @State private var note = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Note — \(item.title)").ssModalTitle()
            TextField("Ex. Entrée des mariés, première danse, ouverture…", text: $note)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    do {
                        try Database.shared.updateSetlistNote(itemID: item.id, note: note)
                        presentationMode.wrappedValue.dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(24).frame(width: 440)
        .ssModalSurface()
        .onAppear { note = item.note }
    }
}
