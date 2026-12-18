import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

// MARK: - Paramètres du contrat (préférences de l'utilisateur, hors base de données)

enum ContractSettings {
    static let bandNameKey = "ssm.contractBandName"
    static let termsKey = "ssm.contractTerms"
    static let defaultBandName = "SEVEN SKIES BAND"
    static let defaultTerms = "Les parties reconnaissent les informations ci-dessus comme base de réservation."

    static var bandName: String {
        let value = (UserDefaults.standard.string(forKey: bandNameKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? defaultBandName : value
    }

    static var terms: String {
        let value = (UserDefaults.standard.string(forKey: termsKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? defaultTerms : value
    }
}

// MARK: - Contrat / bon de réservation PDF

enum ContractDocument {
    static func text(for event: MusicEvent, bandName: String, terms: String) -> String {
        let client = event.clientName.isEmpty ? "Non renseigné" : event.clientName
        let status = event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente"
        return """
        \(bandName)
        CONTRAT / BON DE RÉSERVATION

        Référence : SS-\(event.id)
        Type de prestation : \(event.title)
        Date : \(event.eventDate)
        Horaires : \(event.startTime) – \(event.endTime)
        Lieu : \(event.venue)
        Adresse : \(event.venueAddress)

        CLIENT
        \(client)

        CONDITIONS FINANCIÈRES
        Montant total : \(String(format: "%.2f DT", event.totalAmount))
        Acompte reçu : \(String(format: "%.2f DT", event.deposit))
        Solde restant : \(String(format: "%.2f DT", event.balance))

        Statut : \(status)

        \(terms)

        Signature du client :                         Signature \(bandName) :


        Date : ____ / ____ / ______
        """
    }

    /// Écrit un PDF A4 paginé : un texte long continue sur les pages suivantes au lieu d'être coupé.
    @discardableResult
    static func writePDF(text: String, to url: URL) -> Bool {
        let paper = NSSize(width: 595.28, height: 841.89)
        let margin: CGFloat = 48
        let printInfo = NSPrintInfo(dictionary: [.jobSavingURL: url])
        printInfo.jobDisposition = .save
        printInfo.paperSize = paper
        printInfo.topMargin = margin
        printInfo.bottomMargin = margin
        printInfo.leftMargin = margin
        printInfo.rightMargin = margin
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false

        let width = paper.width - 2 * margin
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: paper.height - 2 * margin))
        view.isEditable = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        view.font = NSFont(name: "Helvetica", size: 12) ?? NSFont.systemFont(ofSize: 12)
        view.string = text
        if let container = view.textContainer, let layout = view.layoutManager {
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container)
            view.setFrameSize(NSSize(width: width, height: max(used.height + 4, paper.height - 2 * margin)))
        }

        let operation = NSPrintOperation(view: view, printInfo: printInfo)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        let succeeded = operation.run()
        return succeeded && FileManager.default.fileExists(atPath: url.path)
    }
}
