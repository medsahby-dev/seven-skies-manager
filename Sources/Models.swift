import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

struct Artist: Identifiable {
    let id: Int
    let name: String
    let role: String
    let phone: String
    let fee: Double
}

struct Client: Identifiable {
    let id: Int
    let name: String
    let phone: String
    let email: String
    let notes: String
}

struct MusicEvent: Identifiable {
    let id: Int
    let title: String
    let eventDate: String
    let venue: String
    let startTime: String
    let endTime: String
    let venueAddress: String
    let artistNames: [String]
    let clientID: Int?
    let clientName: String
    let totalAmount: Double
    let deposit: Double
    let status: String
    var balance: Double { totalAmount - deposit }
}

struct EventArtistFee: Identifiable {
    let id: Int
    let artistID: Int
    let artistName: String
    let defaultFee: Double
    let agreedFee: Double
    let paidAmount: Double
    var remaining: Double { max(0, agreedFee - paidAmount) }
    var overpayment: Double { max(0, paidAmount - agreedFee) }
}

struct RemunerationRecord: Identifiable {
    let id: String
    let source: String
    let sourceID: Int
    let eventTitle: String
    let eventDate: String
    let personName: String
    let role: String
    let agreedFee: Double
    let paidAmount: Double
    var remaining: Double { max(0, agreedFee - paidAmount) }
    var overpayment: Double { max(0, paidAmount - agreedFee) }
}

struct ArtistFeeHistoryEntry: Identifiable {
    let id: Int
    let entryType: String
    let amount: Double
    let note: String
    let createdAt: String
}

struct RemunerationHistoryEntry: Identifiable {
    let id: Int
    let amount: Double
    let note: String
    let paidAt: String
}

struct RemunerationBatchPayment: Identifiable {
    let id: String
    let source: String
    let sourceID: Int
    let amount: Double
    let note: String
}

struct EventExpense: Identifiable {
    let id: Int
    let category: String
    let description: String
    let supplier: String
    let amount: Double
    let paymentStatus: String
}

struct EventRefund: Identifiable {
    let id: Int
    let eventID: Int
    let amount: Double
    let note: String
    let refundDate: String
    let createdAt: String
}

struct EventStaffAssignment: Identifiable {
    let id: Int
    let name: String
    let role: String
    let staffType: String
    let agreedFee: Double
    let paidAmount: Double
    var overpayment: Double { max(0, paidAmount - agreedFee) }
}

struct EventRental: Identifiable {
    let id: Int
    let supplier: String
    let equipment: String
    let rentalAmount: Double
    let deliveryAmount: Double
    let installationAmount: Double
    var total: Double { rentalAmount + deliveryAmount + installationAmount }
}
