import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Répertoire musical (0.10)
// Tables additives `songs` et `event_setlist` : aucune table existante n'est modifiée.
// Justification : Docs/JUSTIFICATION_SCHEMA_0.10_REPERTOIRE.md.

struct Song: Identifiable, Equatable {
    let id: Int
    let title: String
    let performer: String
    let style: String
    let musicalKey: String
    let tempoBPM: Int?
    let durationSeconds: Int
    let notes: String
    let archived: Bool
}

struct SetlistItem: Identifiable, Equatable {
    let id: Int
    let songID: Int
    let position: Int
    let title: String
    let performer: String
    let musicalKey: String
    let durationSeconds: Int
    let note: String
}

/// Durée en secondes -> « m:ss » (ou « h:mm:ss » au-delà d'une heure).
func formattedSongDuration(_ seconds: Int) -> String {
    let total = max(0, seconds)
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

/// Saisie de durée : « 4:30 », « 4.30 », « 270 » (secondes si > 59 sans séparateur, sinon minutes), « 1:02:30 ».
/// Vide -> 0. Invalide -> nil.
func parsedSongDuration(_ raw: String) -> Int? {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ".", with: ":")
    if value.isEmpty { return 0 }
    let parts = value.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isNumber } }) else { return nil }
    let numbers = parts.compactMap { Int($0) }
    guard numbers.count == parts.count else { return nil }
    switch numbers.count {
    case 1:
        return numbers[0] <= 59 ? numbers[0] * 60 : numbers[0]
    case 2:
        guard numbers[1] < 60 else { return nil }
        return numbers[0] * 60 + numbers[1]
    case 3:
        guard numbers[1] < 60, numbers[2] < 60 else { return nil }
        return numbers[0] * 3600 + numbers[1] * 60 + numbers[2]
    default:
        return nil
    }
}

