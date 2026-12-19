import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Gestion des formations types

private struct EnsembleEditTarget: Identifiable {
    let id = UUID()
    let ensembleID: Int?
}

struct EnsemblesView: View {
    @Environment(\.presentationMode) private var presentationMode
    @State private var rows: [Ensemble] = []
    @State private var showArchived = false
    @State private var editing: EnsembleEditTarget?
    @State private var pendingDeletion: Ensemble?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Formations").ssModalTitle()
                    Text("Groupes d'artistes habituels, à affecter à une prestation en un clic depuis l'écran Charges.")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Button { editing = EnsembleEditTarget(ensembleID: nil) } label: {
                    Label("Nouvelle formation", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
            Toggle("Afficher les formations archivées", isOn: $showArchived)
                .toggleStyle(.checkbox)
                .onChange(of: showArchived) { _ in reload() }
            if rows.isEmpty {
                EmptyState(title: "Aucune formation", subtitle: "Créez une formation, par exemple « Formation mariage complète », puis ajoutez-y vos musiciens.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { ensemble in row(ensemble) }
                    }
                    .padding(2)
                }
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }
        }
        .padding(24)
        .frame(minWidth: 640, idealWidth: 700, minHeight: 480, idealHeight: 560)
        .ssModalSurface()
        .onAppear(perform: reload)
        .sheet(item: $editing, onDismiss: reload) { target in
            EnsembleEditView(ensembleID: target.ensembleID)
        }
        .alert(item: $pendingDeletion) { ensemble in
            Alert(title: Text("Supprimer « \(ensemble.name) » ?"),
                  message: Text("La formation et sa composition seront supprimées. Les cachets déjà affectés aux prestations ne changent pas."),
                  primaryButton: .destructive(Text("Supprimer")) { delete(ensemble) },
                  secondaryButton: .cancel(Text("Annuler")))
        }
    }

    private func row(_ ensemble: Ensemble) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "person.3.sequence")
                .font(.system(size: 20)).foregroundColor(SSTheme.accent)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(ensemble.name).font(.headline).foregroundColor(SSTheme.textPrimary)
                    if ensemble.archived {
                        Text("ARCHIVÉE").font(.system(size: 9, weight: .bold)).foregroundColor(SSTheme.textSecondary)
                    }
                }
                Text(String(format: "%ld musicien(s) • total des cachets %.3f DT", ensemble.memberCount, ensemble.totalFee))
                    .font(.caption.monospacedDigit()).foregroundColor(SSTheme.textSecondary)
                if !ensemble.notes.isEmpty {
                    Text(ensemble.notes).font(.caption).foregroundColor(SSTheme.textSecondary).lineLimit(2)
                }
            }
            Spacer()
            Button("Modifier") { editing = EnsembleEditTarget(ensembleID: ensemble.id) }
                .buttonStyle(.bordered).controlSize(.small)
            Button(ensemble.archived ? "Désarchiver" : "Archiver") { toggleArchive(ensemble) }
                .buttonStyle(.bordered).controlSize(.small)
            Button { pendingDeletion = ensemble } label: {
                Image(systemName: "trash").foregroundColor(SSTheme.danger)
            }
            .buttonStyle(.borderless)
            .help("Supprimer la formation")
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private func reload() {
        do {
            rows = try Database.shared.ensembles(includeArchived: showArchived)
            errorMessage = nil
        } catch { errorMessage = "Lecture des formations impossible : \(error.localizedDescription)" }
    }

    private func toggleArchive(_ ensemble: Ensemble) {
        do { try Database.shared.setEnsembleArchived(id: ensemble.id, archived: !ensemble.archived) }
        catch { errorMessage = error.localizedDescription }
        reload()
    }

    private func delete(_ ensemble: Ensemble) {
        do { try Database.shared.deleteEnsemble(id: ensemble.id) }
        catch { errorMessage = error.localizedDescription }
        reload()
    }
}

// MARK: - Création / modification d'une formation

