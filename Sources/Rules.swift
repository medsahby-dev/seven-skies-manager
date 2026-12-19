import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// Normalise les saisies horaires courtes : 21 -> 21:00, 2130 -> 21:30, 930 -> 09:30.
func normalizedClockTime(_ raw: String) -> String? {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.isEmpty { return "" }
    let digits = value.replacingOccurrences(of: ":", with: "")
    guard digits.allSatisfy({ $0.isNumber }), digits.count <= 4 else { return nil }
    let hourText: String
    let minuteText: String
    if value.contains(":") {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
        hourText = String(parts[0]); minuteText = String(parts[1])
    } else if digits.count <= 2 {
        hourText = digits; minuteText = "00"
    } else if digits.count == 3 {
        hourText = String(digits.prefix(1)); minuteText = String(digits.suffix(2))
    } else {
        hourText = String(digits.prefix(2)); minuteText = String(digits.suffix(2))
    }
    guard let hour = Int(hourText), let minute = Int(minuteText), (0...23).contains(hour), (0...59).contains(minute) else { return nil }
    return String(format: "%02d:%02d", hour, minute)
}

// Convertit une saisie de montant : "1250", "1250,5", "1 250.500".
// Champ vide -> 0 (si autorisé). Saisie invalide ou négative -> nil, au lieu d'un 0 silencieux.
func parsedAmount(_ raw: String, allowEmpty: Bool = true) -> Double? {
    let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: "\u{00A0}", with: "")
        .replacingOccurrences(of: "\u{202F}", with: "")
        .replacingOccurrences(of: ",", with: ".")
    if cleaned.isEmpty { return allowEmpty ? 0 : nil }
    guard let value = Double(cleaned), value.isFinite, value >= 0 else { return nil }
    return value
}

// Vérifie une date au format AAAA-MM-JJ réellement existante (refuse 2026-02-30, 26-1-5…).
func isValidISODate(_ raw: String) -> Bool {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard value.count == 10 else { return false }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone.current
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.isLenient = false
    guard let date = formatter.date(from: value) else { return false }
    return formatter.string(from: date) == value
}

// Règle de rémunération retenue (option A) : un versement peut dépasser le montant convenu.
// Le dépassement est confirmé explicitement, enregistré avec le statut "overpaid" et affiché comme trop-perçu.
// Montants en dinars tunisiens : 3 décimales (millimes), ex. 1250.500 DT.
// Un écart inférieur à un demi-millime est considéré comme nul (arrondis de calcul).
let moneyEpsilon = 0.0005

let remunerationTolerance = 0.0001

func remunerationStatus(paid: Double, agreed: Double) -> String {
    if paid > agreed + remunerationTolerance { return "overpaid" }
    if paid >= agreed - remunerationTolerance { return "paid" }
    return paid > 0 ? "partial" : "pending"
}

// Contrôles communs à la création et à la modification d'une prestation.
// Retourne un message d'erreur lisible, ou nil si la saisie est correcte.
func eventInputError(date: String, start: String, end: String,
                             total: String, deposit: String) -> String? {
    if !isValidISODate(date) {
        return "Date invalide. Utilisez le format AAAA-MM-JJ, par exemple 2027-06-14."
    }
    if normalizedClockTime(start) == nil || normalizedClockTime(end) == nil {
        return "Horaire invalide. Exemples acceptés : 21, 2130, 930 ou 21:30."
    }
    guard let totalValue = parsedAmount(total) else {
        return "Montant total invalide. Saisissez un nombre positif, par exemple 2500 ou 2500,500."
    }
    guard let depositValue = parsedAmount(deposit) else {
        return "Acompte invalide. Saisissez un nombre positif, par exemple 500."
    }
    if totalValue > 0 && depositValue > totalValue + 0.0001 {
        return "L'acompte ne peut pas dépasser le montant total."
    }
    return nil
}