extension Database {
    func migrateRepertoire() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS songs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL,
                performer TEXT NOT NULL DEFAULT '',
                style TEXT NOT NULL DEFAULT '',
                musical_key TEXT NOT NULL DEFAULT '',
                tempo_bpm INTEGER,
                duration_seconds INTEGER NOT NULL DEFAULT 0,
                notes TEXT NOT NULL DEFAULT '',
                archived INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            );
            CREATE INDEX IF NOT EXISTS idx_songs_title ON songs(title COLLATE NOCASE);
            CREATE TABLE IF NOT EXISTS event_setlist (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                event_id INTEGER NOT NULL REFERENCES events(id) ON DELETE CASCADE,
                song_id INTEGER NOT NULL REFERENCES songs(id),
                position INTEGER NOT NULL,
                note TEXT NOT NULL DEFAULT ''
            );
            CREATE INDEX IF NOT EXISTS idx_event_setlist_event ON event_setlist(event_id, position);
            CREATE INDEX IF NOT EXISTS idx_event_setlist_song ON event_setlist(song_id);
            """)
    }

    // MARK: Morceaux

    private func validateSong(title: String, tempoBPM: Int?, durationSeconds: Int) throws -> String {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw dbError("Le titre du morceau est obligatoire.") }
        guard durationSeconds >= 0 else { throw dbError("La durée du morceau ne peut pas être négative.") }
        if let tempo = tempoBPM, !(20...300).contains(tempo) {
            throw dbError("Le tempo doit être compris entre 20 et 300 BPM.")
        }
        return cleaned
    }

    func songs(search: String = "", style: String = "", includeArchived: Bool = false) throws -> [Song] {
        var sql = """
            SELECT id, title, performer, style, musical_key, tempo_bpm, duration_seconds, notes, archived
            FROM songs WHERE 1 = 1
            """
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let styleFilter = style.trimmingCharacters(in: .whitespacesAndNewlines)
        if !includeArchived { sql += " AND archived = 0" }
        if !query.isEmpty {
            sql += " AND (title LIKE ? OR performer LIKE ? OR style LIKE ? OR musical_key LIKE ? OR notes LIKE ?)"
        }
        if !styleFilter.isEmpty { sql += " AND style = ? COLLATE NOCASE" }
        sql += " ORDER BY archived, title COLLATE NOCASE"
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        var index: Int32 = 1
        if !query.isEmpty {
            let pattern = "%\(query)%"
            for _ in 0..<5 { bind(pattern, to: index, in: statement); index += 1 }
        }
        if !styleFilter.isEmpty { bind(styleFilter, to: index, in: statement) }
        var result: [Song] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(Song(
                id: Int(sqlite3_column_int(statement, 0)),
                title: string(statement, 1),
                performer: string(statement, 2),
                style: string(statement, 3),
                musicalKey: string(statement, 4),
                tempoBPM: sqlite3_column_type(statement, 5) == SQLITE_NULL ? nil : Int(sqlite3_column_int(statement, 5)),
                durationSeconds: Int(sqlite3_column_int(statement, 6)),
                notes: string(statement, 7),
                archived: sqlite3_column_int(statement, 8) != 0))
        }
        return result
    }

    /// Styles déjà utilisés dans le répertoire (pour le filtre).
    func songStyles() throws -> [String] {
        let statement = try prepare("SELECT DISTINCT style FROM songs WHERE trim(style) != '' ORDER BY style COLLATE NOCASE")
        defer { sqlite3_finalize(statement) }
        var result: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW { result.append(string(statement, 0)) }
        return result
    }

    @discardableResult
    func addSong(title: String, performer: String, style: String, musicalKey: String,
                 tempoBPM: Int?, durationSeconds: Int, notes: String) throws -> Int {
        let cleaned = try validateSong(title: title, tempoBPM: tempoBPM, durationSeconds: durationSeconds)
        let statement = try prepare("""
            INSERT INTO songs(title, performer, style, musical_key, tempo_bpm, duration_seconds, notes)
            VALUES(?,?,?,?,?,?,?)
            """)
        defer { sqlite3_finalize(statement) }
        bind(cleaned, to: 1, in: statement)
        bind(performer.trimmingCharacters(in: .whitespacesAndNewlines), to: 2, in: statement)
        bind(style.trimmingCharacters(in: .whitespacesAndNewlines), to: 3, in: statement)
        bind(musicalKey.trimmingCharacters(in: .whitespacesAndNewlines), to: 4, in: statement)
        if let tempo = tempoBPM { sqlite3_bind_int(statement, 5, Int32(tempo)) } else { sqlite3_bind_null(statement, 5) }
        sqlite3_bind_int(statement, 6, Int32(durationSeconds))
        bind(notes, to: 7, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout du morceau impossible.") }
        return Int(sqlite3_last_insert_rowid(db))
    }

    func updateSong(id: Int, title: String, performer: String, style: String, musicalKey: String,
                    tempoBPM: Int?, durationSeconds: Int, notes: String) throws {
        let cleaned = try validateSong(title: title, tempoBPM: tempoBPM, durationSeconds: durationSeconds)
        let statement = try prepare("""
            UPDATE songs SET title = ?, performer = ?, style = ?, musical_key = ?, tempo_bpm = ?,
                duration_seconds = ?, notes = ? WHERE id = ?
            """)
        defer { sqlite3_finalize(statement) }
        bind(cleaned, to: 1, in: statement)
        bind(performer.trimmingCharacters(in: .whitespacesAndNewlines), to: 2, in: statement)
        bind(style.trimmingCharacters(in: .whitespacesAndNewlines), to: 3, in: statement)
        bind(musicalKey.trimmingCharacters(in: .whitespacesAndNewlines), to: 4, in: statement)
        if let tempo = tempoBPM { sqlite3_bind_int(statement, 5, Int32(tempo)) } else { sqlite3_bind_null(statement, 5) }
        sqlite3_bind_int(statement, 6, Int32(durationSeconds))
        bind(notes, to: 7, in: statement)
        sqlite3_bind_int(statement, 8, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Modification du morceau impossible.") }
        guard sqlite3_changes(db) == 1 else { throw dbError("Morceau introuvable.") }
    }

    func setSongArchived(id: Int, archived: Bool) throws {
        let statement = try prepare("UPDATE songs SET archived = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, archived ? 1 : 0)
        sqlite3_bind_int(statement, 2, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) == 1 else {
            throw dbError("Archivage du morceau impossible.")
        }
    }

    /// Nombre de programmes (prestations) où figure le morceau.
    func songUsageCount(id: Int) throws -> Int {
        let statement = try prepare("SELECT COUNT(DISTINCT event_id) FROM event_setlist WHERE song_id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(id))
        guard sqlite3_step(statement) == SQLITE_ROW else { throw dbError("Lecture des programmes impossible.") }
        return Int(sqlite3_column_int(statement, 0))
    }

    /// Suppression définitive, refusée si le morceau figure dans un programme : les programmes passés restent intacts.
    func deleteSong(id: Int) throws {
        let usage = try songUsageCount(id: id)
        guard usage == 0 else {
            throw dbError("Ce morceau figure dans le programme de \(usage) prestation(s) : il ne peut pas être supprimé. Archivez-le pour le masquer du répertoire.")
        }
        let statement = try prepare("DELETE FROM songs WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Suppression du morceau impossible.") }
        guard sqlite3_changes(db) == 1 else { throw dbError("Morceau introuvable.") }
    }

    // MARK: Programme d'une prestation

    func setlist(eventID: Int) throws -> [SetlistItem] {
        let statement = try prepare("""
            SELECT es.id, es.song_id, es.position, s.title, s.performer, s.musical_key, s.duration_seconds, es.note
            FROM event_setlist es JOIN songs s ON s.id = es.song_id
            WHERE es.event_id = ? ORDER BY es.position, es.id
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [SetlistItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(SetlistItem(
                id: Int(sqlite3_column_int(statement, 0)),
                songID: Int(sqlite3_column_int(statement, 1)),
                position: Int(sqlite3_column_int(statement, 2)),
                title: string(statement, 3),
                performer: string(statement, 4),
                musicalKey: string(statement, 5),
                durationSeconds: Int(sqlite3_column_int(statement, 6)),
                note: string(statement, 7)))
        }
        return result
    }

    func setlistTotalSeconds(eventID: Int) throws -> Int {
        let statement = try prepare("""
            SELECT COALESCE(SUM(s.duration_seconds), 0)
            FROM event_setlist es JOIN songs s ON s.id = es.song_id WHERE es.event_id = ?
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        guard sqlite3_step(statement) == SQLITE_ROW else { throw dbError("Calcul de la durée du programme impossible.") }
        return Int(sqlite3_column_int(statement, 0))
    }

    @discardableResult
    func addToSetlist(eventID: Int, songID: Int, note: String = "") throws -> Int {
        let check = try prepare("SELECT archived FROM songs WHERE id = ?")
        sqlite3_bind_int(check, 1, Int32(songID))
        guard sqlite3_step(check) == SQLITE_ROW else {
            sqlite3_finalize(check)
            throw dbError("Morceau introuvable.")
        }
        let archived = sqlite3_column_int(check, 0) != 0
        sqlite3_finalize(check)
        guard !archived else { throw dbError("Ce morceau est archivé : désarchivez-le pour l'ajouter au programme.") }

        let statement = try prepare("""
            INSERT INTO event_setlist(event_id, song_id, position, note)
            VALUES(?, ?, (SELECT COALESCE(MAX(position), 0) + 1 FROM event_setlist WHERE event_id = ?), ?)
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        sqlite3_bind_int(statement, 2, Int32(songID))
        sqlite3_bind_int(statement, 3, Int32(eventID))
        bind(note.trimmingCharacters(in: .whitespacesAndNewlines), to: 4, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout au programme impossible.") }
        return Int(sqlite3_last_insert_rowid(db))
    }

    func updateSetlistNote(itemID: Int, note: String) throws {
        let statement = try prepare("UPDATE event_setlist SET note = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(note.trimmingCharacters(in: .whitespacesAndNewlines), to: 1, in: statement)
        sqlite3_bind_int(statement, 2, Int32(itemID))
        guard sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) == 1 else {
            throw dbError("Modification de la note impossible.")
        }
    }

    /// Réécrit les positions 1…n dans l'ordre donné (transaction).
    private func writeSetlistOrder(_ itemIDs: [Int]) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            for (offset, itemID) in itemIDs.enumerated() {
                let statement = try prepare("UPDATE event_setlist SET position = ? WHERE id = ?")
                sqlite3_bind_int(statement, 1, Int32(offset + 1))
                sqlite3_bind_int(statement, 2, Int32(itemID))
                let result = sqlite3_step(statement)
                sqlite3_finalize(statement)
                guard result == SQLITE_DONE else { throw dbError("Réorganisation du programme impossible.") }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func removeFromSetlist(itemID: Int, eventID: Int) throws {
        let statement = try prepare("DELETE FROM event_setlist WHERE id = ? AND event_id = ?")
        sqlite3_bind_int(statement, 1, Int32(itemID))
        sqlite3_bind_int(statement, 2, Int32(eventID))
        let result = sqlite3_step(statement)
        sqlite3_finalize(statement)
        guard result == SQLITE_DONE, sqlite3_changes(db) == 1 else { throw dbError("Retrait du programme impossible.") }
        try writeSetlistOrder(try setlist(eventID: eventID).map { $0.id })
    }

    /// Déplace un élément d'un cran (offset -1 = monter, +1 = descendre).
    func moveSetlistItem(itemID: Int, eventID: Int, offset: Int) throws {
        var ids = try setlist(eventID: eventID).map { $0.id }
        guard let index = ids.firstIndex(of: itemID) else { throw dbError("Élément du programme introuvable.") }
        let target = index + offset
        guard target >= 0, target < ids.count else { return }
        ids.swapAt(index, target)
        try writeSetlistOrder(ids)
    }
}
