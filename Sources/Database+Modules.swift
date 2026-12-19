import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Migrations additives des modules 0.10. Chaque module crée ses propres tables (CREATE TABLE IF NOT EXISTS),
// sans jamais modifier ni supprimer une table existante. Justification : Docs/JUSTIFICATION_SCHEMA_0.10.md.
extension Database {
    func runModuleMigrations() throws {
        try migrateRepertoire()
        try migrateDocuments()
        try migrateLicence()
        try migrateClientPayments()
        try migrateEnsembles()
    }
}