struct EnsembleEditView: View {
    @Environment(\.presentationMode) private var presentationMode
    @State private var ensembleID: Int?
    @State private var name = ""
    @State private var notes = ""
    @State private var members: [EnsembleMember] = []
    @State private var artists: [Artist] = []
    @State private var artistToAdd = -1
    @State private var editingMember: EnsembleMember?
    @State private var message: String?
    @State private var errorMessage: String?

    init(ensembleID: Int?) {
        _ensembleID = State(initialValue: ensembleID)
    }

    private var availableArtists: [Artist] {
        let current = Set(members.map { $0.artistID })
        return artists.filter { !current.contains($0.id) }
    }

    private var total: Double { members.reduce(0) { $0 + $1.defaultFee } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ensembleID == nil ? "Nouvelle formation" : "Modifier la formation").ssModalTitle()
            TextField("Nom de la formation * (ex. Formation mariage complète)", text: $name)
            TextField("Notes (facultatif)", text: $notes)
            HStack {
                if let message = message {
                    Label(message, systemImage: "checkmark.circle").font(.caption).foregroundColor(SSTheme.success)
                }
                Spacer()
                Button(ensembleID == nil ? "Créer la formation" : "Enregistrer le nom et les notes") { saveHeader() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if ensembleID != nil {
                Divider()
                HStack {
                    Text("MUSICIENS").ssModalSection()
                    Spacer()
                    Text(String(format: "%ld musicien(s) • total %.3f DT", members.count, total))
                        .font(.caption.monospacedDigit()).foregroundColor(SSTheme.textSecondary)
                }
                if members.isEmpty {
                    Text("Aucun musicien pour l'instant : ajoutez-en ci-dessous.")
                        .font(.callout).foregroundColor(SSTheme.textSecondary)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                                memberRow(member, index: index)
                            }
                        }
                        .padding(2)
                    }
                    .frame(maxHeight: 260)
                }
                if availableArtists.isEmpty {
                    Text(artists.isEmpty ? "Ajoutez d'abord des artistes dans l'écran Artistes." : "Tous les artistes font déjà partie de cette formation.")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                } else {
                    HStack(spacing: 8) {
                        SSDropdown(title: "Choisir un artiste", selection: $artistToAdd,
                                   options: [SSDropdownOption(title: "Choisir un artiste", value: -1)] + availableArtists.map {
                                       SSDropdownOption(title: $0.role.isEmpty ? $0.name : "\($0.name) — \($0.role)", value: $0.id)
                                   })
                        Button { addMember() } label: { Label("Ajouter", systemImage: "plus") }
                            .disabled(artistToAdd < 0)
                    }
                    Text("Le cachet habituel de l'artiste est repris ; vous pouvez le modifier pour cette formation.")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }
        }
        .padding(24)
        .frame(width: 600)
        .ssModalSurface()
        .onAppear(perform: load)
        .sheet(item: $editingMember) { member in
            EnsembleMemberForm(member: member) { roleNote, fee in
                do {
                    try Database.shared.updateEnsembleMember(id: member.id, roleNote: roleNote, fee: fee)
                    errorMessage = nil
                } catch { errorMessage = error.localizedDescription }
                reloadMembers()
            }
        }
    }

    private func memberRow(_ member: EnsembleMember, index: Int) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1).").font(.callout.monospacedDigit()).foregroundColor(SSTheme.textSecondary).frame(width: 24, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.artistName).font(.callout.weight(.semibold)).foregroundColor(SSTheme.textPrimary)
                Text([member.roleNote.isEmpty ? member.artistRole : member.roleNote].filter { !$0.isEmpty }.joined())
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
            Spacer()
            Text(String(format: "%.3f DT", member.defaultFee)).font(.callout.monospacedDigit())
            Button { move(member, up: true) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless).disabled(index == 0).help("Monter")
            Button { move(member, up: false) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless).disabled(index == members.count - 1).help("Descendre")
            Button { editingMember = member } label: { Image(systemName: "pencil") }
                .buttonStyle(.borderless).help("Modifier le rôle et le cachet")
            Button { remove(member) } label: { Image(systemName: "minus.circle").foregroundColor(SSTheme.danger) }
                .buttonStyle(.borderless).help("Retirer de la formation")
        }
        .padding(9)
        .ssCard(padding: 0, radius: 8)
    }

    private func load() {
        artists = (try? Database.shared.artists()) ?? []
        if let id = ensembleID, let ensemble = (try? Database.shared.ensembles(includeArchived: true))?.first(where: { $0.id == id }) {
            name = ensemble.name
            notes = ensemble.notes
        }
        reloadMembers()
    }

    private func reloadMembers() {
        guard let id = ensembleID else { members = []; return }
        do { members = try Database.shared.ensembleMembers(ensembleID: id) }
        catch { errorMessage = error.localizedDescription }
    }

    private func saveHeader() {
        do {
            if let id = ensembleID {
                try Database.shared.updateEnsemble(id: id, name: name, notes: notes)
                message = "Enregistré"
            } else {
                ensembleID = try Database.shared.createEnsemble(name: name, notes: notes)
                message = "Formation créée : ajoutez maintenant les musiciens"
            }
            errorMessage = nil
        } catch {
            message = nil
            errorMessage = error.localizedDescription
        }
    }

    private func addMember() {
        guard let id = ensembleID, artistToAdd >= 0 else { return }
        do {
            try Database.shared.addEnsembleMember(ensembleID: id, artistID: artistToAdd)
            artistToAdd = -1
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
        reloadMembers()
    }

    private func move(_ member: EnsembleMember, up: Bool) {
        do { try Database.shared.moveEnsembleMember(id: member.id, up: up) }
        catch { errorMessage = error.localizedDescription }
        reloadMembers()
    }

    private func remove(_ member: EnsembleMember) {
        do { try Database.shared.removeEnsembleMember(id: member.id) }
        catch { errorMessage = error.localizedDescription }
        reloadMembers()
    }
}

