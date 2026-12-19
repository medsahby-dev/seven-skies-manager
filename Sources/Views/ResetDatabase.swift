import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Carte Paramètres : « Repartir d'une base vide », avec archive automatique et confirmation écrite.
struct ResetDatabaseCard: View {
    @State private var showingSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Repartir d'une base vide", systemImage: "arrow.counterclockwise.circle")
                .font(.headline).foregroundColor(SSTheme.textPrimary)
            Text("Efface les artistes, clients, prestations, paiements, répertoire et documents pour recommencer à zéro (par exemple après des essais). La base actuelle est d'abord archivée dans le dossier des sauvegardes : elle reste récupérable.")
                .font(.callout).foregroundColor(SSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { showingSheet = true } label: {
                Label("Repartir d'une base vide…", systemImage: "trash")
            }
            .buttonStyle(.bordered)
            .tint(SSTheme.danger)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 13)
        .sheet(isPresented: $showingSheet) {
            ResetDatabaseSheet()
        }
    }
}

struct ResetDatabaseSheet: View {
    @Environment(\.presentationMode) private var presentationMode
    @State private var confirmation = ""
    @State private var result: DatabaseResetResult?
    @State private var errorMessage: String?
    @State private var working = false

    private static let confirmationWord = "RÉINITIALISER"

    // Accepte « RÉINITIALISER » avec ou sans accent, quelle que soit la casse.
    private var isConfirmed: Bool {
        let typed = confirmation.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "fr_FR"))
        return typed == "reinitialiser"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let result = result {
                Label("Base réinitialisée", systemImage: "checkmark.circle.fill")
                    .font(.title2.bold()).foregroundColor(SSTheme.success)
                Text("L'ancienne base (\(result.archivedRows) ligne(s)) a été archivée et vérifiée :")
                    .foregroundColor(SSTheme.textSecondary)
                Text(result.archiveURL.lastPathComponent)
                    .font(.callout.monospaced()).foregroundColor(SSTheme.textPrimary)
                    .textSelection(.enabled)
                Text("Pour la récupérer plus tard : quittez l'application, gardez une copie de la base actuelle, puis remplacez le fichier seven-skies.sqlite par cette archive (renommée).")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Afficher l'archive dans le Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([result.archiveURL])
                    }
                    Spacer()
                    Button("Fermer") { presentationMode.wrappedValue.dismiss() }
                        .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                }
            } else {
                Text("Repartir d'une base vide").ssModalTitle()
                VStack(alignment: .leading, spacing: 6) {
                    Label("Une archive complète de la base actuelle est créée et vérifiée avant toute suppression.", systemImage: "archivebox")
                    Label("Seront effacés : artistes, clients, prestations, charges, paiements, remboursements, répertoire et registre des documents.", systemImage: "trash")
                    Label("Sont conservés : paramètres, coordonnées de la troupe, licence. La numérotation des documents continue (aucun numéro réutilisé).", systemImage: "lock")
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                Text("Pour confirmer, tapez \(Self.confirmationWord) :")
                    .font(.callout.weight(.semibold))
                TextField(Self.confirmationWord, text: $confirmation)
                if let errorMessage = errorMessage {
                    Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Spacer()
                    Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                    Button("Archiver puis réinitialiser") { perform() }
                        .buttonStyle(.borderedProminent).tint(SSTheme.danger)
                        .disabled(!isConfirmed || working)
                }
            }
        }
        .padding(24).frame(width: 520)
        .ssModalSurface()
    }

    private func perform() {
        guard isConfirmed else { return }
        working = true
        do {
            result = try Database.shared.resetToEmptyDatabase()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        working = false
    }
}
