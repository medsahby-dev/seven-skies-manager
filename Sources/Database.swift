import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class Database {
    static let shared = Database()
    // Accessibles aux extensions des modules (Database+*.swift) ; la connexion ne se modifie que dans ce fichier.
    private(set) var db: OpaquePointer?
    private init() {}

    /// Variable d'environnement permettant d'ouvrir une base de test.
    /// Absente ou vide : l'emplacement habituel est utilisé, sans aucun changement.
    static let testDatabaseEnvironmentKey = "SEVEN_SKIES_DB_PATH"

    /// Chemin de la base ouverte (renseigné après initialize()).
    private(set) var databasePath: String = ""
    /// Vrai lorsque la base ouverte n'est pas la base habituelle (mode test).
    private(set) var isUsingCustomDatabasePath = false

    func initialize() throws {
        let fm = FileManager.default
        let url: URL
        let customPath = ProcessInfo.processInfo.environment[Self.testDatabaseEnvironmentKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !customPath.isEmpty {
            // Mode test : base désignée explicitement, la base habituelle n'est pas ouverte.
            url = URL(fileURLWithPath: (customPath as NSString).expandingTildeInPath)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            isUsingCustomDatabasePath = true
        } else {
            let support = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                     appropriateFor: nil, create: true)
            let folder = support.appendingPathComponent("SevenSkiesManager", isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            url = folder.appendingPathComponent("seven-skies.sqlite")
        }
        databasePath = url.path
        guard sqlite3_open(url.path, &db) == SQLITE_OK else {
            throw dbError("Impossible d'ouvrir la base SQLite.")
        }
        // Attente courte si le fichier est momentanément verrouillé, au lieu d'une erreur immédiate.
        sqlite3_busy_timeout(db, 3000)
        // Sauvegarde automatique (au plus une par jour), faite AVANT toute migration.
        // Une erreur de sauvegarde n'empêche jamais le démarrage.
        performAutomaticBackupIfNeeded()
        let sql = """
        PRAGMA foreign_keys = ON;
        CREATE TABLE IF NOT EXISTS artists (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL, role TEXT DEFAULT '', phone TEXT DEFAULT '',
            cachet REAL DEFAULT 0, created_at TEXT DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS clients (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL, phone TEXT DEFAULT '', email TEXT DEFAULT '',
            notes TEXT DEFAULT '', created_at TEXT DEFAULT CURRENT_TIMESTAMP
        );
        CREATE TABLE IF NOT EXISTS events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL, event_date TEXT NOT NULL, venue TEXT DEFAULT '',
            client_id INTEGER, total_amount REAL DEFAULT 0, deposit REAL DEFAULT 0,
            status TEXT DEFAULT 'pending',
            FOREIGN KEY(client_id) REFERENCES clients(id)
        );
        CREATE TABLE IF NOT EXISTS event_expenses (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id INTEGER NOT NULL,
            category TEXT NOT NULL,
            description TEXT NOT NULL,
            supplier TEXT DEFAULT '',
            amount REAL NOT NULL DEFAULT 0,
            payment_status TEXT NOT NULL DEFAULT 'pending',
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE
        );
        CREATE TABLE IF NOT EXISTS staff_members (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            role TEXT DEFAULT '',
            staff_type TEXT NOT NULL DEFAULT 'occasional',
            phone TEXT DEFAULT '',
            default_fee REAL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS event_staff (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id INTEGER NOT NULL,
            staff_member_id INTEGER,
            staff_name TEXT NOT NULL,
            role TEXT DEFAULT '',
            staff_type TEXT NOT NULL,
            agreed_fee REAL NOT NULL DEFAULT 0,
            payment_status TEXT NOT NULL DEFAULT 'pending',
            paid_amount REAL NOT NULL DEFAULT 0,
            FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE,
            FOREIGN KEY(staff_member_id) REFERENCES staff_members(id)
        );
        CREATE TABLE IF NOT EXISTS staff_payments (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_staff_id INTEGER NOT NULL,
            amount REAL NOT NULL CHECK(amount > 0),
            note TEXT NOT NULL DEFAULT '',
            paid_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(event_staff_id) REFERENCES event_staff(id) ON DELETE CASCADE
        );
        CREATE TABLE IF NOT EXISTS suppliers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            phone TEXT DEFAULT '',
            notes TEXT DEFAULT ''
        );
        CREATE TABLE IF NOT EXISTS equipment_rentals (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id INTEGER NOT NULL,
            supplier_id INTEGER,
            supplier_name TEXT NOT NULL,
            equipment_description TEXT NOT NULL,
            rental_amount REAL NOT NULL DEFAULT 0,
            delivery_amount REAL NOT NULL DEFAULT 0,
            installation_amount REAL NOT NULL DEFAULT 0,
            payment_status TEXT NOT NULL DEFAULT 'pending',
            FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE,
            FOREIGN KEY(supplier_id) REFERENCES suppliers(id)
        );
        CREATE TABLE IF NOT EXISTS artist_fees (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id INTEGER NOT NULL,
            artist_id INTEGER NOT NULL,
            artist_name TEXT NOT NULL,
            default_fee REAL NOT NULL DEFAULT 0,
            agreed_fee REAL NOT NULL DEFAULT 0,
            payment_status TEXT NOT NULL DEFAULT 'pending',
            FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE,
            FOREIGN KEY(artist_id) REFERENCES artists(id)
        );
        CREATE TABLE IF NOT EXISTS artist_fee_changes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            artist_fee_id INTEGER NOT NULL,
            old_fee REAL NOT NULL,
            new_fee REAL NOT NULL,
            note TEXT DEFAULT '',
            created_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(artist_fee_id) REFERENCES artist_fees(id) ON DELETE CASCADE
        );
        CREATE TABLE IF NOT EXISTS artist_payments (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            artist_fee_id INTEGER NOT NULL,
            amount REAL NOT NULL,
            note TEXT DEFAULT '',
            paid_at TEXT DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(artist_fee_id) REFERENCES artist_fees(id) ON DELETE CASCADE
        );
        CREATE TABLE IF NOT EXISTS event_refunds (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_id INTEGER NOT NULL,
            amount REAL NOT NULL CHECK(amount > 0),
            note TEXT NOT NULL DEFAULT '',
            refund_date TEXT NOT NULL,
            created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE
        );
        CREATE INDEX IF NOT EXISTS idx_event_refunds_event_id
            ON event_refunds(event_id);
        """
        try execute(sql)
        // Migration additive : conserve les anciennes lignes et ajoute le suivi des paiements.
        let columns = try prepare("PRAGMA table_info(artist_fees)")
        var hasPaidAmount = false
        while sqlite3_step(columns) == SQLITE_ROW {
            if string(columns, 1) == "paid_amount" { hasPaidAmount = true }
        }
        sqlite3_finalize(columns)
        if !hasPaidAmount {
            try execute("ALTER TABLE artist_fees ADD COLUMN paid_amount REAL NOT NULL DEFAULT 0")
        }

        // Migration additive : suivi des versements du staff sans toucher aux anciennes affectations.
        let staffColumns = try prepare("PRAGMA table_info(event_staff)")
        var hasStaffPaidAmount = false
        while sqlite3_step(staffColumns) == SQLITE_ROW {
            if string(staffColumns, 1) == "paid_amount" { hasStaffPaidAmount = true }
        }
        sqlite3_finalize(staffColumns)
        if !hasStaffPaidAmount {
            try execute("ALTER TABLE event_staff ADD COLUMN paid_amount REAL NOT NULL DEFAULT 0")
        }
        try execute("""
            CREATE TABLE IF NOT EXISTS staff_payments (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                event_staff_id INTEGER NOT NULL,
                amount REAL NOT NULL CHECK(amount > 0),
                note TEXT NOT NULL DEFAULT '',
                paid_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                FOREIGN KEY(event_staff_id) REFERENCES event_staff(id) ON DELETE CASCADE
            )
        """)

        // Migration additive pour l'agenda : les anciennes prestations restent intactes.
        let eventColumns = try prepare("PRAGMA table_info(events)")
        var existingEventColumns: Set<String> = []
        while sqlite3_step(eventColumns) == SQLITE_ROW {
            existingEventColumns.insert(string(eventColumns, 1))
        }
        sqlite3_finalize(eventColumns)

        if !existingEventColumns.contains("start_time") {
            try execute("ALTER TABLE events ADD COLUMN start_time TEXT NOT NULL DEFAULT ''")
        }
        if !existingEventColumns.contains("end_time") {
            try execute("ALTER TABLE events ADD COLUMN end_time TEXT NOT NULL DEFAULT ''")
        }
        if !existingEventColumns.contains("venue_address") {
            try execute("ALTER TABLE events ADD COLUMN venue_address TEXT NOT NULL DEFAULT ''")
        }

        // Migration additive 0.9.2 : corrections tracées des versements (voir Docs/JUSTIFICATION_SCHEMA_0.9.2.md).
        // Nouvelle table uniquement : aucune table existante n'est modifiée, aucune ligne n'est supprimée.
        try execute("""
            CREATE TABLE IF NOT EXISTS remuneration_corrections (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                source TEXT NOT NULL CHECK(source IN ('artist','staff')),
                source_id INTEGER NOT NULL,
                amount REAL NOT NULL CHECK(amount <> 0),
                note TEXT NOT NULL,
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            );
            CREATE INDEX IF NOT EXISTS idx_remuneration_corrections_source
                ON remuneration_corrections(source, source_id);
        """)

        // Migrations additives des modules ajoutés en 0.10 (voir Database+Modules.swift).
        try runModuleMigrations()
    }

    func dbError(_ message: String) -> NSError {
        NSError(domain: "SevenSkiesDatabase", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }

    func execute(_ sql: String) throws {
        var error: UnsafeMutablePointer<Int8>?
        guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.map { String(cString: $0) } ?? "Erreur SQLite"
            sqlite3_free(error)
            throw dbError(message)
        }
    }

    func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement = statement else { throw dbError("Préparation SQL impossible.") }
        return statement
    }

    func addArtist(name: String, role: String, phone: String, fee: Double) throws {
        let statement = try prepare("INSERT INTO artists(name, role, phone, cachet) VALUES(?,?,?,?)")
        defer { sqlite3_finalize(statement) }
        bind(name, to: 1, in: statement)
        bind(role, to: 2, in: statement)
        bind(phone, to: 3, in: statement)
        sqlite3_bind_double(statement, 4, fee)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout de l'artiste impossible.") }
    }

    func addClient(name: String, phone: String, email: String, notes: String) throws {
        let statement = try prepare("INSERT INTO clients(name, phone, email, notes) VALUES(?,?,?,?)")
        defer { sqlite3_finalize(statement) }
        bind(name, to: 1, in: statement)
        bind(phone, to: 2, in: statement)
        bind(email, to: 3, in: statement)
        bind(notes, to: 4, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout du client impossible.") }
    }

    func addOrFindClient(name: String) throws -> Int {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { throw dbError("Le nom du client est obligatoire.") }

        let lookup = try prepare("SELECT id FROM clients WHERE lower(trim(name)) = lower(trim(?)) LIMIT 1")
        defer { sqlite3_finalize(lookup) }
        bind(cleanedName, to: 1, in: lookup)
        if sqlite3_step(lookup) == SQLITE_ROW {
            return Int(sqlite3_column_int(lookup, 0))
        }

        let insert = try prepare("INSERT INTO clients(name, phone, email, notes) VALUES(?, '', '', '')")
        defer { sqlite3_finalize(insert) }
        bind(cleanedName, to: 1, in: insert)
        guard sqlite3_step(insert) == SQLITE_DONE else {
            throw dbError("Ajout du nouveau client impossible.")
        }
        return Int(sqlite3_last_insert_rowid(db))
    }

    func artists() throws -> [Artist] {
        let statement = try prepare("SELECT id, name, role, phone, cachet FROM artists ORDER BY name")
        defer { sqlite3_finalize(statement) }
        var result: [Artist] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(Artist(
                id: Int(sqlite3_column_int(statement, 0)),
                name: string(statement, 1), role: string(statement, 2),
                phone: string(statement, 3), fee: sqlite3_column_double(statement, 4)
            ))
        }
        return result
    }

    func clients() throws -> [Client] {
        let statement = try prepare("SELECT id, name, phone, email, notes FROM clients ORDER BY name COLLATE NOCASE")
        defer { sqlite3_finalize(statement) }
        var result: [Client] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(Client(
                id: Int(sqlite3_column_int(statement, 0)),
                name: string(statement, 1), phone: string(statement, 2),
                email: string(statement, 3), notes: string(statement, 4)
            ))
        }
        return result
    }

    func addEvent(title: String, eventDate: String, venue: String,
                  startTime: String, endTime: String, venueAddress: String,
                  clientID: Int?, totalAmount: Double, deposit: Double, status: String) throws {
        try LicenseManager.ensureCanCreateEvent() // version démo : seule la création de prestations peut être limitée
        // Transaction : la prestation et l'encaissement de son acompte sont enregistrés ensemble ou pas du tout.
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let statement = try prepare("""
                INSERT INTO events(title, event_date, venue, start_time, end_time, venue_address,
                                   client_id, total_amount, deposit, status)
                VALUES(?,?,?,?,?,?,?,?,?,?)
                """)
            bind(title, to: 1, in: statement)
            bind(eventDate, to: 2, in: statement)
            bind(venue, to: 3, in: statement)
            bind(startTime, to: 4, in: statement)
            bind(endTime, to: 5, in: statement)
            bind(venueAddress, to: 6, in: statement)
            if let clientID = clientID { sqlite3_bind_int(statement, 7, Int32(clientID)) }
            else { sqlite3_bind_null(statement, 7) }
            sqlite3_bind_double(statement, 8, totalAmount)
            sqlite3_bind_double(statement, 9, deposit)
            bind(status, to: 10, in: statement)
            let result = sqlite3_step(statement)
            sqlite3_finalize(statement)
            guard result == SQLITE_DONE else { throw dbError("Création de la prestation impossible.") }
            // L'acompte saisi à la création devient le premier encaissement de l'échéancier.
            if deposit.isFinite && deposit > moneyEpsilon {
                let eventID = Int(sqlite3_last_insert_rowid(db))
                try insertClientPaymentRow(eventID: eventID, amount: deposit, method: "",
                                           note: "Acompte à la réservation", paidOn: Database.isoDayKey(Date()))
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func updateEvent(id: Int, title: String, eventDate: String, venue: String,
                     startTime: String, endTime: String, venueAddress: String,
                     clientID: Int?, totalAmount: Double, deposit: Double, status: String) throws {
        // Une prestation qui a déjà fait l'objet d'un remboursement reste annulée et garde son acompte :
        // sinon l'acompte conservé et le total des remboursements ne concorderaient plus.
        if try eventRefundTotal(eventID: id) > 0.0001 {
            let current = try prepare("SELECT deposit, status FROM events WHERE id = ?")
            sqlite3_bind_int(current, 1, Int32(id))
            guard sqlite3_step(current) == SQLITE_ROW else {
                sqlite3_finalize(current)
                throw dbError("Prestation introuvable.")
            }
            let currentDeposit = sqlite3_column_double(current, 0)
            sqlite3_finalize(current)
            guard status == "cancelled" else {
                throw dbError("Cette prestation a déjà fait l'objet d'un remboursement : elle doit rester annulée.")
            }
            guard abs(deposit - currentDeposit) < 0.0001 else {
                throw dbError(String(format: "Cette prestation a déjà fait l'objet d'un remboursement : l'acompte (%.3f DT) ne peut plus être modifié ici.", currentDeposit))
            }
        }
        // Avec un échéancier (encaissements ou échéances), l'acompte n'est modifiable que par les encaissements.
        if try hasClientSchedule(eventID: id) {
            let current = try prepare("SELECT deposit FROM events WHERE id = ?")
            sqlite3_bind_int(current, 1, Int32(id))
            guard sqlite3_step(current) == SQLITE_ROW else {
                sqlite3_finalize(current)
                throw dbError("Prestation introuvable.")
            }
            let currentDeposit = sqlite3_column_double(current, 0)
            sqlite3_finalize(current)
            guard abs(deposit - currentDeposit) < 0.0001 else {
                throw dbError("L'acompte est géré par l'échéancier : utilisez Encaissements.")
            }
        }
        for assignedArtist in try eventArtistFees(eventID: id) {
            try validateArtistSchedule(eventID: id, artistID: assignedArtist.artistID,
                                       artistName: assignedArtist.artistName,
                                       dateOverride: eventDate, startOverride: startTime, endOverride: endTime)
        }
        let statement = try prepare("""
            UPDATE events SET title = ?, event_date = ?, venue = ?, start_time = ?,
                end_time = ?, venue_address = ?, client_id = ?, total_amount = ?, deposit = ?, status = ?
            WHERE id = ?
            """)
        defer { sqlite3_finalize(statement) }
        bind(title, to: 1, in: statement)
        bind(eventDate, to: 2, in: statement)
        bind(venue, to: 3, in: statement)
        bind(startTime, to: 4, in: statement)
        bind(endTime, to: 5, in: statement)
        bind(venueAddress, to: 6, in: statement)
        if let clientID = clientID { sqlite3_bind_int(statement, 7, Int32(clientID)) }
        else { sqlite3_bind_null(statement, 7) }
        sqlite3_bind_double(statement, 8, totalAmount)
        sqlite3_bind_double(statement, 9, deposit)
        bind(status, to: 10, in: statement)
        sqlite3_bind_int(statement, 11, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw dbError("Modification de la prestation impossible.")
        }
    }

    func eventRefunds(eventID: Int) throws -> [EventRefund] {
        let statement = try prepare("""
            SELECT id, event_id, amount, note, refund_date, created_at
            FROM event_refunds
            WHERE event_id = ?
            ORDER BY refund_date DESC, id DESC
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [EventRefund] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(EventRefund(
                id: Int(sqlite3_column_int(statement, 0)),
                eventID: Int(sqlite3_column_int(statement, 1)),
                amount: sqlite3_column_double(statement, 2),
                note: string(statement, 3),
                refundDate: string(statement, 4),
                createdAt: string(statement, 5)
            ))
        }
        return result
    }

    func totalRefunds() throws -> Double {
        let statement = try prepare("SELECT COALESCE(SUM(amount), 0) FROM event_refunds")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw dbError("Calcul du total des remboursements impossible.")
        }
        return sqlite3_column_double(statement, 0)
    }

    func eventRefundTotal(eventID: Int) throws -> Double {
        let statement = try prepare("SELECT COALESCE(SUM(amount), 0) FROM event_refunds WHERE event_id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw dbError("Calcul des remboursements de la prestation impossible.")
        }
        return sqlite3_column_double(statement, 0)
    }

    func addEventRefund(eventID: Int, amount: Double, note: String) throws {
        let cleanedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard amount.isFinite, amount > 0 else {
            throw dbError("Le montant du remboursement doit être supérieur à zéro.")
        }

        try execute("BEGIN IMMEDIATE")
        do {
            let lookup = try prepare("SELECT deposit, status FROM events WHERE id = ?")
            sqlite3_bind_int(lookup, 1, Int32(eventID))
            guard sqlite3_step(lookup) == SQLITE_ROW else {
                sqlite3_finalize(lookup)
                throw dbError("Prestation introuvable.")
            }
            let available = sqlite3_column_double(lookup, 0)
            let status = string(lookup, 1)
            sqlite3_finalize(lookup)

            guard status == "cancelled" else {
                throw dbError("Un remboursement ne peut être enregistré que pour une prestation annulée.")
            }
            guard amount <= available + 0.0001 else {
                throw dbError(String(format: "Le remboursement dépasse l'acompte disponible de %.3f DT.", available))
            }

            let update = try prepare("UPDATE events SET deposit = MAX(0, deposit - ?) WHERE id = ?")
            sqlite3_bind_double(update, 1, amount)
            sqlite3_bind_int(update, 2, Int32(eventID))
            let updateResult = sqlite3_step(update)
            sqlite3_finalize(update)
            guard updateResult == SQLITE_DONE else {
                throw dbError("Mise à jour de l'acompte impossible.")
            }

            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            let refundDate = formatter.string(from: Date())

            let insert = try prepare("""
                INSERT INTO event_refunds(event_id, amount, note, refund_date)
                VALUES(?,?,?,?)
                """)
            sqlite3_bind_int(insert, 1, Int32(eventID))
            sqlite3_bind_double(insert, 2, amount)
            bind(cleanedNote, to: 3, in: insert)
            bind(refundDate, to: 4, in: insert)
            let insertResult = sqlite3_step(insert)
            sqlite3_finalize(insert)
            guard insertResult == SQLITE_DONE else {
                throw dbError("Enregistrement du remboursement impossible.")
            }

            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func updateEventStatus(id: Int, status: String) throws {
        let statement = try prepare("UPDATE events SET status = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(status, to: 1, in: statement)
        sqlite3_bind_int(statement, 2, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw dbError("Modification du statut impossible.")
        }
    }

    func events() throws -> [MusicEvent] {
        let statement = try prepare("""
            SELECT e.id, e.title, e.event_date, e.venue, e.start_time, e.end_time,
                   e.venue_address, e.client_id, COALESCE(c.name, ''), e.total_amount, e.deposit, e.status
            FROM events e LEFT JOIN clients c ON c.id = e.client_id
            ORDER BY e.event_date DESC, e.id DESC
            """)
        defer { sqlite3_finalize(statement) }
        var result: [MusicEvent] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(MusicEvent(
                id: Int(sqlite3_column_int(statement, 0)),
                title: string(statement, 1),
                eventDate: string(statement, 2),
                venue: string(statement, 3),
                startTime: string(statement, 4),
                endTime: string(statement, 5),
                venueAddress: string(statement, 6),
                artistNames: (try? eventArtistNames(eventID: Int(sqlite3_column_int(statement, 0)))) ?? [],
                clientID: sqlite3_column_type(statement, 7) == SQLITE_NULL ? nil : Int(sqlite3_column_int(statement, 7)),
                clientName: string(statement, 8),
                totalAmount: sqlite3_column_double(statement, 9),
                deposit: sqlite3_column_double(statement, 10),
                status: string(statement, 11)
            ))
        }
        return result
    }

    func clientEvents(clientID: Int) throws -> [MusicEvent] {
        let statement = try prepare("""
            SELECT e.id, e.title, e.event_date, e.venue, e.start_time, e.end_time,
                   e.venue_address, e.client_id, COALESCE(c.name, ''), e.total_amount, e.deposit, e.status
            FROM events e LEFT JOIN clients c ON c.id = e.client_id
            WHERE e.client_id = ?
            ORDER BY e.event_date DESC, e.id DESC
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(clientID))
        var result: [MusicEvent] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let eventID = Int(sqlite3_column_int(statement, 0))
            result.append(MusicEvent(
                id: eventID,
                title: string(statement, 1),
                eventDate: string(statement, 2),
                venue: string(statement, 3),
                startTime: string(statement, 4),
                endTime: string(statement, 5),
                venueAddress: string(statement, 6),
                artistNames: (try? eventArtistNames(eventID: eventID)) ?? [],
                clientID: sqlite3_column_type(statement, 7) == SQLITE_NULL ? nil : Int(sqlite3_column_int(statement, 7)),
                clientName: string(statement, 8),
                totalAmount: sqlite3_column_double(statement, 9),
                deposit: sqlite3_column_double(statement, 10),
                status: string(statement, 11)
            ))
        }
        return result
    }

    func eventArtistNames(eventID: Int) throws -> [String] {
        let statement = try prepare("SELECT artist_name FROM artist_fees WHERE event_id = ? ORDER BY artist_name")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var names: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            names.append(string(statement, 0))
        }
        return names
    }

    func clientChoices() throws -> [(id: Int, name: String)] {
        let statement = try prepare("SELECT id, name FROM clients ORDER BY name COLLATE NOCASE")
        defer { sqlite3_finalize(statement) }
        var result: [(id: Int, name: String)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append((Int(sqlite3_column_int(statement, 0)), string(statement, 1)))
        }
        return result
    }

    func addExpense(eventID: Int, category: String, description: String,
                    supplier: String, amount: Double, paymentStatus: String) throws {
        let statement = try prepare("""
            INSERT INTO event_expenses(event_id, category, description, supplier, amount, payment_status)
            VALUES(?,?,?,?,?,?)
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        bind(category, to: 2, in: statement)
        bind(description, to: 3, in: statement)
        bind(supplier, to: 4, in: statement)
        sqlite3_bind_double(statement, 5, amount)
        bind(paymentStatus, to: 6, in: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout de la charge impossible.") }
    }

    func expenses(eventID: Int) throws -> [EventExpense] {
        let statement = try prepare("""
            SELECT id, category, description, supplier, amount, payment_status
            FROM event_expenses WHERE event_id = ? ORDER BY id DESC
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [EventExpense] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(EventExpense(
                id: Int(sqlite3_column_int(statement, 0)),
                category: string(statement, 1), description: string(statement, 2),
                supplier: string(statement, 3), amount: sqlite3_column_double(statement, 4),
                paymentStatus: string(statement, 5)
            ))
        }
        return result
    }

    func addStaffExpense(eventID: Int, name: String, role: String,
                         staffType: String, fee: Double) throws {
        let statement = try prepare("""
            INSERT INTO event_staff(event_id, staff_name, role, staff_type, agreed_fee)
            VALUES(?,?,?,?,?)
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        bind(name, to: 2, in: statement)
        bind(role, to: 3, in: statement)
        bind(staffType, to: 4, in: statement)
        sqlite3_bind_double(statement, 5, fee)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout du staff impossible.") }
    }

    func remunerationRecords() throws -> [RemunerationRecord] {
        let statement = try prepare("""
            SELECT id, source, source_id, event_title, event_date, person_name, role,
                   agreed_fee, paid_amount
            FROM (
                SELECT af.id AS id, 'artist' AS source, af.id AS source_id,
                       e.title AS event_title, e.event_date AS event_date,
                       af.artist_name AS person_name, 'Artiste / musicien' AS role,
                       af.agreed_fee AS agreed_fee, af.paid_amount AS paid_amount
                FROM artist_fees af JOIN events e ON e.id = af.event_id
                UNION ALL
                SELECT es.id AS id, 'staff' AS source, es.id AS source_id,
                       e.title AS event_title, e.event_date AS event_date,
                       es.staff_name AS person_name,
                       CASE WHEN trim(es.role) != '' THEN es.role ELSE es.staff_type END AS role,
                       es.agreed_fee AS agreed_fee, es.paid_amount AS paid_amount
                FROM event_staff es JOIN events e ON e.id = es.event_id
            )
            ORDER BY event_date DESC, person_name COLLATE NOCASE
        """)
        defer { sqlite3_finalize(statement) }
        var result: [RemunerationRecord] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let source = string(statement, 1)
            let sourceID = Int(sqlite3_column_int(statement, 2))
            result.append(RemunerationRecord(
                id: "\(source)-\(sourceID)",
                source: source,
                sourceID: sourceID,
                eventTitle: string(statement, 3),
                eventDate: string(statement, 4),
                personName: string(statement, 5),
                role: string(statement, 6),
                agreedFee: sqlite3_column_double(statement, 7),
                paidAmount: sqlite3_column_double(statement, 8)
            ))
        }
        return result
    }

    func recordRemunerationBatchPayments(_ items: [RemunerationBatchPayment]) throws {
        guard !items.isEmpty else { throw dbError("Aucun versement à enregistrer.") }
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            for item in items {
                guard item.amount.isFinite, item.amount > 0 else {
                    throw dbError("Chaque montant doit être supérieur à zéro.")
                }
                let table = item.source == "artist" ? "artist_fees" : "event_staff"
                let idColumn = "id"
                let lookup = try prepare("SELECT paid_amount, agreed_fee FROM \(table) WHERE \(idColumn) = ?")
                sqlite3_bind_int(lookup, 1, Int32(item.sourceID))
                guard sqlite3_step(lookup) == SQLITE_ROW else {
                    sqlite3_finalize(lookup)
                    throw dbError("Une rémunération sélectionnée est introuvable.")
                }
                let oldPaid = sqlite3_column_double(lookup, 0)
                let agreed = sqlite3_column_double(lookup, 1)
                sqlite3_finalize(lookup)
                let newPaid = oldPaid + item.amount
                let paymentTable = item.source == "artist" ? "artist_payments" : "staff_payments"
                let foreignKey = item.source == "artist" ? "artist_fee_id" : "event_staff_id"
                let payment = try prepare("INSERT INTO \(paymentTable)(\(foreignKey), amount, note) VALUES(?,?,?)")
                sqlite3_bind_int(payment, 1, Int32(item.sourceID))
                sqlite3_bind_double(payment, 2, item.amount)
                bind(item.note, to: 3, in: payment)
                let paymentResult = sqlite3_step(payment)
                sqlite3_finalize(payment)
                guard paymentResult == SQLITE_DONE else { throw dbError("Impossible d'enregistrer un des versements groupés.") }

                let update = try prepare("UPDATE \(table) SET paid_amount = ?, payment_status = ? WHERE id = ?")
                sqlite3_bind_double(update, 1, newPaid)
                bind(newPaid > agreed + 0.0001 ? "overpaid" : (newPaid >= agreed - 0.0001 ? "paid" : "partial"), to: 2, in: update)
                sqlite3_bind_int(update, 3, Int32(item.sourceID))
                let updateResult = sqlite3_step(update)
                sqlite3_finalize(update)
                guard updateResult == SQLITE_DONE else { throw dbError("Impossible de mettre à jour une rémunération.") }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func remunerationPaymentHistory(source: String, sourceID: Int) throws -> [RemunerationHistoryEntry] {
        let paymentsSQL: String
        if source == "artist" {
            paymentsSQL = "SELECT id, amount, note, paid_at FROM artist_payments WHERE artist_fee_id = ?"
        } else {
            paymentsSQL = "SELECT id, amount, note, paid_at FROM staff_payments WHERE event_staff_id = ?"
        }
        // Les corrections apparaissent dans le même historique, avec un identifiant négatif (aucun doublon d'id).
        let sql = """
            SELECT id, amount, note, paid_at FROM (
                \(paymentsSQL)
                UNION ALL
                SELECT -id AS id, amount, 'Correction : ' || note AS note, created_at AS paid_at
                FROM remuneration_corrections WHERE source = ? AND source_id = ?
            ) ORDER BY paid_at DESC, id DESC
            """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(sourceID))
        bind(source == "artist" ? "artist" : "staff", to: 2, in: statement)
        sqlite3_bind_int(statement, 3, Int32(sourceID))
        var entries: [RemunerationHistoryEntry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            entries.append(RemunerationHistoryEntry(
                id: Int(sqlite3_column_int(statement, 0)),
                amount: sqlite3_column_double(statement, 1),
                note: string(statement, 2),
                paidAt: string(statement, 3)
            ))
        }
        return entries
    }

    func updateStaffPayment(eventStaffID: Int, paymentAmount: Double, note: String) throws {
        guard paymentAmount.isFinite, paymentAmount > 0 else {
            throw dbError("Le montant du versement doit être supérieur à zéro.")
        }
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let lookup = try prepare("SELECT paid_amount, agreed_fee FROM event_staff WHERE id = ?")
            sqlite3_bind_int(lookup, 1, Int32(eventStaffID))
            guard sqlite3_step(lookup) == SQLITE_ROW else {
                sqlite3_finalize(lookup)
                throw dbError("Affectation du membre du staff introuvable.")
            }
            let oldPaid = sqlite3_column_double(lookup, 0)
            let agreed = sqlite3_column_double(lookup, 1)
            sqlite3_finalize(lookup)
            let newPaid = oldPaid + paymentAmount
            let payment = try prepare("INSERT INTO staff_payments(event_staff_id, amount, note) VALUES(?,?,?)")
            sqlite3_bind_int(payment, 1, Int32(eventStaffID))
            sqlite3_bind_double(payment, 2, paymentAmount)
            bind(note, to: 3, in: payment)
            let paymentResult = sqlite3_step(payment)
            sqlite3_finalize(payment)
            guard paymentResult == SQLITE_DONE else { throw dbError("Enregistrement du versement impossible.") }

            let update = try prepare("UPDATE event_staff SET paid_amount = ?, payment_status = ? WHERE id = ?")
            sqlite3_bind_double(update, 1, newPaid)
            bind(newPaid > agreed + 0.0001 ? "overpaid" : (newPaid >= agreed - 0.0001 ? "paid" : "partial"), to: 2, in: update)
            sqlite3_bind_int(update, 3, Int32(eventStaffID))
            let updateResult = sqlite3_step(update)
            sqlite3_finalize(update)
            guard updateResult == SQLITE_DONE else { throw dbError("Mise à jour du paiement impossible.") }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func addRentalExpense(eventID: Int, supplier: String, equipment: String,
                          rental: Double, delivery: Double, installation: Double) throws {
        let statement = try prepare("""
            INSERT INTO equipment_rentals(event_id, supplier_name, equipment_description,
                rental_amount, delivery_amount, installation_amount)
            VALUES(?,?,?,?,?,?)
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        bind(supplier, to: 2, in: statement)
        bind(equipment, to: 3, in: statement)
        sqlite3_bind_double(statement, 4, rental)
        sqlite3_bind_double(statement, 5, delivery)
        sqlite3_bind_double(statement, 6, installation)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Ajout de la location impossible.") }
    }

    private func validateArtistSchedule(eventID: Int, artistID: Int, artistName: String,
                                        dateOverride: String? = nil, startOverride: String? = nil,
                                        endOverride: String? = nil) throws {
        let current = try prepare("SELECT event_date, start_time, end_time, title FROM events WHERE id = ?")
        sqlite3_bind_int(current, 1, Int32(eventID))
        guard sqlite3_step(current) == SQLITE_ROW else { sqlite3_finalize(current); return }
        let date = dateOverride ?? string(current, 0)
        let start = startOverride ?? string(current, 1)
        let end = endOverride ?? string(current, 2)
        sqlite3_finalize(current)
        guard let newInterval = Self.eventInterval(date: date, start: start, end: end) else { return }

        let other = try prepare("""
            SELECT e.id, e.event_date, e.start_time, e.end_time, e.title
            FROM artist_fees af JOIN events e ON e.id = af.event_id
            WHERE af.artist_id = ? AND e.id != ? AND e.status != 'cancelled'
            """)
        defer { sqlite3_finalize(other) }
        sqlite3_bind_int(other, 1, Int32(artistID))
        sqlite3_bind_int(other, 2, Int32(eventID))
        while sqlite3_step(other) == SQLITE_ROW {
            guard let interval = Self.eventInterval(date: string(other, 1), start: string(other, 2), end: string(other, 3)) else { continue }
            if newInterval.start < interval.end && interval.start < newInterval.end {
                let otherTitle = string(other, 4)
                throw NSError(domain: "SevenSkiesSchedule", code: 409,
                    userInfo: [NSLocalizedDescriptionKey: "Conflit d'horaire : \(artistName) est déjà affecté(e) à « \(otherTitle) » sur ce créneau. Modifiez les horaires ou la formation."])
            }
        }
    }

    private static func eventInterval(date: String, start: String, end: String) -> (start: Date, end: Date)? {
        guard let normalizedStart = normalizedClockTime(start),
              let normalizedEnd = normalizedClockTime(end),
              !normalizedStart.isEmpty, !normalizedEnd.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        guard let startDate = formatter.date(from: "\(date) \(normalizedStart)"),
              var endDate = formatter.date(from: "\(date) \(normalizedEnd)") else { return nil }
        if endDate <= startDate { endDate = Calendar.current.date(byAdding: .day, value: 1, to: endDate) ?? endDate }
        return (startDate, endDate)
    }

    func addArtistFee(eventID: Int, artistID: Int, artistName: String,
                      defaultFee: Double, agreedFee: Double, paidAmount: Double) throws {
        guard agreedFee.isFinite, agreedFee >= 0 else {
            throw dbError("Le cachet convenu doit être un montant positif ou nul.")
        }
        guard paidAmount.isFinite, paidAmount >= 0 else {
            throw dbError("Le montant déjà payé doit être un montant positif ou nul.")
        }
        try validateArtistSchedule(eventID: eventID, artistID: artistID, artistName: artistName)
        // Transaction : le cachet et son paiement initial sont enregistrés ensemble ou pas du tout.
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let statement = try prepare("""
                INSERT INTO artist_fees(event_id, artist_id, artist_name, default_fee,
                                        agreed_fee, payment_status, paid_amount)
                VALUES(?,?,?,?,?,?,?)
                """)
            sqlite3_bind_int(statement, 1, Int32(eventID))
            sqlite3_bind_int(statement, 2, Int32(artistID))
            bind(artistName, to: 3, in: statement)
            sqlite3_bind_double(statement, 4, defaultFee)
            sqlite3_bind_double(statement, 5, agreedFee)
            bind(remunerationStatus(paid: paidAmount, agreed: agreedFee), to: 6, in: statement)
            sqlite3_bind_double(statement, 7, paidAmount)
            let insertResult = sqlite3_step(statement)
            sqlite3_finalize(statement)
            guard insertResult == SQLITE_DONE else {
                throw dbError("Affectation de l'artiste impossible.")
            }
            let feeID = Int(sqlite3_last_insert_rowid(db))
            if paidAmount > 0 {
                let payment = try prepare("INSERT INTO artist_payments(artist_fee_id, amount, note) VALUES(?,?,?)")
                sqlite3_bind_int(payment, 1, Int32(feeID))
                sqlite3_bind_double(payment, 2, paidAmount)
                bind("Paiement initial à l'affectation", to: 3, in: payment)
                let paymentResult = sqlite3_step(payment)
                sqlite3_finalize(payment)
                guard paymentResult == SQLITE_DONE else {
                    throw dbError("Historique du paiement initial impossible à enregistrer.")
                }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func eventArtistFees(eventID: Int) throws -> [EventArtistFee] {
        let statement = try prepare("""
            SELECT id, artist_id, artist_name, default_fee, agreed_fee, paid_amount
            FROM artist_fees WHERE event_id = ? ORDER BY artist_name
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [EventArtistFee] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(EventArtistFee(
                id: Int(sqlite3_column_int(statement, 0)),
                artistID: Int(sqlite3_column_int(statement, 1)),
                artistName: string(statement, 2),
                defaultFee: sqlite3_column_double(statement, 3),
                agreedFee: sqlite3_column_double(statement, 4),
                paidAmount: sqlite3_column_double(statement, 5)
            ))
        }
        return result
    }

    func updateArtistFeePayment(id: Int, paymentAmount: Double, note: String = "Versement enregistré") throws {
        guard paymentAmount.isFinite, paymentAmount > 0 else { throw dbError("Le montant du versement doit être supérieur à zéro.") }
        let cleanedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let paymentNote = cleanedNote.isEmpty ? "Versement enregistré" : cleanedNote
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let lookup = try prepare("SELECT paid_amount, agreed_fee FROM artist_fees WHERE id = ?")
            sqlite3_bind_int(lookup, 1, Int32(id))
            let lookupResult = sqlite3_step(lookup)
            guard lookupResult == SQLITE_ROW else {
                sqlite3_finalize(lookup)
                throw dbError("Cachet introuvable.")
            }
            let oldPaid = sqlite3_column_double(lookup, 0)
            let currentAgreed = sqlite3_column_double(lookup, 1)
            sqlite3_finalize(lookup)

            let newPaid = oldPaid + paymentAmount

            let payment = try prepare("INSERT INTO artist_payments(artist_fee_id, amount, note) VALUES(?,?,?)")
            sqlite3_bind_int(payment, 1, Int32(id))
            sqlite3_bind_double(payment, 2, paymentAmount)
            bind(paymentNote, to: 3, in: payment)
            let paymentResult = sqlite3_step(payment)
            sqlite3_finalize(payment)
            guard paymentResult == SQLITE_DONE else { throw dbError("Enregistrement du versement impossible.") }

            let update = try prepare("UPDATE artist_fees SET paid_amount = ?, payment_status = ? WHERE id = ?")
            sqlite3_bind_double(update, 1, newPaid)
            bind(newPaid > currentAgreed + 0.0001 ? "overpaid" : (newPaid >= currentAgreed - 0.0001 ? "paid" : "partial"), to: 2, in: update)
            sqlite3_bind_int(update, 3, Int32(id))
            let updateResult = sqlite3_step(update)
            sqlite3_finalize(update)
            guard updateResult == SQLITE_DONE else { throw dbError("Mise à jour du paiement impossible.") }

            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func updateArtistAgreedFee(id: Int, newFee: Double, note: String) throws {
        guard newFee.isFinite, newFee >= 0 else {
            throw dbError("Le nouveau cachet doit être positif ou nul.")
        }
        guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw dbError("Le motif de modification du cachet est obligatoire.")
        }
        // Transaction : l'historique et le nouveau cachet sont enregistrés ensemble ou pas du tout.
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let lookup = try prepare("SELECT agreed_fee, paid_amount FROM artist_fees WHERE id = ?")
            sqlite3_bind_int(lookup, 1, Int32(id))
            guard sqlite3_step(lookup) == SQLITE_ROW else {
                sqlite3_finalize(lookup)
                throw dbError("Cachet introuvable.")
            }
            let oldFee = sqlite3_column_double(lookup, 0)
            let paid = sqlite3_column_double(lookup, 1)
            sqlite3_finalize(lookup)

            guard abs(newFee - oldFee) > 0.0001 else {
                try execute("COMMIT")
                return
            }
            let history = try prepare("INSERT INTO artist_fee_changes(artist_fee_id, old_fee, new_fee, note) VALUES(?,?,?,?)")
            sqlite3_bind_int(history, 1, Int32(id))
            sqlite3_bind_double(history, 2, oldFee)
            sqlite3_bind_double(history, 3, newFee)
            bind(note, to: 4, in: history)
            let historyResult = sqlite3_step(history)
            sqlite3_finalize(history)
            guard historyResult == SQLITE_DONE else { throw dbError("Historique du cachet impossible à enregistrer.") }

            let update = try prepare("UPDATE artist_fees SET agreed_fee = ?, payment_status = ? WHERE id = ?")
            sqlite3_bind_double(update, 1, newFee)
            bind(paid > newFee + 0.0001 ? "overpaid" : (paid >= newFee - 0.0001 ? "paid" : (paid > 0 ? "partial" : "pending")), to: 2, in: update)
            sqlite3_bind_int(update, 3, Int32(id))
            let updateResult = sqlite3_step(update)
            sqlite3_finalize(update)
            guard updateResult == SQLITE_DONE else { throw dbError("Modification du cachet impossible.") }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func artistFeeHistory(id: Int) throws -> [ArtistFeeHistoryEntry] {
        let statement = try prepare("""
            SELECT id, entry_type, amount, note, created_at FROM (
                SELECT id, 'Paiement' AS entry_type, amount, note, paid_at AS created_at
                FROM artist_payments WHERE artist_fee_id = ?
                UNION ALL
                SELECT id, 'Modification du cachet' AS entry_type, new_fee - old_fee AS amount,
                       note, created_at
                FROM artist_fee_changes WHERE artist_fee_id = ?
                UNION ALL
                SELECT -id AS id, 'Correction' AS entry_type, amount, note, created_at
                FROM remuneration_corrections WHERE source = 'artist' AND source_id = ?
            ) ORDER BY created_at DESC, id DESC
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(id))
        sqlite3_bind_int(statement, 2, Int32(id))
        sqlite3_bind_int(statement, 3, Int32(id))
        var rows: [ArtistFeeHistoryEntry] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(ArtistFeeHistoryEntry(
                id: Int(sqlite3_column_int(statement, 0)),
                entryType: string(statement, 1),
                amount: sqlite3_column_double(statement, 2),
                note: string(statement, 3),
                createdAt: string(statement, 4)
            ))
        }
        return rows
    }

    func artistChoices() throws -> [Artist] { try artists() }

    /// Corrige un versement déjà enregistré, sans rien effacer : la correction (positive ou négative)
    /// est ajoutée à l'historique avec son motif, et le montant payé est recalculé.
    func correctRemunerationPayment(source: String, sourceID: Int, amount: Double, note: String) throws {
        guard source == "artist" || source == "staff" else { throw dbError("Type de rémunération inconnu.") }
        guard amount.isFinite, abs(amount) > 0.0001 else {
            throw dbError("Le montant de la correction doit être différent de zéro.")
        }
        let cleanedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedNote.isEmpty else { throw dbError("Le motif de la correction est obligatoire.") }
        let table = source == "artist" ? "artist_fees" : "event_staff"

        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let lookup = try prepare("SELECT paid_amount, agreed_fee FROM \(table) WHERE id = ?")
            sqlite3_bind_int(lookup, 1, Int32(sourceID))
            guard sqlite3_step(lookup) == SQLITE_ROW else {
                sqlite3_finalize(lookup)
                throw dbError("Rémunération introuvable.")
            }
            let oldPaid = sqlite3_column_double(lookup, 0)
            let agreed = sqlite3_column_double(lookup, 1)
            sqlite3_finalize(lookup)

            let newPaid = oldPaid + amount
            guard newPaid >= -remunerationTolerance else {
                throw dbError(String(format: "Correction impossible : le montant payé deviendrait négatif (déjà payé : %.3f DT).", oldPaid))
            }
            let storedPaid = max(0, newPaid)

            let insert = try prepare("INSERT INTO remuneration_corrections(source, source_id, amount, note) VALUES(?,?,?,?)")
            bind(source, to: 1, in: insert)
            sqlite3_bind_int(insert, 2, Int32(sourceID))
            sqlite3_bind_double(insert, 3, amount)
            bind(cleanedNote, to: 4, in: insert)
            let insertResult = sqlite3_step(insert)
            sqlite3_finalize(insert)
            guard insertResult == SQLITE_DONE else { throw dbError("Enregistrement de la correction impossible.") }

            let update = try prepare("UPDATE \(table) SET paid_amount = ?, payment_status = ? WHERE id = ?")
            sqlite3_bind_double(update, 1, storedPaid)
            bind(remunerationStatus(paid: storedPaid, agreed: agreed), to: 2, in: update)
            sqlite3_bind_int(update, 3, Int32(sourceID))
            let updateResult = sqlite3_step(update)
            sqlite3_finalize(update)
            guard updateResult == SQLITE_DONE else { throw dbError("Mise à jour du montant payé impossible.") }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func eventCostTotals(eventID: Int) -> (expenses: Double, staff: Double, rentals: Double, artists: Double) {
        func scalar(_ sql: String) -> Double {
            guard let statement = try? prepare(sql) else { return 0 }
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_int(statement, 1, Int32(eventID))
            if sqlite3_step(statement) == SQLITE_ROW { return sqlite3_column_double(statement, 0) }
            return 0
        }
        let expenses = scalar("SELECT COALESCE(SUM(amount),0) FROM event_expenses WHERE event_id = ?")
        // Option A : une rémunération coûte le montant convenu, ou le montant versé s'il est supérieur (trop-perçu).
        // Sans trop-perçu, le résultat est identique à l'ancien calcul.
        let staff = scalar("SELECT COALESCE(SUM(MAX(agreed_fee, paid_amount)),0) FROM event_staff WHERE event_id = ?")
        let rentals = scalar("SELECT COALESCE(SUM(rental_amount + delivery_amount + installation_amount),0) FROM equipment_rentals WHERE event_id = ?")
        let artists = scalar("SELECT COALESCE(SUM(MAX(agreed_fee, paid_amount)),0) FROM artist_fees WHERE event_id = ?")
        return (expenses, staff, rentals, artists)
    }

    // MARK: - Sauvegardes

    static let backupFolderName = "Sauvegardes"
    static let automaticBackupPrefix = "seven-skies-"
    static let automaticBackupRetention = 14

    /// Dossier des sauvegardes automatiques : à côté de la base ouverte.
    var backupFolderURL: URL {
        URL(fileURLWithPath: databasePath).deletingLastPathComponent()
            .appendingPathComponent(Self.backupFolderName, isDirectory: true)
    }

    /// Nom d'une sauvegarde automatique : seven-skies-AAAA-MM-JJ_HHmmss.sqlite (le tri alphabétique est chronologique).
    static func isAutomaticBackupName(_ name: String) -> Bool {
        guard name.hasPrefix(automaticBackupPrefix), name.hasSuffix(".sqlite") else { return false }
        let stamp = Array(name.dropFirst(automaticBackupPrefix.count).dropLast(".sqlite".count))
        guard stamp.count == 17 else { return false }
        for (index, character) in stamp.enumerated() {
            switch index {
            case 4, 7: if character != "-" { return false }
            case 10: if character != "_" { return false }
            default: if !character.isASCII || !character.isNumber { return false }
            }
        }
        return true
    }

    /// Vrai si une sauvegarde automatique existe déjà pour ce jour (AAAA-MM-JJ).
    static func hasAutomaticBackup(forDay day: String, in names: [String]) -> Bool {
        names.contains { isAutomaticBackupName($0) && $0.hasPrefix(automaticBackupPrefix + day + "_") }
    }

    /// Sauvegardes automatiques à supprimer pour n'en garder que les `keep` plus récentes.
    /// Seuls les fichiers au format exact des sauvegardes automatiques sont concernés.
    static func automaticBackupsToDelete(_ names: [String], keep: Int) -> [String] {
        let backups = names.filter { isAutomaticBackupName($0) }.sorted()
        guard backups.count > max(0, keep) else { return [] }
        return Array(backups.prefix(backups.count - max(0, keep)))
    }

    /// Copie cohérente de la base ouverte (API de sauvegarde SQLite), même pendant l'utilisation.
    func backupDatabase(to url: URL) throws {
        guard db != nil else { throw dbError("La base n'est pas ouverte.") }
        let target = url.standardizedFileURL
        guard target.path != URL(fileURLWithPath: databasePath).standardizedFileURL.path else {
            throw dbError("La sauvegarde ne peut pas remplacer la base en cours d'utilisation.")
        }
        let fm = FileManager.default
        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Copie écrite d'abord dans un fichier temporaire, puis mise en place : un échec ne laisse jamais de copie partielle.
        let temporary = target.deletingLastPathComponent()
            .appendingPathComponent(".\(target.lastPathComponent).\(UUID().uuidString).tmp")
        var destination: OpaquePointer?
        guard sqlite3_open(temporary.path, &destination) == SQLITE_OK else {
            sqlite3_close(destination)
            try? fm.removeItem(at: temporary)
            throw dbError("Impossible de créer le fichier de sauvegarde.")
        }
        var completed = false
        if let backup = sqlite3_backup_init(destination, "main", db, "main") {
            let stepResult = sqlite3_backup_step(backup, -1)
            let finishResult = sqlite3_backup_finish(backup)
            completed = stepResult == SQLITE_DONE && finishResult == SQLITE_OK
        }
        sqlite3_close(destination)
        guard completed else {
            try? fm.removeItem(at: temporary)
            throw dbError("La sauvegarde de la base n'a pas pu être terminée.")
        }
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: temporary)
        } else {
            try fm.moveItem(at: temporary, to: target)
        }
    }

    private func performAutomaticBackupIfNeeded() {
        let fm = FileManager.default
        // Base neuve (fichier vide) : rien à sauvegarder.
        let size = ((try? fm.attributesOfItem(atPath: databasePath))?[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0 else { return }
        do {
            let folder = backupFolderURL
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone.current
            formatter.dateFormat = "yyyy-MM-dd_HHmmss"
            let stamp = formatter.string(from: Date())
            let existing = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
            guard !Self.hasAutomaticBackup(forDay: String(stamp.prefix(10)), in: existing) else { return }
            try backupDatabase(to: folder.appendingPathComponent(Self.automaticBackupPrefix + stamp + ".sqlite"))
            let updated = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in Self.automaticBackupsToDelete(updated, keep: Self.automaticBackupRetention) {
                try? fm.removeItem(at: folder.appendingPathComponent(name))
            }
        } catch {
            NSLog("Seven Skies Manager : sauvegarde automatique impossible — %@", error.localizedDescription)
        }
    }

    func counts() -> (artists: Int, clients: Int) {
        let a = (try? artists().count) ?? 0
        let c = (try? clients().count) ?? 0
        return (a, c)
    }

    // MARK: Lot 5 — compteurs, lignes de charges, modifications

    func upcomingEventsCount() throws -> Int {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let statement = try prepare("SELECT COUNT(*) FROM events WHERE event_date >= ? AND status != 'cancelled'")
        defer { sqlite3_finalize(statement) }
        bind(formatter.string(from: Date()), to: 1, in: statement)
        guard sqlite3_step(statement) == SQLITE_ROW else { throw dbError("Comptage des prestations impossible.") }
        return Int(sqlite3_column_int(statement, 0))
    }

    func staffAssignments(eventID: Int) throws -> [EventStaffAssignment] {
        let statement = try prepare("""
            SELECT id, staff_name, role, staff_type, agreed_fee, paid_amount
            FROM event_staff WHERE event_id = ? ORDER BY staff_name COLLATE NOCASE
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [EventStaffAssignment] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(EventStaffAssignment(
                id: Int(sqlite3_column_int(statement, 0)),
                name: string(statement, 1), role: string(statement, 2), staffType: string(statement, 3),
                agreedFee: sqlite3_column_double(statement, 4), paidAmount: sqlite3_column_double(statement, 5)))
        }
        return result
    }

    func rentals(eventID: Int) throws -> [EventRental] {
        let statement = try prepare("""
            SELECT id, supplier_name, equipment_description, rental_amount, delivery_amount, installation_amount
            FROM equipment_rentals WHERE event_id = ? ORDER BY id DESC
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [EventRental] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(EventRental(
                id: Int(sqlite3_column_int(statement, 0)),
                supplier: string(statement, 1), equipment: string(statement, 2),
                rentalAmount: sqlite3_column_double(statement, 3),
                deliveryAmount: sqlite3_column_double(statement, 4),
                installationAmount: sqlite3_column_double(statement, 5)))
        }
        return result
    }

    private func deleteRow(sql: String, id: Int, failure: String) throws {
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError(failure) }
        guard sqlite3_changes(db) == 1 else { throw dbError("Ligne introuvable : rien n'a été supprimé.") }
    }

    // Dépenses et locations n'ont aucune ligne dépendante : leur suppression ne touche à rien d'autre.
    func deleteExpense(id: Int) throws {
        try deleteRow(sql: "DELETE FROM event_expenses WHERE id = ?", id: id, failure: "Suppression de la dépense impossible.")
    }

    func deleteRental(id: Int) throws {
        try deleteRow(sql: "DELETE FROM equipment_rentals WHERE id = ?", id: id, failure: "Suppression de la location impossible.")
    }

    // Une affectation du personnel n'est supprimable que si aucun versement n'a été enregistré :
    // les paiements et leur historique ne sont jamais effacés.
    func deleteStaffAssignment(id: Int) throws {
        let check = try prepare("""
            SELECT paid_amount, (SELECT COUNT(*) FROM staff_payments WHERE event_staff_id = event_staff.id)
            FROM event_staff WHERE id = ?
            """)
        sqlite3_bind_int(check, 1, Int32(id))
        guard sqlite3_step(check) == SQLITE_ROW else {
            sqlite3_finalize(check)
            throw dbError("Affectation introuvable.")
        }
        let paid = sqlite3_column_double(check, 0)
        let payments = sqlite3_column_int(check, 1)
        sqlite3_finalize(check)
        guard paid < 0.0001, payments == 0 else {
            throw dbError("Des versements sont enregistrés pour ce membre du personnel : l'affectation ne peut pas être supprimée.")
        }
        try deleteRow(sql: "DELETE FROM event_staff WHERE id = ?", id: id, failure: "Suppression de l'affectation impossible.")
    }

    // Le nom enregistré sur les cachets déjà affectés reste celui de l'époque (historique inchangé).
    func updateArtist(id: Int, name: String, role: String, phone: String, fee: Double) throws {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { throw dbError("Le nom de l'artiste est obligatoire.") }
        guard fee.isFinite, fee >= 0 else { throw dbError("Le cachet habituel doit être positif ou nul.") }
        let statement = try prepare("UPDATE artists SET name = ?, role = ?, phone = ?, cachet = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(cleanedName, to: 1, in: statement)
        bind(role, to: 2, in: statement)
        bind(phone, to: 3, in: statement)
        sqlite3_bind_double(statement, 4, fee)
        sqlite3_bind_int(statement, 5, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Modification de l'artiste impossible.") }
    }

    func updateClient(id: Int, name: String, phone: String, email: String, notes: String) throws {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { throw dbError("Le nom du client est obligatoire.") }
        let statement = try prepare("UPDATE clients SET name = ?, phone = ?, email = ?, notes = ? WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(cleanedName, to: 1, in: statement)
        bind(phone, to: 2, in: statement)
        bind(email, to: 3, in: statement)
        bind(notes, to: 4, in: statement)
        sqlite3_bind_int(statement, 5, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Modification du client impossible.") }
    }

    func bind(_ value: String, to index: Int32, in statement: OpaquePointer) {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, index, (value as NSString).utf8String, -1, transient)
    }

    func string(_ statement: OpaquePointer, _ column: Int32) -> String {
        guard let value = sqlite3_column_text(statement, column) else { return "" }
        return String(cString: value)
    }

    deinit { if db != nil { sqlite3_close(db) } }
}