struct EnsembleMemberForm: View {
    let member: EnsembleMember
    let save: (String, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var roleNote = ""
    @State private var fee = ""
    @State private var didLoad = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Musicien — \(member.artistName)").font(.title2.bold())
            Text(String(format: "Cachet habituel de l'artiste : %.3f DT", member.artistUsualFee))
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            TextField("Rôle dans la formation (ex. chant principal)", text: $roleNote)
            TextField("Cachet dans cette formation (DT)", text: $fee)
            if parsedAmount(fee, allowEmpty: false) == nil {
                Text("Cachet invalide : saisissez un nombre positif.").font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let value = parsedAmount(fee, allowEmpty: false) else { return }
                    save(roleNote.trimmingCharacters(in: .whitespacesAndNewlines), value)
                    presentationMode.wrappedValue.dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(parsedAmount(fee, allowEmpty: false) == nil)
            }
        }
        .padding(24).frame(width: 440)
        .ssModalSurface()
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            roleNote = member.roleNote
            fee = String(format: "%.3f", member.defaultFee)
        }
    }
}

// MARK: - Affectation d'une formation à une prestation (écran Charges)

struct AssignEnsembleSheet: View {
    let event: MusicEvent
    let onAssigned: () -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var ensembles: [Ensemble] = []
    @State private var selectedID = -1
    @State private var members: [EnsembleMember] = []
    @State private var checked = Set<Int>()
    @State private var fees: [Int: String] = [:]
    @State private var alreadyAssigned = Set<Int>()
    @State private var conflictIDs = Set<Int>()
    @State private var errorMessage: String?

