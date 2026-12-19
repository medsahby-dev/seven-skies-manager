import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Échéancier client : encaissements datés et échéances prévues d'une prestation.
// `events.deposit` reste la seule source du montant reçu : chaque encaissement l'augmente et chaque annulation
// le diminue, dans la même transaction. Les données existantes ne sont jamais réécrites.

struct ClientPayment: Identifiable {
    let id: Int
    let eventID: Int
    let amount: Double
    let method: String
    let note: String
    let paidOn: String
    let createdAt: String
    let cancelled: Bool
    let cancelReason: String
}

struct ClientInstallment: Identifiable {
    let id: Int
    let eventID: Int
    let dueOn: String
    let amount: Double
    let note: String
}

enum InstallmentStatus: Equatable {
    case paid, partial, upcoming, overdue

    var label: String {
        switch self {
        case .paid: return "Réglée"
        case .partial: return "Partielle"
        case .upcoming: return "À venir"
        case .overdue: return "En retard"
        }
    }
}

struct InstallmentLine: Identifiable {
    let installment: ClientInstallment
    let covered: Double
    let status: InstallmentStatus
    var id: Int { installment.id }
    var remaining: Double { max(0, installment.amount - covered) }
}

enum ClientLedgerKind: Equatable {
    case payment, cancelledPayment, refund, legacyDeposit
}

struct ClientLedgerEntry: Identifiable {
    let id: String
    let kind: ClientLedgerKind
    let date: String
    let amount: Double          // signé : négatif pour un remboursement ; 0 pour un encaissement annulé
    let method: String
    let note: String
    let cancelReason: String
    let paymentID: Int?
    let originalAmount: Double  // montant affiché (barré si annulé)
}

struct InstallmentAlert {
    let eventID: Int
    let eventTitle: String
    let clientName: String
    let dueOn: String
    let remaining: Double
    let daysUntil: Int          // négatif : en retard
}

extension Database {
    static let clientPaymentMethods = ["Espèces", "Virement", "Chèque", "Autre"]

