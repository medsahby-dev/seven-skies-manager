import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// « Repartir d'une base vide » : la base actuelle est d'abord archivée et vérifiée, puis seulement vidée.
// Rien n'est supprimé sur le disque. Le schéma, les réglages et la table interne app_meta (licence, démo,
// numérotation des documents) sont conservés.

extension Notification.Name {
    static let ssmDatabaseDidReset = Notification.Name("ssmDatabaseDidReset")
}

struct DatabaseResetResult {
    let archiveURL: URL
    let clearedTables: [String]
    let archivedRows: Int
}

extension Database {
    /// Tables jamais vidées : métadonnées internes (compteur de la démo, numérotation des documents).
    static let tablesKeptOnReset: Set<String> = ["app_meta"]

    func userTables() throws -> [String] {
        let statement = try prepare("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name")
        defer { sqlite3_finalize(statement) }
        var names: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW { names.append(string(statement, 0)) }
        return names
    }

    private func rowCounts(on handle: OpaquePointer?, tables: [String]) -> [String: Int]? {
        var result: [String: Int] = [:]
        for table in tables {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, "SELECT COUNT(*) FROM \"\(table)\"", -1, &statement, nil) == SQLITE_OK else { return nil }
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
            result[table] = Int(sqlite3_column_int64(statement, 0))
        }
        return result
    }

    @discardableResult
    func resetToEmptyDatabase(now: Date = Date()) throws -> DatabaseResetResult {
        let tables = try userTables()
        guard let liveCounts = rowCounts(on: db, tables: tables) else { throw dbError("Lecture de la base impossible : rien n'a été modifié.") }

        // 1. Archive complète, dans le dossier des sauvegardes (jamais concernée par la rotation automatique).
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd_HHmmss"
        let archive = backupFolderURL.appendingPathComponent("archive-avant-reinitialisation-\(stamp.string(from: now)).sqlite")
        try backupDatabase(to: archive)

        // 2. Vérification de l'archive avant toute suppression : intégrité et mêmes nombres de lignes.
        var copy: OpaquePointer?
        guard sqlite3_open_v2(archive.path, &copy, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(copy)
            throw dbError("L'archive n'a pas pu être relue : rien n'a été modifié.")
        }
        var integrity = ""
        var check: OpaquePointer?
        if sqlite3_prepare_v2(copy, "PRAGMA integrity_check", -1, &check, nil) == SQLITE_OK, sqlite3_step(check) == SQLITE_ROW,
           let text = sqlite3_column_text(check, 0) {
            integrity = String(cString: text)
        }
        sqlite3_finalize(check)
        let archivedCounts = rowCounts(on: copy, tables: tables)
        sqlite3_close(copy)
        guard integrity == "ok", let counts = archivedCounts, counts == liveCounts else {
            throw dbError("L'archive est incomplète ou endommagée : la réinitialisation est annulée, rien n'a été modifié.")
        }

        // 3. La numérotation des documents continue après la remise à zéro : aucun numéro ne sera réutilisé.
        if tables.contains("documents") {
            let statement = try prepare("""
                SELECT substr(number, 1, 9), MAX(CAST(substr(number, 10) AS INTEGER)) FROM documents GROUP BY substr(number, 1, 9)
                """)
            var highest: [(String, Int)] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                highest.append((string(statement, 0), Int(sqlite3_column_int(statement, 1))))
            }
            sqlite3_finalize(statement)
            for (base, last) in highest {
                let key = "doc_last_" + base
                let stored = (try? metaValue(key)).flatMap { $0 }.flatMap { Int($0) } ?? 0
                try setMetaValue(key, String(max(stored, last)))
            }
        }

        // 4. Vidage en une seule transaction ; en cas d'erreur, tout est annulé.
        let toClear = tables.filter { !Self.tablesKeptOnReset.contains($0) }
        try execute("PRAGMA foreign_keys = OFF")
        do {
            try execute("BEGIN IMMEDIATE TRANSACTION")
            do {
                for table in toClear { try execute("DELETE FROM \"\(table)\"") }
                let sequenceExists = try prepare("SELECT COUNT(*) FROM sqlite_master WHERE name = 'sqlite_sequence'")
                let hasSequence = sqlite3_step(sequenceExists) == SQLITE_ROW && sqlite3_column_int(sequenceExists, 0) > 0
                sqlite3_finalize(sequenceExists)
                if hasSequence {
                    let list = toClear.map { "'\($0.replacingOccurrences(of: "'", with: "''"))'" }.joined(separator: ",")
                    if !list.isEmpty { try execute("DELETE FROM sqlite_sequence WHERE name IN (\(list))") }
                }
                try execute("COMMIT")
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
        } catch {
            try? execute("PRAGMA foreign_keys = ON")
            throw error
        }
        try execute("PRAGMA foreign_keys = ON")

        let result = DatabaseResetResult(archiveURL: archive, clearedTables: toClear,
                                         archivedRows: liveCounts.values.reduce(0, +))
        DispatchQueue.main.async { NotificationCenter.default.post(name: .ssmDatabaseDidReset, object: nil) }
        return result
    }
}
