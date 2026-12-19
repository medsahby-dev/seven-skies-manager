import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Formations types : groupes d'artistes habituels, affectables à une prestation en un clic.
// Tables additives (voir Docs/JUSTIFICATION_SCHEMA_0.11_FORMATIONS.md) ; aucune table existante modifiée.

struct Ensemble: Identifiable {
    let id: Int
    let name: String
    let notes: String
    let archived: Bool
    let memberCount: Int
    let totalFee: Double
}

struct EnsembleMember: Identifiable {
    let id: Int
    let ensembleID: Int
    let artistID: Int
    let artistName: String
    let artistRole: String
    let roleNote: String
    let defaultFee: Double
    let position: Int
    let artistUsualFee: Double
}

struct EnsembleAssignmentMember {
    let artistID: Int
    let artistName: String
    let agreedFee: Double
}

struct EnsembleAssignmentResult {
    let assigned: [String]
    let alreadyAssigned: [String]
}

/// Conflit d'horaire lors de l'affectation d'une formation : rien n'a été inséré.
struct EnsembleConflictError: LocalizedError {
    let artistIDs: [Int]
    let artistNames: [String]
    var errorDescription: String? {
        "Conflit d'horaire : \(artistNames.joined(separator: ", ")) \(artistNames.count > 1 ? "sont déjà affectés" : "est déjà affecté(e)") à une autre prestation sur ce créneau. Aucun artiste n'a été affecté : décochez-les ou modifiez les horaires."
    }
}