    static func isoDayKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    func migrateClientPayments() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS client_payments (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                event_id INTEGER NOT NULL REFERENCES events(id) ON DELETE CASCADE,
                amount REAL NOT NULL CHECK(amount > 0),
                method TEXT NOT NULL DEFAULT '',
                note TEXT NOT NULL DEFAULT '',
                paid_on TEXT NOT NULL,
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            );
            CREATE INDEX IF NOT EXISTS idx_client_payments_event ON client_payments(event_id);
            CREATE TABLE IF NOT EXISTS client_installments (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                event_id INTEGER NOT NULL REFERENCES events(id) ON DELETE CASCADE,
                due_on TEXT NOT NULL,
                amount REAL NOT NULL CHECK(amount > 0),
                note TEXT NOT NULL DEFAULT ''
            );
            CREATE INDEX IF NOT EXISTS idx_client_installments_event ON client_installments(event_id, due_on);
            """)
        // Colonnes additives d'annulation (traçabilité : un encaissement n'est jamais supprimé).
        let columns = try prepare("PRAGMA table_info(client_payments)")
        var existing: Set<String> = []
        while sqlite3_step(columns) == SQLITE_ROW { existing.insert(string(columns, 1)) }
        sqlite3_finalize(columns)
        if !existing.contains("cancelled") {
            try execute("ALTER TABLE client_payments ADD COLUMN cancelled INTEGER NOT NULL DEFAULT 0")
        }
        if !existing.contains("cancel_reason") {
            try execute("ALTER TABLE client_payments ADD COLUMN cancel_reason TEXT NOT NULL DEFAULT ''")
        }
    }

    /// Insère une ligne d'encaissement sans transaction ni mise à jour de l'acompte (usage interne : addEvent).
    func insertClientPaymentRow(eventID: Int, amount: Double, method: String, note: String, paidOn: String) throws {
        let insert = try prepare("INSERT INTO client_payments(event_id, amount, method, note, paid_on) VALUES(?,?,?,?,?)")
        sqlite3_bind_int(insert, 1, Int32(eventID))
        sqlite3_bind_double(insert, 2, amount)
        bind(method, to: 3, in: insert)
        bind(note, to: 4, in: insert)
        bind(paidOn, to: 5, in: insert)
        let result = sqlite3_step(insert)
        sqlite3_finalize(insert)
        guard result == SQLITE_DONE else { throw dbError("Enregistrement de l'encaissement impossible.") }
    }

    private func eventMoney(_ eventID: Int) throws -> (total: Double, deposit: Double, status: String) {
        let lookup = try prepare("SELECT total_amount, deposit, status FROM events WHERE id = ?")
        defer { sqlite3_finalize(lookup) }
        sqlite3_bind_int(lookup, 1, Int32(eventID))
        guard sqlite3_step(lookup) == SQLITE_ROW else { throw dbError("Prestation introuvable.") }
        return (sqlite3_column_double(lookup, 0), sqlite3_column_double(lookup, 1), string(lookup, 2))
    }

    /// Enregistre un encaissement et augmente l'acompte reçu, en une transaction.
    func recordClientPayment(eventID: Int, amount: Double, method: String, note: String,
                             paidOn: String, allowOverpayment: Bool = false) throws {
        guard amount.isFinite, amount > 0 else { throw dbError("Le montant de l'encaissement doit être supérieur à zéro.") }
        let day = paidOn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidISODate(day) else { throw dbError("Date d'encaissement invalide (format AAAA-MM-JJ).") }
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let money = try eventMoney(eventID)
            guard money.status != "cancelled" else {
                throw dbError("La prestation est annulée : aucun encaissement ne peut être enregistré.")
            }
            let balance = money.total - money.deposit
            if !allowOverpayment && money.total > moneyEpsilon && amount > balance + moneyEpsilon {
                throw dbError(String(format: "Cet encaissement dépasse le solde restant (%.3f DT). Confirmez le trop-perçu pour l'enregistrer.", max(0, balance)))
            }
            try insertClientPaymentRow(eventID: eventID, amount: amount,
                                       method: method.trimmingCharacters(in: .whitespacesAndNewlines),
                                       note: note.trimmingCharacters(in: .whitespacesAndNewlines), paidOn: day)
            let update = try prepare("UPDATE events SET deposit = deposit + ? WHERE id = ?")
            sqlite3_bind_double(update, 1, amount)
            sqlite3_bind_int(update, 2, Int32(eventID))
            let result = sqlite3_step(update)
            sqlite3_finalize(update)
            guard result == SQLITE_DONE else { throw dbError("Mise à jour de l'acompte impossible.") }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Annule un encaissement erroné (motif obligatoire) : la ligne est conservée et marquée, l'acompte diminue.
    func cancelClientPayment(paymentID: Int, reason: String) throws {
        let cleanedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedReason.isEmpty else { throw dbError("Le motif de l'annulation est obligatoire.") }
        try execute("BEGIN IMMEDIATE TRANSACTION")
        do {
            let lookup = try prepare("SELECT event_id, amount, cancelled FROM client_payments WHERE id = ?")
            sqlite3_bind_int(lookup, 1, Int32(paymentID))
            guard sqlite3_step(lookup) == SQLITE_ROW else {
                sqlite3_finalize(lookup)
                throw dbError("Encaissement introuvable.")
            }
            let eventID = Int(sqlite3_column_int(lookup, 0))
            let amount = sqlite3_column_double(lookup, 1)
            let alreadyCancelled = sqlite3_column_int(lookup, 2) != 0
            sqlite3_finalize(lookup)
            guard !alreadyCancelled else { throw dbError("Cet encaissement est déjà annulé.") }
            let money = try eventMoney(eventID)
            guard money.deposit - amount >= -moneyEpsilon else {
                throw dbError(String(format: "Annulation impossible : l'acompte reçu (%.3f DT) deviendrait négatif.", money.deposit))
            }
            let mark = try prepare("UPDATE client_payments SET cancelled = 1, cancel_reason = ? WHERE id = ?")
            bind(cleanedReason, to: 1, in: mark)
            sqlite3_bind_int(mark, 2, Int32(paymentID))
            let markResult = sqlite3_step(mark)
            sqlite3_finalize(mark)
            guard markResult == SQLITE_DONE else { throw dbError("Annulation de l'encaissement impossible.") }
            let update = try prepare("UPDATE events SET deposit = MAX(0, deposit - ?) WHERE id = ?")
            sqlite3_bind_double(update, 1, amount)
            sqlite3_bind_int(update, 2, Int32(eventID))
            let result = sqlite3_step(update)
            sqlite3_finalize(update)
            guard result == SQLITE_DONE else { throw dbError("Mise à jour de l'acompte impossible.") }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func clientPayments(eventID: Int) throws -> [ClientPayment] {
        let statement = try prepare("""
            SELECT id, event_id, amount, method, note, paid_on, created_at, cancelled, cancel_reason
            FROM client_payments WHERE event_id = ? ORDER BY paid_on, id
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [ClientPayment] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(ClientPayment(
                id: Int(sqlite3_column_int(statement, 0)), eventID: Int(sqlite3_column_int(statement, 1)),
                amount: sqlite3_column_double(statement, 2), method: string(statement, 3), note: string(statement, 4),
                paidOn: string(statement, 5), createdAt: string(statement, 6),
                cancelled: sqlite3_column_int(statement, 7) != 0, cancelReason: string(statement, 8)))
        }
        return result
    }

    func clientInstallments(eventID: Int) throws -> [ClientInstallment] {
        let statement = try prepare("""
            SELECT id, event_id, due_on, amount, note FROM client_installments WHERE event_id = ? ORDER BY due_on, id
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        var result: [ClientInstallment] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            result.append(ClientInstallment(
                id: Int(sqlite3_column_int(statement, 0)), eventID: Int(sqlite3_column_int(statement, 1)),
                dueOn: string(statement, 2), amount: sqlite3_column_double(statement, 3), note: string(statement, 4)))
        }
        return result
    }

    func addClientInstallment(eventID: Int, dueOn: String, amount: Double, note: String) throws {
        guard amount.isFinite, amount > 0 else { throw dbError("Le montant de l'échéance doit être supérieur à zéro.") }
        let day = dueOn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidISODate(day) else { throw dbError("Date d'échéance invalide (format AAAA-MM-JJ).") }
        let money = try eventMoney(eventID)
        guard money.status != "cancelled" else { throw dbError("La prestation est annulée : aucune échéance ne peut être ajoutée.") }
        let insert = try prepare("INSERT INTO client_installments(event_id, due_on, amount, note) VALUES(?,?,?,?)")
        defer { sqlite3_finalize(insert) }
        sqlite3_bind_int(insert, 1, Int32(eventID))
        bind(day, to: 2, in: insert)
        sqlite3_bind_double(insert, 3, amount)
        bind(note.trimmingCharacters(in: .whitespacesAndNewlines), to: 4, in: insert)
        guard sqlite3_step(insert) == SQLITE_DONE else { throw dbError("Ajout de l'échéance impossible.") }
    }

    /// Une échéance est un simple plan (aucun argent) : elle peut être retirée.
    func removeClientInstallment(id: Int) throws {
        let statement = try prepare("DELETE FROM client_installments WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(id))
        guard sqlite3_step(statement) == SQLITE_DONE, sqlite3_changes(db) == 1 else {
            throw dbError("Échéance introuvable : rien n'a été retiré.")
        }
    }

    /// Vrai si la prestation a au moins un encaissement ou une échéance (l'acompte est alors géré par l'échéancier).
    func hasClientSchedule(eventID: Int) throws -> Bool {
        let statement = try prepare("""
            SELECT (SELECT COUNT(*) FROM client_payments WHERE event_id = ?) + (SELECT COUNT(*) FROM client_installments WHERE event_id = ?)
            """)
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(eventID))
        sqlite3_bind_int(statement, 2, Int32(eventID))
        guard sqlite3_step(statement) == SQLITE_ROW else { return false }
        return sqlite3_column_int(statement, 0) > 0
    }

    /// Historique des encaissements : encaissements, annulations, remboursements, et acompte antérieur calculé.
    func clientLedger(eventID: Int) throws -> (entries: [ClientLedgerEntry], legacyDeposit: Double) {
        let money = try eventMoney(eventID)
        let payments = try clientPayments(eventID: eventID)
        let refunds = try eventRefunds(eventID: eventID)
        let activePayments = payments.filter { !$0.cancelled }.reduce(0) { $0 + $1.amount }
        let refunded = refunds.reduce(0) { $0 + $1.amount }
        let legacy = money.deposit - (activePayments - refunded)
        var entries: [ClientLedgerEntry] = []
        if legacy > moneyEpsilon {
            entries.append(ClientLedgerEntry(id: "legacy", kind: .legacyDeposit, date: "", amount: legacy, method: "",
                                             note: "Acompte enregistré avant l'échéancier", cancelReason: "",
                                             paymentID: nil, originalAmount: legacy))
        }
        for payment in payments {
            entries.append(ClientLedgerEntry(
                id: "payment-\(payment.id)", kind: payment.cancelled ? .cancelledPayment : .payment, date: payment.paidOn,
                amount: payment.cancelled ? 0 : payment.amount, method: payment.method, note: payment.note,
                cancelReason: payment.cancelReason, paymentID: payment.id, originalAmount: payment.amount))
        }
        for refund in refunds {
            entries.append(ClientLedgerEntry(
                id: "refund-\(refund.id)", kind: .refund, date: refund.refundDate, amount: -refund.amount, method: "",
                note: refund.note.isEmpty ? "Remboursement" : "Remboursement : " + refund.note, cancelReason: "",
                paymentID: nil, originalAmount: refund.amount))
        }
        entries.sort { lhs, rhs in
            if lhs.kind == .legacyDeposit { return rhs.kind != .legacyDeposit }
            if rhs.kind == .legacyDeposit { return false }
            return lhs.date == rhs.date ? lhs.id < rhs.id : lhs.date < rhs.date
        }
        return (entries, max(0, legacy))
    }

    /// Statut des échéances : le montant reçu net est réparti sur les échéances par ordre de date.
    static func installmentLines(_ installments: [ClientInstallment], received: Double, todayKey: String) -> [InstallmentLine] {
        var available = max(0, received)
        return installments.sorted { ($0.dueOn, $0.id) < ($1.dueOn, $1.id) }.map { item in
            let covered = min(item.amount, available)
            available -= covered
            let status: InstallmentStatus
            if covered >= item.amount - moneyEpsilon {
                status = .paid
            } else if item.dueOn < todayKey {
                status = .overdue
            } else if covered > moneyEpsilon {
                status = .partial
            } else {
                status = .upcoming
            }
            return InstallmentLine(installment: item, covered: covered, status: status)
        }
    }

    func installmentLines(eventID: Int, today: Date = Date()) throws -> [InstallmentLine] {
        let money = try eventMoney(eventID)
        return Self.installmentLines(try clientInstallments(eventID: eventID), received: money.deposit,
                                     todayKey: Self.isoDayKey(today))
    }

    /// Échéances non couvertes en retard ou à moins de `withinDays` jours (prestations non annulées).
    func installmentAlerts(today: Date = Date(), withinDays: Int = 7) throws -> [InstallmentAlert] {
        let ids = try prepare("SELECT DISTINCT event_id FROM client_installments")
        var eventIDs: Set<Int> = []
        while sqlite3_step(ids) == SQLITE_ROW { eventIDs.insert(Int(sqlite3_column_int(ids, 0))) }
        sqlite3_finalize(ids)
        guard !eventIDs.isEmpty else { return [] }
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.startOfDay(for: today)
        let todayKey = Self.isoDayKey(start)
        let limitKey = Self.isoDayKey(calendar.date(byAdding: .day, value: withinDays, to: start) ?? start)
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        var alerts: [InstallmentAlert] = []
        for event in try events() where eventIDs.contains(event.id) && event.status != "cancelled" {
            let lines = Self.installmentLines(try clientInstallments(eventID: event.id), received: event.deposit, todayKey: todayKey)
            for line in lines where line.status != .paid && line.installment.dueOn <= limitKey {
                let due = parser.date(from: line.installment.dueOn) ?? start
                let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: due)).day ?? 0
                alerts.append(InstallmentAlert(eventID: event.id, eventTitle: event.title, clientName: event.clientName,
                                               dueOn: line.installment.dueOn, remaining: line.remaining, daysUntil: days))
            }
        }
        return alerts.sorted { ($0.dueOn, $0.eventID) < ($1.dueOn, $1.eventID) }
    }
}
