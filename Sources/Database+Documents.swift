import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Registre des documents (devis, reçus, contrats, récapitulatifs)
// Table additive `documents` (voir Docs/JUSTIFICATION_SCHEMA_0.10_DOCUMENTS.md).
// Les numéros sont attribués en séquence par type et par année, jamais réutilisés ni modifiés.
// Aucun document n'est supprimé : un document erroné est marqué « annulé » avec son motif.

enum DocumentType: String, CaseIterable, Identifiable, Hashable {
    case quote = "quote"
    case depositReceipt = "deposit_receipt"
    case paymentReceipt = "payment_receipt"
    case contract = "contract"
    case summary = "summary"

    var id: String { rawValue }

    var prefix: String {
        switch self {
        case .quote: return "DEV"
        case .depositReceipt: return "RAC"
        case .paymentReceipt: return "REC"
        case .contract: return "CTR"
        case .summary: return "RCP"
        }
    }

    var title: String {
        switch self {
        case .quote: return "Devis"
        case .depositReceipt: return "Reçu d'acompte"
        case .paymentReceipt: return "Reçu de paiement"
        case .contract: return "Contrat"
        case .summary: return "Récapitulatif financier"
        }
    }
}

struct DocumentRecord: Identifiable {
    let id: Int
    let number: String
    let type: DocumentType
    let eventID: Int?
    let eventTitle: String
    let clientName: String
    let amount: Double
    let filePath: String
    let note: String
    let createdAt: String
    let cancelled: Bool

    var fileExists: Bool {
        !filePath.isEmpty && FileManager.default.fileExists(atPath: filePath)
    }
}

