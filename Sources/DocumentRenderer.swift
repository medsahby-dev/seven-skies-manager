import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Coordonnées de la troupe (préférences, hors base de données)

enum OrganizationSettings {
    static let addressKey = "ssm.org.address"
    static let phoneKey = "ssm.org.phone"
    static let emailKey = "ssm.org.email"
    static let taxIDKey = "ssm.org.taxID"

    private static func value(_ key: String) -> String {
        (UserDefaults.standard.string(forKey: key) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var address: String { value(addressKey) }
    static var phone: String { value(phoneKey) }
    static var email: String { value(emailKey) }
    static var taxID: String { value(taxIDKey) }

    /// Lignes d'en-tête des documents : nom de la troupe puis coordonnées renseignées.
    static func headerLines(bandName: String) -> [String] {
        var lines = [bandName]
        if !address.isEmpty { lines.append(address) }
        let contact = [phone.isEmpty ? "" : "Tél. " + phone, email].filter { !$0.isEmpty }.joined(separator: " • ")
        if !contact.isEmpty { lines.append(contact) }
        if !taxID.isEmpty { lines.append("Matricule fiscal : " + taxID) }
        return lines
    }
}

// MARK: - Rendu des documents (texte puis PDF A4 paginé)

enum DocumentRenderer {
    static func money(_ value: Double) -> String { String(format: "%.3f DT", value) }

    static func displayDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter.string(from: date)
    }

    /// Date d'un document du registre (created_at SQLite, en UTC).
    static func issueDate(fromRegistry value: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: value) ?? Date()
    }

    /// Texte complet d'un document. `amount` sert au reçu de paiement (montant encaissé).
    static func text(type: DocumentType, number: String, event: MusicEvent,
                     costs: (expenses: Double, staff: Double, rentals: Double, artists: Double),
                     amount: Double, issuedOn: Date,
                     bandName: String = ContractSettings.bandName,
                     terms: String = ContractSettings.terms) -> String {
        if type == .contract {
            // Contrat : texte existant, précédé du numéro du registre.
            return "Document n° \(number) — \(displayDate(issuedOn))\n\n"
                + ContractDocument.text(for: event, bandName: bandName, terms: terms)
        }
        let header = OrganizationSettings.headerLines(bandName: bandName).joined(separator: "\n")
        let client = event.clientName.isEmpty ? "Non renseigné" : event.clientName
        let schedule = event.startTime.isEmpty ? "Non renseignés"
            : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime)
        let eventBlock = """
        PRESTATION
        \(event.title) — \(event.eventDate)
        Horaires : \(schedule)
        Lieu : \(event.venue.isEmpty ? "Non renseigné" : event.venue)\(event.venueAddress.isEmpty ? "" : ", " + event.venueAddress)
        Référence prestation : SS-\(event.id)

        CLIENT
        \(client)
        """
        let top = "\(header)\n\n\(type.title.uppercased())\nN° \(number) — \(displayDate(issuedOn))\n\n\(eventBlock)\n\n"

        switch type {
        case .quote:
            let validity = Calendar.current.date(byAdding: .day, value: 30, to: issuedOn) ?? issuedOn
            return top + """
            MONTANT
            Montant total de la prestation : \(money(event.totalAmount))
            Acompte demandé à la réservation : \(money(event.deposit))

            CONDITIONS
            \(terms)
            Devis valable 30 jours, jusqu'au \(displayDate(validity)).

            Bon pour accord (signature du client) :


            Ce document n'est pas une facture.
            """
        case .depositReceipt:
            return top + """
            REÇU D'ACOMPTE
            Nous reconnaissons avoir reçu de \(client) la somme de \(money(event.deposit))
            à titre d'acompte pour la prestation ci-dessus.

            Montant total de la prestation : \(money(event.totalAmount))
            Acompte reçu : \(money(event.deposit))
            Solde restant dû : \(money(max(0, event.balance)))

            Signature \(bandName) :


            Ce reçu n'est pas une facture.
            """
        case .paymentReceipt:
            let remaining = max(0, event.balance - amount)
            return top + """
            REÇU DE PAIEMENT
            Nous reconnaissons avoir reçu de \(client) la somme de \(money(amount))
            au titre de la prestation ci-dessus.

            Montant total de la prestation : \(money(event.totalAmount))
            Acompte déjà reçu : \(money(event.deposit))
            Montant du présent paiement : \(money(amount))
            Solde restant après ce paiement : \(money(remaining))

            Signature \(bandName) :


            Ce reçu n'est pas une facture.
            """
        case .summary:
            let totalCosts = costs.expenses + costs.staff + costs.rentals + costs.artists
            let status = event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente"
            return top + """
            SITUATION
            Statut : \(status)
            Montant total : \(money(event.totalAmount))
            Acompte : \(money(event.deposit))
            Solde à encaisser : \(money(max(0, event.balance)))

            CHARGES
            Cachets des artistes : \(money(costs.artists))
            Personnel : \(money(costs.staff))
            Locations de matériel : \(money(costs.rentals))
            Dépenses diverses : \(money(costs.expenses))
            Total des charges : \(money(totalCosts))

            RÉSULTAT PROVISOIRE
            \(money(event.totalAmount - totalCosts))

            Document interne, établi à partir des données enregistrées dans Seven Skies Manager.
            """
        case .contract:
            return top // cas traité plus haut
        }
    }

    /// PDF A4 paginé : réutilise le moteur du contrat (NSPrintOperation).
    @discardableResult
    static func writePDF(text: String, to url: URL) -> Bool {
        ContractDocument.writePDF(text: text, to: url)
    }
}
