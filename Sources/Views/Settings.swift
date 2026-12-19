import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Paramètres

struct SettingsView: View {
    @AppStorage(ContractSettings.bandNameKey) private var bandName = ContractSettings.defaultBandName
    @AppStorage(ContractSettings.termsKey) private var terms = ContractSettings.defaultTerms
    @State private var statusMessage: String?
    @State private var statusIsError = false

    private let database = Database.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Paramètres").font(.title2.bold())
                    Text("Contrat, sauvegardes et informations sur l'application")
                        .foregroundColor(SSTheme.textSecondary)
                }

                contractCard
                OrganizationSettingsCard()
                RemindersSettingsCard()
                dataCard
                LicenseCardView()
                ResetDatabaseCard()
                aboutCard
            }
            .padding(2)
        }
        .background(SSTheme.background)
    }

    private var contractCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Contrat et documents", systemImage: "doc.text").font(.headline)
            Text("Ces informations apparaissent sur le contrat PDF exporté depuis une prestation.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text("Nom de la troupe").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
            TextField("Nom affiché en tête du contrat", text: $bandName)
            Text("Mentions et conditions du contrat").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
            TextEditor(text: $terms)
                .font(.system(size: 13))
                .frame(minHeight: 90)
                .padding(6)
                .background(SSTheme.input)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SSTheme.border, lineWidth: 1))
                .cornerRadius(8)
            HStack {
                Spacer()
                Button("Rétablir les valeurs par défaut") {
                    bandName = ContractSettings.defaultBandName
                    terms = ContractSettings.defaultTerms
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Données et sauvegardes", systemImage: "externaldrive").font(.headline)
            if database.isUsingCustomDatabasePath {
                Label("Base de test active (variable SEVEN_SKIES_DB_PATH)", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
            }
            Text("Base ouverte").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
            Text(database.databasePath)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Text("Une copie automatique est faite au premier lancement de chaque journée, avant toute mise à jour de la base. Les \(Database.automaticBackupRetention) dernières sont conservées dans le dossier « \(Database.backupFolderName) ».")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { saveBackup() } label: {
                    Label("Sauvegarder la base maintenant…", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                Button { openBackupFolder() } label: {
                    Label("Ouvrir le dossier des sauvegardes", systemImage: "folder")
                }
            }
            if let statusMessage = statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundColor(statusIsError ? SSTheme.danger : SSTheme.success)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("À propos", systemImage: "info.circle").font(.headline)
            Text("Seven Skies Manager — Version 0.11.0")
            Text("Application locale : les données restent sur ce Mac.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text("Développé par Mohamed Sahby Mouakhar")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text("© 2026 Mohamed Sahby Mouakhar. Tous droits réservés.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }

    private func saveBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "sqlite") ?? .data]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmm"
        panel.nameFieldStringValue = "Sauvegarde-SevenSkies-\(formatter.string(from: Date())).sqlite"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try database.backupDatabase(to: url)
            statusIsError = false
            statusMessage = "Sauvegarde enregistrée : \(url.path)"
        } catch {
            statusIsError = true
            statusMessage = "Sauvegarde impossible : \(error.localizedDescription)"
        }
    }

    private func openBackupFolder() {
        let folder = database.backupFolderURL
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(folder)
        } catch {
            statusIsError = true
            statusMessage = "Dossier inaccessible : \(error.localizedDescription)"
        }
    }
}