extension Database {
    func migrateDocuments() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS documents (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                number TEXT NOT NULL UNIQUE,
                doc_type TEXT NOT NULL CHECK(doc_type IN ('quote','deposit_receipt','payment_receipt','contract','summary')),
                event_id INTEGER REFERENCES events(id),
                client_name TEXT NOT NULL DEFAULT '',
                amount REAL NOT NULL DEFAULT 0,
                file_path TEXT NOT NULL DEFAULT '',
                note TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            );
            CREATE INDEX IF NOT EXISTS idx_documents_type ON documents(doc_type);
            CREATE INDEX IF NOT EXISTS idx_documents_event ON documents(event_id);
        """)
        // Colonne additive : marque d'annulation (le document reste au registre avec son numéro).
        let columns = try prepare("PRAGMA table_info(documents)")
        var hasCancelled = false
        while sqlite3_step(columns) == SQLITE_ROW {
            if string(columns, 1) == "cancelled" { hasCancelled = true }
        }
        sqlite3_finalize(columns)
        if !hasCancelled {
            try execute("ALTER TABLE documents ADD COLUMN cancelled INTEGER NOT NULL DEFAULT 0")
        }
    }

    /// Prochain numéro pour un type et une année, ex. DEV-2027-0003. Les numéros annulés comptent : jamais réutilisés.
    private func nextDocumentNumber(type: DocumentType, year: Int) throws -> String {
        let base = "\(type.prefix)-\(year)-"
        let statement = try prepare("""
            SELECT COALESCE(MAX(CAST(substr(number, ?) AS INTEGER)), 0)
            FROM documents WHERE number LIKE ?
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(base.count + 1))
        bind(base + "%", to: 2, in: statement)
        guard sqlite3_step(statement) == SQLITE_ROW else { throw dbError("Numérotation du document impossible.") }
        // Après une remise à zéro de la base, la numérotation reprend au dernier numéro archivé (app_meta).
        let archivedLast = (try? metaValue("doc_last_" + base)).flatMap { $0 }.flatMap { Int($0) } ?? 0
        let last = max(Int(sqlite3_column_int(statement, 0)), archivedLast)
        return base + String(format: "%04d", last + 1)
    }

    /// Inscrit un document au registre et renvoie son numéro (attribué en transaction).
    @discardableResult
    func createDocument(type: DocumentType, eventID: Int?, clientName: String, amount: Double,
                        note: String = "", year: Int? = nil) throws -> String {
        guard amount.isFinite, amount >= 0 else { throw dbError("Le montant du document doit être positif ou nul.") }
        let documentYear = year ?? Calendar(identifier: .gregorian).component(.year, from: Date())
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let number = try nextDocumentNumber(type: type, year: documentYear)
            let insert = try prepare("""
                INSERT INTO documents(number, doc_type, event_id, client_name, amount, note)
                VALUES(?,?,?,?,?,?)
                """)
            bind(number, to: 1, in: insert)
            bind(type.rawValue, to: 2, in: insert)
            if let eventID = eventID { sqlite3_bind_int(insert, 3, Int32(eventID)) } else { sqlite3_bind_null(insert, 3) }
            bind(clientName, to: 4, in: insert)
            sqlite3_bind_double(insert, 5, amount)
            bind(note.trimmingCharacters(in: .whitespacesAndNewlines), to: 6, in: insert)
            let result = sqlite3_step(insert)
            sqlite3_finalize(insert)
            guard result == SQLITE_DONE else { throw dbError("Inscription du document au registre impossible.") }
            try execute("COMMIT")
            return number
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Registre filtré : par type et par recherche (numéro, client ou prestation).
    func documents(type: DocumentType? = nil, search: String = "") throws -> [DocumentRecord] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let statement = try prepare("""
            SELECT d.id, d.number, d.doc_type, d.event_id, COALESCE(e.title, ''), d.client_name,
                   d.amount, d.file_path, d.note, d.created_at, d.cancelled
            FROM documents d LEFT JOIN events e ON e.id = d.event_id
            WHERE (? = '' OR d.doc_type = ?)
              AND (? = '' OR lower(d.number) LIKE ? OR lower(d.client_name) LIKE ? OR lower(COALESCE(e.title, '')) LIKE ?)
            ORDER BY d.created_at DESC, d.id DESC
            """)
        defer { sqlite3_finalize(statement) }
        let typeValue = type?.rawValue ?? ""
        let pattern = "%" + query + "%"
        bind(typeValue, to: 1, in: statement)
        bind(typeValue, to: 2, in: statement)
        bind(query, to: 3, in: statement)
        bind(pattern, to: 4, in: statement)
        bind(pattern, to: 5, in: statement)
        bind(pattern, to: 6, in: statement)
        var result: [DocumentRecord] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let type = DocumentType(rawValue: string(statement, 2)) else { continue }
            result.append(DocumentRecord(
                id: Int(sqlite3_column_int(statement, 0)),
                number: string(statement, 1),
                type: type,
                eventID: sqlite3_column_type(statement, 3) == SQLITE_NULL ? nil : Int(sqlite3_column_int(statement, 3)),
                eventTitle: string(statement, 4),
                clientName: string(statement, 5),
                amount: sqlite3_column_double(statement, 6),
                filePath: string(statement, 7),
                note: string(statement, 8),
                createdAt: string(statement, 9),
                cancelled: sqlite3_column_int(statement, 10) != 0))
        }
        return result
    }

    /// Annule un document (motif obligatoire). Le numéro et le fichier restent au registre.
    func cancelDocument(id: Int, reason: String) throws {
        let cleaned = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw dbError("Le motif d'annulation est obligatoire.") }
        let lookup = try prepare("SELECT cancelled, note FROM documents WHERE id = ?")
        sqlite3_bind_int(lookup, 1, Int32(id))
        guard sqlite3_step(lookup) == SQLITE_ROW else {
            sqlite3_finalize(lookup)
            throw dbError("Document introuvable.")
        }
        let alreadyCancelled = sqlite3_column_int(lookup, 0) != 0
        let previousNote = string(lookup, 1)
        sqlite3_finalize(lookup)
        guard !alreadyCancelled else { throw dbError("Ce document est déjà annulé.") }
        let note = (previousNote.isEmpty ? "" : previousNote + " — ") + "Annulé : " + cleaned
        let update = try prepare("UPDATE documents SET cancelled = 1, note = ? WHERE id = ?")
        defer { sqlite3_finalize(update) }
        bind(note, to: 1, in: update)
        sqlite3_bind_int(update, 2, Int32(id))
        guard sqlite3_step(update) == SQLITE_DONE else { throw dbError("Annulation du document impossible.") }
    }

    /// Enregistre l'emplacement du PDF (première génération ou régénération avec le même numéro).
    func updateDocumentFilePath(id: Int, path: String) throws {
        let update = try prepare("UPDATE documents SET file_path = ? WHERE id = ?")
        defer { sqlite3_finalize(update) }
        bind(path, to: 1, in: update)
        sqlite3_bind_int(update, 2, Int32(id))
        guard sqlite3_step(update) == SQLITE_DONE, sqlite3_changes(db) == 1 else {
            throw dbError("Mise à jour de l'emplacement du document impossible.")
        }
    }
}