extension Database {
    func migrateEnsembles() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS ensembles (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL UNIQUE COLLATE NOCASE,
                notes TEXT NOT NULL DEFAULT '',
                archived INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            );
            CREATE TABLE IF NOT EXISTS ensemble_members (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                ensemble_id INTEGER NOT NULL REFERENCES ensembles(id) ON DELETE CASCADE,
                artist_id INTEGER NOT NULL REFERENCES artists(id),
                role_note TEXT NOT NULL DEFAULT '',
                default_fee REAL NOT NULL DEFAULT 0 CHECK(default_fee >= 0),
                position INTEGER NOT NULL DEFAULT 0,
                UNIQUE(ensemble_id, artist_id)
            );
            CREATE INDEX IF NOT EXISTS idx_ensemble_members_ensemble ON ensemble_members(ensemble_id, position);
            """)
    }

    // MARK: Formations

    func ensembles(includeArchived: Bool = false) throws -> [Ensemble] {
        let statement = try prepare("""
            SELECT e.id, e.name, e.notes, e.archived,
                   (SELECT COUNT(*) FROM ensemble_members m WHERE m.ensemble_id = e.id),
                   (SELECT COALESCE(SUM(m.default_fee), 0) FROM ensemble_members m WHERE m.ensemble_id = e.id)
            FROM ensembles e
            WHERE (? = 1 OR e.archived = 0)
            ORDER BY e.archived, e.name COLLATE NOCASE
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, includeArchived ? 1 : 0)
        var result: [Ensemble] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(Ensemble(
                id: Int(sqlite3_column_int(statement, 0)),
                name: string(statement, 1), notes: string(statement, 2),
                archived: sqlite3_column_int(statement, 3) != 0,
                memberCount: Int(sqlite3_column_int(statement, 4)),
                totalFee: sqlite3_column_double(statement, 5)))
        }
        return result
    }

    private func ensureUniqueEnsembleName(_ name: String, excluding id: Int?) throws {
        let statement = try prepare("SELECT COUNT(*) FROM ensembles WHERE name = ? COLLATE NOCASE AND id != ?")
        defer { sqlite3_finalize(statement) }
        bind(name, to: 1, in: statement)
        sqlite3_bind_int(statement, 2, Int32(id ?? -1))
        guard sqlite3_step(statement) == SQLITE_ROW else { throw dbError("Vérification du nom impossible.") }
        if sqlite3_column_int(statement, 0) > 0 {
            throw dbError("Une formation porte déjà le nom « \(name) ».")
        }
    }

    @discardableResult
    func createEnsemble(name: String, notes: String = "") throws -> Int {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw dbError("Le nom de la formation est obligatoire.") }
        try ensureUniqueEnsembleName(cleaned, excluding: nil)
        let statement = try prepare("INSERT INTO ensembles(name, notes) VALUES(?, ?)")
        defer { sqlite3_finalize(statement) }
        bind(cleaned, to: 1, in: statement)
        bind(notes, to: 2, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Création de la formation impossible.") }
        return Int(sqlite3_last_insert_rowid(db))
    }

    func updateEnsemble(id: Int, name: String, notes: String) throws {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw dbError("Le nom de la formation est obligatoire.") }
        try ensureUniqueEnsembleName(cleaned, excluding: id)
        let statement = try prepare("UPDATE ensembles SET name = ?, notes = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(cleaned, to: 1, in: statement)
        bind(notes, to: 2, in: statement)
        sqlite3_bind_int(statement, 3, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Modification de la formation impossible.") }
    }

    func setEnsembleArchived(id: Int, archived: Bool) throws {
        let statement = try prepare("UPDATE ensembles SET archived = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, archived ? 1 : 0)
        sqlite3_bind_int(statement, 2, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Archivage de la formation impossible.") }
    }

    /// Supprime une formation et sa composition. Les cachets déjà affectés aux prestations ne sont pas touchés.
    func deleteEnsemble(id: Int) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            for sql in ["DELETE FROM ensemble_members WHERE ensemble_id = ?", "DELETE FROM ensembles WHERE id = ?"] {
                let statement = try prepare(sql)
                sqlite3_bind_int(statement, 1, Int32(id))
                let result = sqlite3_step(statement)
                sqlite3_finalize(statement)
                guard result == SQLITE_DONE else { throw dbError("Suppression de la formation impossible.") }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    // MARK: Membres

    func ensembleMembers(ensembleID: Int) throws -> [EnsembleMember] {
        let statement = try prepare("""
            SELECT m.id, m.ensemble_id, m.artist_id, a.name, a.role, m.role_note, m.default_fee, m.position, a.cachet
            FROM ensemble_members m JOIN artists a ON a.id = m.artist_id
            WHERE m.ensemble_id = ?
            ORDER BY m.position, m.id
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(ensembleID))
        var result: [EnsembleMember] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(EnsembleMember(
                id: Int(sqlite3_column_int(statement, 0)),
                ensembleID: Int(sqlite3_column_int(statement, 1)),
                artistID: Int(sqlite3_column_int(statement, 2)),
                artistName: string(statement, 3), artistRole: string(statement, 4),
                roleNote: string(statement, 5),
                defaultFee: sqlite3_column_double(statement, 6),
                position: Int(sqlite3_column_int(statement, 7)),
                artistUsualFee: sqlite3_column_double(statement, 8)))
        }
        return result
    }

    /// Ajoute un artiste ; sans cachet précisé, son cachet habituel est repris.
    @discardableResult
    func addEnsembleMember(ensembleID: Int, artistID: Int, roleNote: String = "", fee: Double? = nil) throws -> Int {
        let lookup = try prepare("SELECT cachet FROM artists WHERE id = ?")
        sqlite3_bind_int(lookup, 1, Int32(artistID))
        guard sqlite3_step(lookup) == SQLITE_ROW else {
            sqlite3_finalize(lookup)
            throw dbError("Artiste introuvable.")
        }
        let usual = sqlite3_column_double(lookup, 0)
        sqlite3_finalize(lookup)
        let value = fee ?? usual
        guard value.isFinite, value >= 0 else { throw dbError("Le cachet doit être positif ou nul.") }

        let duplicate = try prepare("SELECT COUNT(*) FROM ensemble_members WHERE ensemble_id = ? AND artist_id = ?")
        sqlite3_bind_int(duplicate, 1, Int32(ensembleID))
        sqlite3_bind_int(duplicate, 2, Int32(artistID))
        let exists = sqlite3_step(duplicate) == SQLITE_ROW && sqlite3_column_int(duplicate, 0) > 0
        sqlite3_finalize(duplicate)
        if exists { throw dbError("Cet artiste fait déjà partie de la formation.") }

        let statement = try prepare("""
            INSERT INTO ensemble_members(ensemble_id, artist_id, role_note, default_fee, position)
            VALUES(?, ?, ?, ?, (SELECT COALESCE(MAX(position), 0) + 1 FROM ensemble_members WHERE ensemble_id = ?))
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(ensembleID))
        sqlite3_bind_int(statement, 2, Int32(artistID))
        bind(roleNote, to: 3, in: statement)
        sqlite3_bind_double(statement, 4, value)
        sqlite3_bind_int(statement, 5, Int32(ensembleID))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout du membre impossible.") }
        return Int(sqlite3_last_insert_rowid(db))
    }

    func updateEnsembleMember(id: Int, roleNote: String, fee: Double) throws {
        guard fee.isFinite, fee >= 0 else { throw dbError("Le cachet doit être positif ou nul.") }
        let statement = try prepare("UPDATE ensemble_members SET role_note = ?, default_fee = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(roleNote, to: 1, in: statement)
        sqlite3_bind_double(statement, 2, fee)
        sqlite3_bind_int(statement, 3, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Modification du membre impossible.") }
    }

    private func renumberEnsembleMembers(ensembleID: Int) throws {
        let members = try ensembleMembers(ensembleID: ensembleID)
        for (index, member) in members.enumerated() {
            let statement = try prepare("UPDATE ensemble_members SET position = ? WHERE id = ?")
            sqlite3_bind_int(statement, 1, Int32(index + 1))
            sqlite3_bind_int(statement, 2, Int32(member.id))
            let result = sqlite3_step(statement)
            sqlite3_finalize(statement)
            guard result == SQLITE_DONE else { throw dbError("Réorganisation de la formation impossible.") }
        }
    }

    private func ensembleIDForMember(_ memberID: Int) throws -> Int {
        let statement = try prepare("SELECT ensemble_id FROM ensemble_members WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(memberID))
        guard sqlite3_step(statement) == SQLITE_ROW else { throw dbError("Membre introuvable.") }
        return Int(sqlite3_column_int(statement, 0))
    }

    func removeEnsembleMember(id: Int) throws {
        let ensembleID = try ensembleIDForMember(id)
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let statement = try prepare("DELETE FROM ensemble_members WHERE id = ?")
            sqlite3_bind_int(statement, 1, Int32(id))
            let result = sqlite3_step(statement)
            sqlite3_finalize(statement)
            guard result == SQLITE_DONE else { throw dbError("Retrait du membre impossible.") }
            try renumberEnsembleMembers(ensembleID: ensembleID)
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Déplace un membre d'un rang vers le haut (up = true) ou vers le bas.
    func moveEnsembleMember(id: Int, up: Bool) throws {
        let ensembleID = try ensembleIDForMember(id)
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            try renumberEnsembleMembers(ensembleID: ensembleID)
            let members = try ensembleMembers(ensembleID: ensembleID)
            if let index = members.firstIndex(where: { $0.id == id }) {
                let target = up ? index - 1 : index + 1
                if target >= 0 && target < members.count {
                    for (memberID, position) in [(members[index].id, target + 1), (members[target].id, index + 1)] {
                        let statement = try prepare("UPDATE ensemble_members SET position = ? WHERE id = ?")
                        sqlite3_bind_int(statement, 1, Int32(position))
                        sqlite3_bind_int(statement, 2, Int32(memberID))
                        let result = sqlite3_step(statement)
                        sqlite3_finalize(statement)
                        guard result == SQLITE_DONE else { throw dbError("Déplacement du membre impossible.") }
                    }
                }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    // MARK: Affectation à une prestation

    /// Artistes déjà affectés à une prestation (identifiants).
    func assignedArtistIDs(eventID: Int) throws -> Set<Int> {
        let statement = try prepare("SELECT artist_id FROM artist_fees WHERE event_id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var ids = Set<Int>()
        while sqlite3_step(statement) == SQLITE_ROW { ids.insert(Int(sqlite3_column_int(statement, 0))) }
        return ids
    }

    /// Affecte une sélection de musiciens en une seule transaction.
    /// Les artistes déjà affectés sont ignorés ; au moindre conflit d'horaire, rien n'est inséré.
    @discardableResult
    func assignEnsemble(eventID: Int, members: [EnsembleAssignmentMember]) throws -> EnsembleAssignmentResult {
        for member in members {
            guard member.agreedFee.isFinite, member.agreedFee >= 0 else {
                throw dbError("Le cachet de \(member.artistName) doit être positif ou nul.")
            }
        }
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let event = try prepare("SELECT COUNT(*) FROM events WHERE id = ?")
            sqlite3_bind_int(event, 1, Int32(eventID))
            let eventExists = sqlite3_step(event) == SQLITE_ROW && sqlite3_column_int(event, 0) > 0
            sqlite3_finalize(event)
            guard eventExists else { throw dbError("Prestation introuvable.") }

            let already = try assignedArtistIDs(eventID: eventID)
            var alreadyNames: [String] = []
            var toInsert: [EnsembleAssignmentMember] = []
            var seen = Set<Int>()
            for member in members where !seen.contains(member.artistID) {
                seen.insert(member.artistID)
                if already.contains(member.artistID) { alreadyNames.append(member.artistName) } else { toInsert.append(member) }
            }

            var conflictIDs: [Int] = []
            var conflictNames: [String] = []
            for member in toInsert {
                do {
                    try validateArtistSchedule(eventID: eventID, artistID: member.artistID, artistName: member.artistName)
                } catch let error as NSError where error.domain == "SevenSkiesSchedule" {
                    conflictIDs.append(member.artistID)
                    conflictNames.append(member.artistName)
                }
            }
            if !conflictNames.isEmpty {
                throw EnsembleConflictError(artistIDs: conflictIDs, artistNames: conflictNames)
            }

            for member in toInsert {
                let lookup = try prepare("SELECT cachet FROM artists WHERE id = ?")
                sqlite3_bind_int(lookup, 1, Int32(member.artistID))
                guard sqlite3_step(lookup) == SQLITE_ROW else {
                    sqlite3_finalize(lookup)
                    throw dbError("Artiste introuvable : \(member.artistName).")
                }
                let usual = sqlite3_column_double(lookup, 0)
                sqlite3_finalize(lookup)

                let insert = try prepare("""
                    INSERT INTO artist_fees(event_id, artist_id, artist_name, default_fee, agreed_fee, payment_status, paid_amount)
                    VALUES(?,?,?,?,?,?,0)
                    """)
                sqlite3_bind_int(insert, 1, Int32(eventID))
                sqlite3_bind_int(insert, 2, Int32(member.artistID))
                bind(member.artistName, to: 3, in: insert)
                sqlite3_bind_double(insert, 4, usual)
                sqlite3_bind_double(insert, 5, member.agreedFee)
                bind(remunerationStatus(paid: 0, agreed: member.agreedFee), to: 6, in: insert)
                let result = sqlite3_step(insert)
                sqlite3_finalize(insert)
                guard result == SQLITE_DONE else { throw dbError("Affectation de \(member.artistName) impossible.") }
            }
            try execute("COMMIT")
            return EnsembleAssignmentResult(assigned: toInsert.map { $0.artistName }, alreadyAssigned: alreadyNames)
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}