    private var selectedMembers: [EnsembleMember] {
        members.filter { checked.contains($0.artistID) && !alreadyAssigned.contains($0.artistID) }
    }
    private var invalidFee: Bool { selectedMembers.contains { parsedAmount(fees[$0.artistID] ?? "", allowEmpty: false) == nil } }
    private var total: Double { selectedMembers.reduce(0) { $0 + (parsedAmount(fees[$1.artistID] ?? "", allowEmpty: false) ?? 0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Affecter une formation").ssModalTitle()
            Text("\(event.title) • \(event.eventDate)").font(.caption).foregroundColor(SSTheme.textSecondary)
            if ensembles.isEmpty {
                Text("Aucune formation enregistrée. Créez-en une depuis l'écran Artistes, bouton « Formations ».")
                    .foregroundColor(SSTheme.textSecondary)
            } else {
                SSDropdown(title: "Choisir une formation", selection: $selectedID,
                           options: ensembles.map { SSDropdownOption(title: "\($0.name) (\($0.memberCount))", value: $0.id) })
                if members.isEmpty {
                    Text("Cette formation ne contient aucun musicien.").foregroundColor(SSTheme.textSecondary)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(members) { member in memberRow(member) }
                        }
                        .padding(2)
                    }
                    .frame(maxHeight: 300)
                    HStack {
                        Text("\(selectedMembers.count) artiste(s) à affecter").font(.callout)
                        Spacer()
                        Text(String(format: "Total %.3f DT", total)).font(.callout.monospacedDigit().weight(.semibold))
                    }
                }
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Affecter") { assign() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(selectedMembers.isEmpty || invalidFee)
            }
        }
        .padding(24)
        .frame(width: 600)
        .ssModalSurface()
        .onAppear(perform: load)
        .onChange(of: selectedID) { _ in loadMembers() }
    }

    private func memberRow(_ member: EnsembleMember) -> some View {
        let isAlready = alreadyAssigned.contains(member.artistID)
        let isConflict = conflictIDs.contains(member.artistID)
        return HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { isAlready ? false : checked.contains(member.artistID) },
                set: { value in
                    if value { checked.insert(member.artistID) } else { checked.remove(member.artistID) }
                }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(isAlready)
            VStack(alignment: .leading, spacing: 2) {
                Text(member.artistName).font(.callout.weight(.semibold))
                    .foregroundColor(isAlready ? SSTheme.textSecondary : SSTheme.textPrimary)
                if isAlready {
                    Text("Déjà affecté à cette prestation").font(.caption).foregroundColor(SSTheme.textSecondary)
                } else if isConflict {
                    Label("Conflit d'horaire", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundColor(SSTheme.danger)
                } else if !(member.roleNote.isEmpty && member.artistRole.isEmpty) {
                    Text(member.roleNote.isEmpty ? member.artistRole : member.roleNote)
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
            }
            Spacer()
            TextField("Cachet (DT)", text: Binding(get: { fees[member.artistID] ?? "" },
                                                   set: { fees[member.artistID] = $0 }))
                .frame(width: 130)
                .disabled(isAlready || !checked.contains(member.artistID))
        }
        .padding(8)
        .ssCard(padding: 0, radius: 8)
    }

    private func load() {
        do {
            ensembles = try Database.shared.ensembles()
            if selectedID < 0, let first = ensembles.first { selectedID = first.id }
            loadMembers()
        } catch { errorMessage = error.localizedDescription }
    }

    private func loadMembers() {
        guard selectedID >= 0 else { members = []; return }
        do {
            members = try Database.shared.ensembleMembers(ensembleID: selectedID)
            alreadyAssigned = try Database.shared.assignedArtistIDs(eventID: event.id)
            checked = Set(members.map { $0.artistID }).subtracting(alreadyAssigned)
            fees = Dictionary(uniqueKeysWithValues: members.map { ($0.artistID, String(format: "%.3f", $0.defaultFee)) })
            conflictIDs = []
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    private func assign() {
        var list: [EnsembleAssignmentMember] = []
        for member in selectedMembers {
            guard let fee = parsedAmount(fees[member.artistID] ?? "", allowEmpty: false) else {
                errorMessage = "Cachet invalide pour \(member.artistName)."
                return
            }
            list.append(EnsembleAssignmentMember(artistID: member.artistID, artistName: member.artistName, agreedFee: fee))
        }
        do {
            try Database.shared.assignEnsemble(eventID: event.id, members: list)
            onAssigned()
            presentationMode.wrappedValue.dismiss()
        } catch let conflict as EnsembleConflictError {
            conflictIDs = Set(conflict.artistIDs)
            errorMessage = conflict.localizedDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
