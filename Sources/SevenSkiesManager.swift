import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

// MARK: - Seven Skies Design System 1.0
// Palette centrale : bleu nuit, ardoise et turquoise.
// Les composants métier et les accès SQLite restent indépendants du thème.
enum SSTheme {
    // Seven Skies Premium Light: navigation graphite, surfaces lumineuses, accent turquoise.
    static let background = Color(red: 232/255, green: 236/255, blue: 238/255) // #E8ECEE
    static let sidebar = Color(red: 38/255, green: 52/255, blue: 58/255)       // #26343A
    static let surface = Color.white
    static let surfaceElevated = Color(red: 248/255, green: 250/255, blue: 251/255)
    static let input = Color.white
    static let accent = Color(red: 53/255, green: 185/255, blue: 176/255)      // #35B9B0
    static let accentSoft = accent.opacity(0.14)
    static let border = Color(red: 205/255, green: 215/255, blue: 219/255)
    static let textPrimary = Color(red: 38/255, green: 50/255, blue: 56/255)   // #263238
    static let textSecondary = Color(red: 85/255, green: 101/255, blue: 108/255)
    static let success = Color(red: 0.12, green: 0.57, blue: 0.40)
    static let warning = Color(red: 0.72, green: 0.43, blue: 0.08)
    static let danger = Color(red: 0.78, green: 0.22, blue: 0.22)
}

private struct SSDropdownOption<Value: Hashable>: Identifiable {
    let title: String
    let value: Value
    var id: Value { value }
}

private struct SSDropdown<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [SSDropdownOption<Value>]
    @State private var isPresented = false

    private var selectedTitle: String {
        options.first(where: { $0.value == selection })?.title ?? title
    }

    var body: some View {
        Button { isPresented.toggle() } label: {
            HStack(spacing: 8) {
                Text(selectedTitle)
                    .foregroundColor(SSTheme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(SSTheme.accent)
            }
            .padding(.horizontal, 11)
            .frame(minHeight: 36)
            .background(SSTheme.surface)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(SSTheme.border, lineWidth: 1))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(spacing: 3) {
                ForEach(options) { option in
                    Button {
                        selection = option.value
                        isPresented = false
                    } label: {
                        HStack(spacing: 8) {
                            Text(option.title)
                                .foregroundColor(SSTheme.textPrimary)
                            Spacer()
                            if option.value == selection {
                                Image(systemName: "checkmark")
                                    .foregroundColor(SSTheme.accent)
                                    .font(.system(size: 11, weight: .bold))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(option.value == selection ? SSTheme.accentSoft : Color.clear)
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(7)
            .frame(minWidth: 220)
            .background(SSTheme.surface)
        }
    }
}

// Neutralisation renforcée du focus ring natif AppKit.
private struct SSFocusRingSuppressor: NSViewRepresentable {

    func makeNSView(context: Context) -> NSView {
        let view = SSFocusProbeView()
        view.frame = .zero
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        SSFocusProbeView.suppress(in: nsView.window?.contentView)
    }

    fileprivate static func disableNativeFocusRings(in view: NSView) {
        if let textField = view as? NSTextField {
            textField.focusRingType = .none
        }

        for subview in view.subviews {
            disableNativeFocusRings(in: subview)
        }
    }
}

private final class SSFocusProbeView: NSView {

    static func suppress(in root: NSView?) {
        guard let root = root else { return }

        if Thread.isMainThread {
            SSFocusRingSuppressor.disableNativeFocusRings(in: root)
        } else {
            DispatchQueue.main.async {
                SSFocusRingSuppressor.disableNativeFocusRings(in: root)
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        Self.suppress(in: window?.contentView)
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        Self.suppress(in: window?.contentView)
    }

    override func layout() {
        super.layout()
        Self.suppress(in: window?.contentView)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

private struct SSInputFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        SSFocusableField(field: configuration)
    }
}

// Champ Seven Skies : l'anneau natif reste neutralisé, mais le champ actif reçoit un contour turquoise
// (auparavant aucun indice ne montrait au clavier quel champ était en cours de saisie).
private struct SSFocusableField<Field: View>: View {
    let field: Field
    @FocusState private var isFocused: Bool

    var body: some View {
        field
            .textFieldStyle(.plain)
            .focused($isFocused)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .font(.system(size: 14, weight: .regular))
            .foregroundColor(SSTheme.textPrimary)
            .background(SSTheme.input)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isFocused ? SSTheme.accent : SSTheme.border, lineWidth: isFocused ? 2 : 1)
            )
            .cornerRadius(8)
            .animation(.easeOut(duration: 0.12), value: isFocused)
            .background(SSFocusRingSuppressor().frame(width: 0, height: 0))
    }
}

private struct SSGroupBoxStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            configuration.label
                .font(.headline)
                .foregroundColor(SSTheme.textPrimary)
            configuration.content
                .foregroundColor(SSTheme.textPrimary)
        }
        .padding(12)
        .background(SSTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 11)
                .stroke(SSTheme.border, lineWidth: 1)
        )
        .cornerRadius(11)
    }
}

private struct SSCardModifier: ViewModifier {
    var padding: CGFloat = 18
    var radius: CGFloat = 15

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(SSTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(SSTheme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }
}

extension View {
    func ssCard(padding: CGFloat = 18, radius: CGFloat = 15) -> some View {
        modifier(SSCardModifier(padding: padding, radius: radius))
    }
}

// Thème explicite pour les feuilles et formulaires SwiftUI sur macOS 12.
private struct SSModalSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, .light)
            .textFieldStyle(SSInputFieldStyle())
            .groupBoxStyle(SSGroupBoxStyle())
            .tint(SSTheme.accent)
            .foregroundColor(SSTheme.textPrimary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SSTheme.background.ignoresSafeArea())
    }
}

extension View {
    func ssModalSurface() -> some View {
        modifier(SSModalSurfaceModifier())
    }
}

// Typographie commune aux fenêtres : titres et intertitres lisibles, sans surcharge.
private struct SSModalTitleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 22, weight: .bold))
            .foregroundColor(SSTheme.textPrimary)
    }
}

private struct SSModalSectionModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 12, weight: .semibold))
            
            .foregroundColor(SSTheme.textSecondary)
    }
}

extension View {
    func ssModalTitle() -> some View { modifier(SSModalTitleModifier()) }
    func ssModalSection() -> some View { modifier(SSModalSectionModifier()) }
}

// Variante compacte : laisse la fiche client déterminer sa hauteur selon son contenu.
private struct SSCompactModalSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, .light)
            .textFieldStyle(SSInputFieldStyle())
            .groupBoxStyle(SSGroupBoxStyle())
            .tint(SSTheme.accent)
            .foregroundColor(SSTheme.textPrimary)
            .background(SSTheme.background.ignoresSafeArea())
    }
}

extension View {
    func ssCompactModalSurface() -> some View {
        modifier(SSCompactModalSurfaceModifier())
    }
}


// Normalise les saisies horaires courtes : 21 -> 21:00, 2130 -> 21:30, 930 -> 09:30.
private func normalizedClockTime(_ raw: String) -> String? {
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
private func parsedAmount(_ raw: String, allowEmpty: Bool = true) -> Double? {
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
private func isValidISODate(_ raw: String) -> Bool {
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
private let remunerationTolerance = 0.0001

private func remunerationStatus(paid: Double, agreed: Double) -> String {
    if paid > agreed + remunerationTolerance { return "overpaid" }
    if paid >= agreed - remunerationTolerance { return "paid" }
    return paid > 0 ? "partial" : "pending"
}

// Bandeau d'avertissement affiché dès qu'un montant saisi crée ou augmente un trop-perçu.
private struct SSOverpaymentNotice: View {
    let excess: Double
    var detail: String = "Le versement sera accepté après confirmation et apparaîtra comme trop-perçu."

    var body: some View {
        if excess > 0.009 {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(SSTheme.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "Trop-perçu : %.2f DT", excess))
                        .font(.callout.weight(.semibold))
                        .foregroundColor(SSTheme.warning)
                    Text(detail)
                        .font(.caption)
                        .foregroundColor(SSTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SSTheme.warning.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

// Contrôles communs à la création et à la modification d'une prestation.
// Retourne un message d'erreur lisible, ou nil si la saisie est correcte.
private func eventInputError(date: String, start: String, end: String,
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


@main
struct SevenSkiesManagerApp: App {
    var body: some Scene {
        WindowGroup {
            SplashRootView()
                .frame(minWidth: 1000, idealWidth: 1200, minHeight: 720, idealHeight: 760)
        }
        .windowStyle(.titleBar)
    }
}

// Écran unique de démarrage : initialisation SQLite réelle, puis ouverture du tableau de bord.
struct SplashRootView: View {
    @State private var progress: CGFloat = 0.08
    @State private var status = "Préparation de l’application…"
    @State private var isReady = false
    @State private var didStart = false
    @State private var startupError: String?
    @State private var glow = false

    private let navy = Color(red: 16/255, green: 43/255, blue: 58/255)
    private let teal = SSTheme.accent

    var body: some View {
        ZStack {
            background

            if isReady {
                MainView()
                    .transition(.opacity)
            } else {
                splashContent
                    .transition(.opacity)
            }
        }
        .onAppear {
            guard !didStart else { return }
            didStart = true
            startInitialization()
        }
    }

    private var background: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [navy, SSTheme.sidebar, navy],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Circle()
                    .fill(teal.opacity(glow ? 0.12 : 0.045))
                    .frame(width: 430, height: 430)
                    .blur(radius: 105)
                    .offset(x: -proxy.size.width * 0.30, y: -proxy.size.height * 0.30)
                    .animation(.easeInOut(duration: 5).repeatForever(autoreverses: true), value: glow)

                Circle()
                    .fill(SSTheme.accent.opacity(0.07))
                    .frame(width: 360, height: 360)
                    .blur(radius: 110)
                    .offset(x: proxy.size.width * 0.34, y: proxy.size.height * 0.28)

                WaveAccent()
                    .stroke(teal.opacity(0.10), lineWidth: 1)
                    .padding(.horizontal, -80)
                    .padding(.vertical, 30)
            }
            .clipped()
            .ignoresSafeArea()
        }
    }

    private var splashContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 35)

            ZStack {
                Circle()
                    .fill(teal.opacity(glow ? 0.13 : 0.05))
                    .frame(width: 190, height: 190)
                    .blur(radius: 35)

                if let url = Bundle.main.url(forResource: "SevenSkiesLogo", withExtension: "jpeg"),
                   let logo = NSImage(contentsOf: url) {
                    Image(nsImage: logo)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150, height: 150)
                        .shadow(color: teal.opacity(0.22), radius: 18)
                }
            }
            .padding(.bottom, 27)

            Text("SEVEN SKIES MANAGER")
                .font(.system(size: 30, weight: .semibold, design: .default))
                
                .foregroundColor(.white)
                .minimumScaleFactor(0.8)
                .lineLimit(1)

            HStack(spacing: 16) {
                Rectangle().fill(Color(red: 0.72, green: 0.61, blue: 0.37).opacity(0.75))
                    .frame(width: 38, height: 1)
                Text("MUSIC MANAGEMENT SUITE")
                    .font(.system(size: 12, weight: .medium, design: .default))
                    
                    .foregroundColor(teal)
                Rectangle().fill(Color(red: 0.72, green: 0.61, blue: 0.37).opacity(0.75))
                    .frame(width: 38, height: 1)
            }
            .padding(.top, 15)

            Spacer().frame(height: 58)

            VStack(spacing: 13) {
                HStack {
                    Text(startupError == nil ? status : "Le démarrage a rencontré un problème")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundColor(.white.opacity(0.68))
                    Spacer()
                    if startupError == nil {
                        Text("\(Int(progress * 100)) %")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(teal.opacity(0.9))
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(LinearGradient(colors: [teal, Color(red: 0.34, green: 0.72, blue: 0.88)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(4, geo.size.width * progress))
                            .shadow(color: teal.opacity(0.25), radius: 7)
                    }
                }
                .frame(height: 4)

                if let startupError = startupError {
                    Text(startupError)
                        .font(.system(size: 10))
                        .foregroundColor(Color(red: 1.0, green: 0.68, blue: 0.62))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 390)

            Spacer()

            VStack(spacing: 5) {
                Text("Développé par Mohamed Sahby Mouakhar")
                    .font(.system(size: 9, weight: .regular))
                    .foregroundColor(.white.opacity(0.38))
                Text("© 2026 Mohamed Sahby Mouakhar. Tous droits réservés.")
                    .font(.system(size: 8, weight: .regular))
                    .foregroundColor(.white.opacity(0.25))
            }
            .padding(.bottom, 22)
        }
        .padding(.horizontal, 50)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            glow = true
        }
    }

    private func startInitialization() {
        withAnimation(.easeInOut(duration: 0.35)) {
            progress = 0.22
            status = "Initialisation de la base de données…"
        }

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try Database.shared.initialize()
                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        progress = 1.0
                        status = "Votre espace de travail est prêt"
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        withAnimation(.easeInOut(duration: 0.55)) {
                            isReady = true
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    startupError = error.localizedDescription
                    status = "Initialisation impossible"
                }
            }
        }
    }
}

private struct WaveAccent: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = rect.height * 0.52
        path.move(to: CGPoint(x: rect.minX, y: mid))
        path.addCurve(to: CGPoint(x: rect.maxX, y: mid - 25),
                      control1: CGPoint(x: rect.width * 0.28, y: mid - 95),
                      control2: CGPoint(x: rect.width * 0.68, y: mid + 75))
        path.move(to: CGPoint(x: rect.minX, y: mid + 34))
        path.addCurve(to: CGPoint(x: rect.maxX, y: mid + 8),
                      control1: CGPoint(x: rect.width * 0.30, y: mid - 28),
                      control2: CGPoint(x: rect.width * 0.70, y: mid + 110))
        return path
    }
}



enum AppSection: String, CaseIterable, Identifiable {
    case dashboard = "Tableau de bord"
    case agenda = "Agenda"
    case bookings = "Prestations"
    case clients = "Clients"
    case artists = "Artistes"
    case music = "Répertoire musical"
    case finances = "Finances"
    case remunerations = "Rémunérations"
    case documents = "Documents"
    case settings = "Paramètres"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .agenda: return "calendar"
        case .bookings: return "music.note"
        case .clients: return "person.2"
        case .artists: return "person.3"
        case .music: return "music.note.list"
        case .finances: return "chart.bar"
        case .remunerations: return "banknote" // "wallet" n'existe pas dans SF Symbols : l'icône était vide
        case .documents: return "doc.text"
        case .settings: return "gearshape"
        }
    }
}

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

final class Database {
    static let shared = Database()
    private var db: OpaquePointer?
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
    }

    private func dbError(_ message: String) -> NSError {
        NSError(domain: "SevenSkiesDatabase", code: 1,
                userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func execute(_ sql: String) throws {
        var error: UnsafeMutablePointer<Int8>?
        guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.map { String(cString: $0) } ?? "Erreur SQLite"
            sqlite3_free(error)
            throw dbError(message)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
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
        let statement = try prepare("""
            INSERT INTO events(title, event_date, venue, start_time, end_time, venue_address,
                               client_id, total_amount, deposit, status)
            VALUES(?,?,?,?,?,?,?,?,?,?)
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
        guard sqlite3_step(statement) == SQLITE_DONE else { throw dbError("Création de la prestation impossible.") }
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
                throw dbError(String(format: "Cette prestation a déjà fait l'objet d'un remboursement : l'acompte (%.2f DT) ne peut plus être modifié ici.", currentDeposit))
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
                throw dbError(String(format: "Le remboursement dépasse l'acompte disponible de %.2f DT.", available))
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
                throw dbError(String(format: "Correction impossible : le montant payé deviendrait négatif (déjà payé : %.2f DT).", oldPaid))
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

    private func bind(_ value: String, to index: Int32, in statement: OpaquePointer) {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, index, (value as NSString).utf8String, -1, transient)
    }

    private func string(_ statement: OpaquePointer, _ column: Int32) -> String {
        guard let value = sqlite3_column_text(statement, column) else { return "" }
        return String(cString: value)
    }

    deinit { if db != nil { sqlite3_close(db) } }
}

struct MainView: View {
    @State private var selection: AppSection = MainView.initialSection

    // Écran affiché au démarrage : le tableau de bord, sauf demande explicite (captures d'écran de la CI).
    private static var initialSection: AppSection {
        let requested = ProcessInfo.processInfo.environment["SEVEN_SKIES_INITIAL_SECTION"] ?? ""
        return AppSection.allCases.first { "\($0)" == requested } ?? .dashboard
    }
    @State private var refreshToken = UUID()
    private let teal = SSTheme.accent

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(selection.rawValue).font(.system(size: 28, weight: .bold))
                        Text("Gestion de votre troupe musicale").foregroundColor(.secondary)
                    }
                    Spacer()
                    Text(Date(), style: .date).font(.callout).foregroundColor(.secondary)
                }
                Group {
                    switch selection {
                    case .dashboard: DashboardView(refreshToken: refreshToken)
                    case .artists: ArtistsView(onChange: { refreshToken = UUID() })
                    case .clients: ClientsView(onChange: { refreshToken = UUID() })
                    case .bookings: EventsView()
                    case .agenda: AgendaView()
                    case .finances: FinanceView()
                    case .remunerations: RemunerationView()
                    case .settings: SettingsView()
                    default: PlaceholderView(title: selection.rawValue)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(SSTheme.background)
        }
        .textFieldStyle(SSInputFieldStyle())
        .groupBoxStyle(SSGroupBoxStyle())
        .tint(SSTheme.accent)
        .foregroundColor(SSTheme.textPrimary)
        .environment(\.colorScheme, .light)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 8) {
                let logoPath = Bundle.main.resourcePath.map { $0 + "/SevenSkiesLogo.jpeg" } ?? ""
                if let image = NSImage(contentsOfFile: logoPath) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 150, height: 105, alignment: .center)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                }
                Text("SEVEN SKIES")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundColor(Color.white)
                    .shadow(color: Color.white.opacity(0.20), radius: 5, x: 0, y: 0)

                HStack(spacing: 10) {
                    Rectangle()
                        .fill(teal)
                        .frame(width: 34, height: 2)

                    Text("MANAGER")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(teal)

                    Rectangle()
                        .fill(teal)
                        .frame(width: 34, height: 2)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            Divider().overlay(Color.white.opacity(0.15))
            // La liste des menus défile si la fenêtre est trop basse : le logo, le titre de la page
            // et la ligne de version restent toujours visibles (fenêtre minimale 1000 × 650).
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(AppSection.allCases) { item in
                        Button { selection = item } label: {
                            Label(item.rawValue, systemImage: item.symbol)
                                .font(.system(size: 13, weight: selection == item ? .semibold : .regular))
                                .foregroundColor(selection == item ? .white : Color.white.opacity(0.78))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(selection == item ? teal : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                        }.buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            if Database.shared.isUsingCustomDatabasePath {
                // Base de test signalée sur la ligne de version : aucune hauteur ajoutée à la barre latérale.
                Label("Version 0.9.2 • BASE DE TEST", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.35))
                    .lineLimit(1)
                    .padding(.bottom, 12)
                    .help("Base ouverte : \(Database.shared.databasePath)")
            } else {
                Text("Version 0.9.2 • Local").font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.55)).padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 14).frame(width: 235).frame(maxHeight: .infinity, alignment: .top)
        .background(SSTheme.sidebar).foregroundColor(SSTheme.textPrimary)
    }
}

struct DashboardView: View {
    let refreshToken: UUID
    private var counts: (artists: Int, clients: Int) { Database.shared.counts() }
    private var upcomingCount: Int { (try? Database.shared.upcomingEventsCount()) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                MetricCard(title: "Artistes enregistrés", value: "\(counts.artists)", symbol: "person.3", tint: SSTheme.accent)
                MetricCard(title: "Clients enregistrés", value: "\(counts.clients)", symbol: "person.2", tint: .blue)
                MetricCard(title: "Prestations à venir", value: "\(upcomingCount)", symbol: "calendar", tint: .orange)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Bienvenue dans Seven Skies Manager").font(.title2.bold())
                    Text("La gestion de votre troupe commence ici. Ajoutez les membres du groupe et votre carnet de clients.")
                        .foregroundColor(.secondary)
                    Label("Données enregistrées localement sur ce Mac", systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green).font(.callout)
                }
                .padding(22).frame(maxWidth: .infinity, minHeight: 190, alignment: .leading)
                .background(SSTheme.surface).overlay(RoundedRectangle(cornerRadius: 16).stroke(SSTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 12) {
                    Text("Accès rapide").font(.headline)
                    Label("Utiliser le menu Artistes", systemImage: "person.badge.plus")
                    Label("Utiliser le menu Clients", systemImage: "person.crop.circle.badge.plus")
                }
                .padding(20).frame(width: 270, alignment: .leading)
                .background(SSTheme.surface).overlay(RoundedRectangle(cornerRadius: 16).stroke(SSTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .id(refreshToken)
    }
}

struct MetricCard: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: symbol).font(.title2).foregroundColor(tint)
            Text(value).font(.system(size: 28, weight: .bold))
            Text(title).font(.caption).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
        .ssCard(padding: 18, radius: 15)
    }
}

struct ArtistsView: View {
    let onChange: () -> Void
    @State private var rows: [Artist] = []
    @State private var showingAdd = false
    @State private var editingArtist: Artist?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Membres de Seven Skies").font(.title2.bold())
                Spacer()
                Button { showingAdd = true } label: { Label("Ajouter un artiste", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
            if rows.isEmpty {
                EmptyState(title: "Aucun artiste enregistré", subtitle: "Ajoutez les musiciens et chanteurs de la troupe.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { artist in
                            Button { editingArtist = artist } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(artist.name).font(.headline).foregroundColor(SSTheme.textPrimary)
                                        Text([artist.role, artist.phone].filter { !$0.isEmpty }.joined(separator: " • "))
                                            .font(.caption).foregroundColor(SSTheme.textSecondary)
                                    }
                                    Spacer()
                                    Text(String(format: "%.2f DT", artist.fee))
                                        .font(.callout.monospacedDigit()).foregroundColor(SSTheme.textPrimary)
                                    Image(systemName: "pencil")
                                        .font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
                                }
                                .contentShape(Rectangle())
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .ssCard(padding: 0, radius: 11)
                            }
                            .buttonStyle(.plain)
                            .help("Modifier la fiche de l'artiste")
                        }
                    }
                    .padding(2)
                }
                .background(SSTheme.background)
            }
            if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.red) }
        }
        .onAppear(perform: reload)
        .sheet(isPresented: $showingAdd) {
            ArtistForm { name, role, phone, fee in
                do {
                    try Database.shared.addArtist(name: name, role: role, phone: phone, fee: fee)
                    reload()
                    onChange()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $editingArtist) { artist in
            ArtistForm(artist: artist) { name, role, phone, fee in
                do {
                    try Database.shared.updateArtist(id: artist.id, name: name, role: role, phone: phone, fee: fee)
                    reload()
                    onChange()
                } catch { errorMessage = error.localizedDescription }
            }
        }
    }

    private func reload() {
        do {
            rows = try Database.shared.artists()
            errorMessage = nil
        } catch {
            // Une erreur de lecture est affichée : une liste vide laisserait croire que les données ont disparu.
            errorMessage = "Lecture des artistes impossible : \(error.localizedDescription)"
        }
    }
}

struct ArtistForm: View {
    var artist: Artist? = nil
    let save: (String, String, String, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var role = ""
    @State private var phone = ""
    @State private var fee = ""
    @State private var didLoad = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(artist == nil ? "Nouvel artiste" : "Modifier l'artiste").font(.title2.bold())
            if artist != nil {
                Text("Les cachets déjà affectés aux prestations ne changent pas.")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
            TextField("Nom complet *", text: $name)
            TextField("Rôle / instrument", text: $role)
            TextField("Téléphone", text: $phone)
            TextField("Cachet habituel (DT)", text: $fee)
            if parsedAmount(fee) == nil {
                Text("Cachet invalide : saisissez un nombre positif, par exemple 300 ou 300,500.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let feeValue = parsedAmount(fee) else { return }
                    save(name.trimmingCharacters(in: .whitespacesAndNewlines), role, phone, feeValue)
                    presentationMode.wrappedValue.dismiss()
                }.buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedAmount(fee) == nil)
            }
        }
        .padding(24).frame(width: 420)
        .ssModalSurface()
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let artist = artist {
                name = artist.name
                role = artist.role
                phone = artist.phone
                fee = String(format: "%.2f", artist.fee)
            }
        }
    }
}

struct ClientsView: View {
    let onChange: () -> Void
    @State private var rows: [Client] = []
    @State private var showingAdd = false
    @State private var selectedClient: Client?
    @State private var searchText = ""
    @State private var errorMessage: String?

    private var filteredRows: [Client] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return rows }
        return rows.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.phone.localizedCaseInsensitiveContains(query) ||
            $0.email.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Carnet des clients").font(.title2.bold())
                Spacer()
                Button { showingAdd = true } label: { Label("Ajouter un client", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Rechercher un client (nom, téléphone, e-mail)…", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(SSTheme.input)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(SSTheme.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))

            if filteredRows.isEmpty {
                EmptyState(title: rows.isEmpty ? "Aucun client enregistré" : "Aucun résultat",
                           subtitle: rows.isEmpty ? "Constituez votre carnet de contacts et retrouvez l'historique des demandes." : "Essayez un autre nom ou numéro de téléphone.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredRows) { client in
                            Button { selectedClient = client } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "person.crop.circle.fill")
                                        .font(.system(size: 28)).foregroundColor(SSTheme.accent)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(client.name).font(.headline).foregroundColor(SSTheme.textPrimary)
                                        let contact = [client.phone, client.email].filter { !$0.isEmpty }.joined(separator: " • ")
                                        Text(contact.isEmpty ? "Aucune coordonnée renseignée" : contact)
                                            .font(.caption).foregroundColor(SSTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
                                }
                                .contentShape(Rectangle())
                                .padding(13)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .ssCard(padding: 0, radius: 10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                }
                .background(SSTheme.background)
            }
            if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.red) }
        }
        .onAppear(perform: reload)
        .sheet(isPresented: $showingAdd) {
            ClientForm { name, phone, email, notes in
                do {
                    try Database.shared.addClient(name: name, phone: phone, email: email, notes: notes)
                    reload()
                    onChange()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedClient, onDismiss: reload) { client in
            ClientDetailView(client: client).ssCompactModalSurface()
        }
    }

    private func reload() {
        rows = ((try? Database.shared.clients()) ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

struct ClientDetailView: View {
    @State var client: Client
    @Environment(\.presentationMode) private var presentationMode
    @State private var events: [MusicEvent] = []
    @State private var errorMessage: String?
    @State private var showingEdit = false

    private var activeEvents: [MusicEvent] { events.filter { $0.status != "cancelled" } }
    // Les acomptes restent comptabilisés comme sommes reçues, même si la prestation est annulée.
    // Le suivi des remboursements n'existe pas encore dans le modèle de données.
    private var totalAmount: Double { activeEvents.reduce(0) { $0 + $1.totalAmount } }
    private var totalDeposits: Double { events.reduce(0) { $0 + $1.deposit } }
    private var totalBalance: Double { activeEvents.reduce(0) { $0 + $1.balance } }

    // Une fiche courte reste compacte ; l'historique défile au-delà de 3 à 4 cartes.
    private var historyViewportHeight: CGFloat {
        guard !events.isEmpty else { return 92 }
        return min(CGFloat(events.count) * 104, 360)
    }

    private var detailWindowHeight: CGFloat {
        min(390 + historyViewportHeight, 760)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(client.name).font(.title2.bold())
                    Text("Fiche client").font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
                Button("Modifier") { showingEdit = true }
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }

            VStack(alignment: .leading, spacing: 7) {
                if !client.phone.isEmpty { Label(client.phone, systemImage: "phone") }
                if !client.email.isEmpty { Label(client.email, systemImage: "envelope") }
                if !client.notes.isEmpty { Label(client.notes, systemImage: "note.text") }
                if client.phone.isEmpty && client.email.isEmpty && client.notes.isEmpty {
                    Text("Aucune coordonnée ou note renseignée.").foregroundColor(.secondary)
                }
            }
            .font(.callout)

            Divider()
            Text("SITUATION FINANCIÈRE").font(.caption.bold()).foregroundColor(.secondary)
            HStack(spacing: 10) {
                clientMetric("Prestations non annulées", value: totalAmount)
                clientMetric("Acomptes enregistrés", value: totalDeposits)
                clientMetric("Solde à encaisser", value: totalBalance)
            }
            Text("Les prestations annulées sont exclues du total et du solde. Les acomptes enregistrés restent comptabilisés tant qu'aucun remboursement n'est saisi.")
                .font(.caption)
                .foregroundColor(SSTheme.textSecondary)

            Divider()
            HStack {
                Text("Historique des prestations").font(.headline)
                Spacer()
                Text("\(events.count) prestation(s)").font(.caption).foregroundColor(.secondary)
            }
            if events.isEmpty {
                EmptyState(title: "Aucune prestation", subtitle: "Les prestations associées à ce client apparaîtront ici.")
                    .frame(height: historyViewportHeight)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(events) { event in
                            VStack(alignment: .leading, spacing: 9) {
                                HStack {
                                    Text(event.title).font(.headline)
                                        .foregroundColor(SSTheme.textPrimary)
                                    Spacer()
                                    Text(event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(event.status == "confirmed" ? SSTheme.success : event.status == "cancelled" ? SSTheme.danger : SSTheme.warning)
                                }
                                Text("\(event.eventDate) • \(event.venue.isEmpty ? "Lieu non renseigné" : event.venue)")
                                    .font(.caption)
                                    .foregroundColor(SSTheme.textSecondary)
                                HStack {
                                    Text(String(format: "Total %.2f DT", event.totalAmount))
                                    Spacer()
                                    Text(String(format: "Acompte %.2f DT", event.deposit))
                                    Spacer()
                                    Text(String(format: "Solde %.2f DT", event.balance))
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundColor(SSTheme.textPrimary)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SSTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(SSTheme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: historyViewportHeight)
                .background(SSTheme.background)
            }
            if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.red) }
        }
        .padding(22)
        .frame(minWidth: 680, idealWidth: 760, minHeight: 430,
               idealHeight: detailWindowHeight, maxHeight: 780)
        .onAppear { reload() }
        .sheet(isPresented: $showingEdit) {
            ClientForm(client: client) { name, phone, email, notes in
                do {
                    try Database.shared.updateClient(id: client.id, name: name, phone: phone, email: email, notes: notes)
                    if let refreshed = try Database.shared.clients().first(where: { $0.id == client.id }) {
                        client = refreshed
                    }
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
    }

    private func clientMetric(_ title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(String(format: "%.2f DT", value)).font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(SSTheme.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func reload() {
        do { events = try Database.shared.clientEvents(clientID: client.id) }
        catch { errorMessage = error.localizedDescription }
    }
}

struct ClientForm: View {
    var client: Client? = nil
    let save: (String, String, String, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var notes = ""
    @State private var didLoad = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(client == nil ? "Nouveau client" : "Modifier le client").font(.title2.bold())
            TextField("Nom / raison sociale *", text: $name)
            TextField("Téléphone", text: $phone)
            TextField("Adresse e-mail", text: $email)
            TextField("Notes", text: $notes)
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    save(name.trimmingCharacters(in: .whitespacesAndNewlines), phone, email, notes)
                    presentationMode.wrappedValue.dismiss()
                }.buttonStyle(.borderedProminent).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).frame(width: 420)
        .ssModalSurface()
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let client = client {
                name = client.name
                phone = client.phone
                email = client.email
                notes = client.notes
            }
        }
    }
}


struct AgendaView: View {
    @State private var rows: [MusicEvent] = []
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var showingAdd = false
    @State private var selectedDateForNewEvent = ISO8601DateFormatter().string(from: Date()).components(separatedBy: "T").first ?? ""
    @State private var selectedEvent: MusicEvent?
    @State private var highlightedEventID: Int?
    @State private var errorMessage: String?

    private let calendarColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    private let eventColumns = [GridItem(.adaptive(minimum: 125, maximum: 180), spacing: 12)]
    private let weekdays = ["Lun", "Mar", "Mer", "Jeu", "Ven", "Sam", "Dim"]

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: month).capitalized
    }

    private var monthDays: [Date?] {
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayRange = calendar.range(of: .day, in: .month, for: month) else {
            return Array(repeating: nil, count: 42)
        }

        let weekday = calendar.component(.weekday, from: interval.start)
        let mondayOffset = (weekday + 5) % 7
        var result = Array<Date?>(repeating: nil, count: mondayOffset)

        for day in dayRange {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: interval.start) {
                result.append(date)
            }
        }

        while result.count < 42 {
            result.append(nil)
        }

        return Array(result.prefix(42))
    }

    private var monthEvents: [MusicEvent] {
        rows.filter { event in
            guard let date = parseDate(event.eventDate) else { return false }
            return Calendar.current.isDate(date, equalTo: month, toGranularity: .month)
        }
        .sorted { $0.eventDate < $1.eventDate }
    }

    private var statusLabel: String {
        " "
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // En-tête
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Agenda des prestations")
                        .font(.title2.bold())
                    Text("Dates, horaires, lieux et artistes affectés")
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    selectedDateForNewEvent = dateKey(Date())
                    showingAdd = true
                } label: {
                    Label("Nouvelle prestation", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(SSTheme.accent)
            }

            // Navigation du calendrier
            HStack {
                Button {
                    changeMonth(-1)
                } label: {
                    Image(systemName: "chevron.left")
                }

                Spacer()

                Text(monthTitle)
                    .font(.headline)

                Spacer()

                Button {
                    changeMonth(1)
                } label: {
                    Image(systemName: "chevron.right")
                }

                Button("Aujourd'hui") {
                    month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
                }
                .buttonStyle(.bordered)
            }

            // Calendrier : hauteur constante, six semaines
            LazyVGrid(columns: calendarColumns, spacing: 5) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }

                ForEach(Array(monthDays.enumerated()), id: \.offset) { item in
                    if let day = item.element {
                        let dayEvents = events(on: day)

                        Button {
                            selectedDateForNewEvent = dateKey(day)
                            showingAdd = true
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 2) {
                                    Text("\(Calendar.current.component(.day, from: day))")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.primary)

                                    Spacer(minLength: 0)

                                    if !dayEvents.isEmpty {
                                        Circle()
                                            .fill(SSTheme.accent)
                                            .frame(width: 6, height: 6)
                                    } else {
                                        Image(systemName: "plus")
                                            .font(.system(size: 9))
                                            .foregroundColor(.secondary)
                                    }
                                }

                                if !dayEvents.isEmpty {
                                    Text("\(dayEvents.count) prestation(s)")
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundColor(SSTheme.accent)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(6)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(dayEvents.isEmpty ? SSTheme.surface : SSTheme.accentSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Color.clear
                            .frame(height: 48)
                    }
                }
            }

            Divider()

            // En-tête de la zone défilante
            HStack {
                Text("Prestations du mois")
                    .font(.headline)

                Spacer()

                Text("\(monthEvents.count) prestation(s)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Défilement indépendant du calendrier
            if monthEvents.isEmpty {
                EmptyState(
                    title: "Aucune prestation ce mois-ci",
                    subtitle: "Les prestations enregistrées apparaîtront ici."
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVGrid(columns: eventColumns, spacing: 12) {
                        ForEach(monthEvents) { event in
                            eventTile(event)
                        }
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
            }

            if let errorMessage = errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SSTheme.background)
        .onAppear(perform: reload)
        .sheet(isPresented: $showingAdd) {
            EventForm(initialDate: selectedDateForNewEvent) {
                title, date, venue, startTime, endTime, address, clientID, total, deposit, status in
                do {
                    try Database.shared.addEvent(
                        title: title,
                        eventDate: date,
                        venue: venue,
                        startTime: startTime,
                        endTime: endTime,
                        venueAddress: address,
                        clientID: clientID,
                        totalAmount: total,
                        deposit: deposit,
                        status: status
                    )
                    reload()
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
        .sheet(item: $selectedEvent) { event in
            EventDetailView(event: event) {
                reload()
            }
        }
    }

    // Vignette carrée interactive
    private func eventTile(_ event: MusicEvent) -> some View {
        let isSelected = highlightedEventID == event.id
        let status = event.status
        let statusText = status == "confirmed" ? "Confirmée" :
                         status == "cancelled" ? "Annulée" : "En attente"
        let statusColor: Color = status == "confirmed" ? SSTheme.success :
                                 status == "cancelled" ? .red : SSTheme.warning

        return Button {
            withAnimation(.easeInOut(duration: 0.22)) {
                highlightedEventID = event.id
            }
            selectedEvent = event
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "music.note")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(SSTheme.accent)

                    Spacer()

                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                }

                Spacer(minLength: 0)

                Text(event.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(SSTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(formattedEventDate(event.eventDate))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(SSTheme.textSecondary)
                    .lineLimit(1)

                Text(event.startTime.isEmpty ? "Horaire à définir" : event.startTime)
                    .font(.system(size: 11))
                    .foregroundColor(SSTheme.accent)

                Text(statusText)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(statusColor)
                    .lineLimit(1)
            }
            .padding(11)
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .background(SSTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(
                RoundedRectangle(cornerRadius: 13)
                    .stroke(
                        isSelected ? SSTheme.accent : SSTheme.border,
                        lineWidth: isSelected ? 1.8 : 1
                    )
            )
            .shadow(
                color: isSelected ? SSTheme.accent.opacity(0.32) : Color.clear,
                radius: isSelected ? 9 : 0,
                x: 0,
                y: 0
            )
            .scaleEffect(isSelected ? 1.015 : 1)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.22), value: isSelected)
    }

    private func formattedEventDate(_ value: String) -> String {
        guard let date = parseDate(value) else { return value }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "dd MMM"
        return formatter.string(from: date).uppercased()
    }

    private func changeMonth(_ offset: Int) {
        if let next = Calendar.current.date(byAdding: .month, value: offset, to: month) {
            month = next
            highlightedEventID = nil
        }
    }

    private func dateKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func events(on date: Date) -> [MusicEvent] {
        rows.filter { $0.eventDate == dateKey(date) }
    }

    private func parseDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    private func reload() {
        do {
            rows = try Database.shared.events()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct EventsView: View {
    @State private var rows: [MusicEvent] = []
    @State private var showingAdd = false
    @State private var selectedEvent: MusicEvent?
    @State private var eventForCharges: MusicEvent?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Prestations et réservations").font(.title2.bold())
                    Text("Mariages, soirées privées et concerts").foregroundColor(.secondary)
                }
                Spacer()
                Button { showingAdd = true } label: {
                    Label("Nouvelle prestation", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }

            if rows.isEmpty {
                EmptyState(title: "Aucune prestation enregistrée",
                           subtitle: "Créez votre première réservation pour un mariage ou une soirée.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { event in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack {
                                    Text(event.title).font(.headline).foregroundColor(SSTheme.textPrimary)
                                    Spacer()
                                    Text(event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 9).padding(.vertical, 4)
                                        .background(event.status == "confirmed" ? Color.green.opacity(0.15) : event.status == "cancelled" ? Color.red.opacity(0.12) : Color.orange.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                Text("\(event.eventDate) • \(event.startTime.isEmpty ? "Horaire non renseigné" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime)) • \(event.venue)")
                                    .font(.caption).foregroundColor(SSTheme.textSecondary)
                                HStack {
                                    Text(event.clientName.isEmpty ? "Client non précisé" : event.clientName)
                                        .foregroundColor(SSTheme.textPrimary)
                                    Spacer()
                                    Text(String(format: "Total %.2f DT  •  Acompte %.2f DT  •  Solde %.2f DT",
                                                event.totalAmount, event.deposit, event.balance))
                                        .font(.caption.monospacedDigit()).foregroundColor(SSTheme.textSecondary)
                                }
                                HStack {
                                    Spacer()
                                    Button("Détails") { selectedEvent = event }
                                        .buttonStyle(.bordered).controlSize(.small)
                                    Button("Gérer les charges") { eventForCharges = event }
                                        .buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .ssCard(padding: 0, radius: 10)
                        }
                    }
                    .padding(2)
                }
                .background(SSTheme.background)
            }
            if let errorMessage = errorMessage { Text(errorMessage).foregroundColor(.red) }
        }
        .onAppear(perform: reload)
        .sheet(isPresented: $showingAdd) {
            EventForm { title, date, venue, startTime, endTime, address, clientID, total, deposit, status in
                do {
                    try Database.shared.addEvent(title: title, eventDate: date, venue: venue,
                                                 startTime: startTime, endTime: endTime,
                                                 venueAddress: address, clientID: clientID,
                                                 totalAmount: total, deposit: deposit, status: status)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedEvent) { event in
            EventDetailView(event: event) { reload() }
        }
        .sheet(item: $eventForCharges) { event in
            EventChargesView(event: event).ssModalSurface()
        }
    }

    private func reload() {
        do {
            rows = try Database.shared.events()
            errorMessage = nil
        } catch {
            errorMessage = "Lecture des prestations impossible : \(error.localizedDescription)"
        }
    }
}

struct EventDetailView: View {
    @State var event: MusicEvent
    let onUpdated: () -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var showingEdit = false
    @State private var errorMessage: String?
    @State private var showingCancelConfirmation = false
    @State private var showingCharges = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(event.title).font(.title2.bold())
                    Text("Fiche de prestation • #\(event.id)").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }
            Divider()
            Group {
                detailLine("Date", event.eventDate)
                detailLine("Horaires", event.startTime.isEmpty ? "Non renseignés" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime))
                detailLine("Client", event.clientName.isEmpty ? "Non renseigné" : event.clientName)
                detailLine("Salle / lieu", event.venue.isEmpty ? "Non renseigné" : event.venue)
                detailLine("Adresse", event.venueAddress.isEmpty ? "Non renseignée" : event.venueAddress)
                detailLine("Artistes affectés", event.artistNames.isEmpty ? "À définir" : event.artistNames.joined(separator: ", "))
                detailLine("Statut", event.status == "confirmed" ? "Confirmée" : event.status == "cancelled" ? "Annulée" : "En attente")
            }
            Divider()
            Text("SITUATION FINANCIÈRE").font(.caption.bold()).foregroundColor(.secondary)
            HStack(spacing: 10) {
                metric("Total", event.totalAmount)
                metric("Acompte", event.deposit)
                metric("Solde", event.balance)
            }
            if let errorMessage = errorMessage { Text(errorMessage).font(.caption).foregroundColor(.red) }
            Spacer(minLength: 4)
            HStack {
                Button("Exporter le contrat PDF") { exportContract() }
                Button("Gérer les charges") {
                    showingCharges = true
                }
                .buttonStyle(.bordered)
                Spacer()
                if event.status != "cancelled" {
                    Button("Annuler la prestation") { showingCancelConfirmation = true }
                        .foregroundColor(.red)
                }
                Button("Modifier") { showingEdit = true }.buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(24)
        .frame(minWidth: 650, idealWidth: 720, minHeight: 520, idealHeight: 600)
        .ssModalSurface()
        .sheet(isPresented: $showingEdit) {
            EventEditForm(event: event) { title, date, venue, start, end, address, clientID, total, deposit, status in
                do {
                    try Database.shared.updateEvent(id: event.id, title: title, eventDate: date,
                                                    venue: venue, startTime: start, endTime: end,
                                                    venueAddress: address, clientID: clientID,
                                                    totalAmount: total, deposit: deposit, status: status)
                    if let refreshed = try Database.shared.events().first(where: { $0.id == event.id }) {
                        event = refreshed
                    }
                    onUpdated()
                    showingEdit = false
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingCharges) {
            EventChargesView(event: event).ssModalSurface()
        }
        .confirmationDialog("Annuler cette prestation ?", isPresented: $showingCancelConfirmation, titleVisibility: .visible) {
            Button("Confirmer l'annulation", role: .destructive) {
                do {
                    try Database.shared.updateEventStatus(id: event.id, status: "cancelled")
                    if let refreshed = try Database.shared.events().first(where: { $0.id == event.id }) { event = refreshed }
                    onUpdated()
                } catch { errorMessage = error.localizedDescription }
            }
            Button("Ne pas annuler", role: .cancel) {}
        } message: {
            Text("La prestation sera marquée comme annulée. Elle et ses données financières resteront dans l'historique.")
        }
    }

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).foregroundColor(.secondary).frame(width: 145, alignment: .leading)
            Text(value).frame(maxWidth: .infinity, alignment: .leading)
        }.font(.callout)
    }

    private func metric(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(String(format: "%.2f DT", value)).font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(11)
        .background(SSTheme.accentSoft).clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func exportContract() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "Contrat-SevenSkies-\(event.id).pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = ContractDocument.text(for: event,
                                         bandName: ContractSettings.bandName,
                                         terms: ContractSettings.terms)
        if !ContractDocument.writePDF(text: text, to: url) {
            errorMessage = "Export PDF impossible : le fichier n'a pas pu être créé."
        }
    }
}


// Sélecteur circulaire d'heure inspiré du cadran des alarmes iOS.
// Compatible macOS 12 / Swift 5.7 : heures 00–23 et minutes par pas de 5.
struct ClockTimeField: View {
    let title: String
    @Binding var value: String
    @State private var showingClock = false

    // Horaire vide : affiché « Non défini » ; horaire illisible (ancienne saisie) : signalé, jamais remplacé en silence.
    private var displayedTime: (text: String, isSet: Bool) {
        guard let normalized = normalizedClockTime(value) else { return ("Horaire invalide", false) }
        return normalized.isEmpty ? ("Non défini", false) : (normalized, true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Button { showingClock = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                    Text(displayedTime.text)
                        .font(.system(size: displayedTime.isSet ? 18 : 14,
                                      weight: displayedTime.isSet ? .semibold : .regular,
                                      design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(displayedTime.isSet ? SSTheme.textPrimary : SSTheme.textSecondary)
                    Image(systemName: "chevron.down").font(.caption)
                }
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(SSTheme.input)
                .cornerRadius(9)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showingClock, arrowEdge: .bottom) {
                CircularClockPicker(value: $value) { showingClock = false }
                    .frame(width: 300, height: 370)
                    .padding(16)
                    .foregroundColor(SSTheme.textPrimary)
                    .background(SSTheme.surface)
                    .environment(\.colorScheme, .light)
                    .tint(SSTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16)
                        .stroke(SSTheme.border, lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CircularClockPicker: View {
    @Binding var value: String
    let onDone: () -> Void
    @State private var hour: Int = 20
    @State private var minute: Int = 0
    @State private var selectingMinutes = false

    private var selectedValue: Int { selectingMinutes ? minute / 5 : hour }
    private var divisionCount: Int { selectingMinutes ? 12 : 24 }

    private func angle(for value: Int) -> Double {
        Double(value) * 2.0 * Double.pi / Double(divisionCount) - Double.pi / 2.0
    }

    private func updateFromDrag(_ point: CGPoint, in size: CGSize) {
        let dx = point.x - size.width / 2
        let dy = point.y - size.height / 2
        var radians = atan2(dy, dx) + Double.pi / 2
        if radians < 0 { radians += 2 * Double.pi }
        let raw = Int((radians / (2 * Double.pi) * Double(divisionCount)).rounded()) % divisionCount
        if selectingMinutes { minute = raw * 5 } else { hour = raw }
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Choisir l’heure").font(.headline)
            HStack(spacing: 8) {
                Button { selectingMinutes = false } label: {
                    Text(String(format: "%02d", hour))
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundColor(selectingMinutes ? .secondary : .white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(selectingMinutes ? Color.clear : SSTheme.accent).cornerRadius(8)
                }.buttonStyle(.plain)
                Text(":").font(.system(size: 30, weight: .semibold))
                Button { selectingMinutes = true } label: {
                    Text(String(format: "%02d", minute))
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .foregroundColor(selectingMinutes ? .white : .secondary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(selectingMinutes ? SSTheme.accent : Color.clear).cornerRadius(8)
                }.buttonStyle(.plain)
            }
            ClockDialView(hour: hour, minute: minute, selectingMinutes: selectingMinutes,
                          divisionCount: divisionCount, selectedValue: selectedValue) { point, size in
                updateFromDrag(point, in: size)
            }
            HStack {
                Button("Annuler") { onDone() }
                Spacer()
                Button(selectingMinutes ? "Terminé" : "Suivant : minutes") {
                    if selectingMinutes {
                        value = String(format: "%02d:%02d", hour, minute)
                        onDone()
                    } else {
                        selectingMinutes = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(SSTheme.accent)
            }
        }
        .padding(12)
        .background(SSTheme.surface)
        .foregroundColor(SSTheme.textPrimary)
        .onAppear {
            let parts = (normalizedClockTime(value) ?? "20:00").split(separator: ":")
            hour = Int(parts.first ?? "20") ?? 20
            minute = Int(parts.last ?? "00") ?? 0
            minute = Int((Double(minute) / 5.0).rounded()) * 5 % 60
        }
    }
}


// Cadran extrait en vues simples pour éviter le dépassement du type-checker SwiftUI.
struct ClockDialView: View {
    let hour: Int
    let minute: Int
    let selectingMinutes: Bool
    let divisionCount: Int
    let selectedValue: Int
    let onDrag: (CGPoint, CGSize) -> Void

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let radius = side * 0.40
            ZStack {
                Circle()
                    .fill(SSTheme.background)
                    .frame(width: side * 0.90, height: side * 0.90)
                ClockDialLabels(divisionCount: divisionCount, selectedValue: selectedValue,
                                selectingMinutes: selectingMinutes, center: center, radius: radius)
                ClockHandsView(hour: hour, minute: minute, center: center, radius: radius,
                               selectingMinutes: selectingMinutes)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                onDrag(gesture.location, proxy.size)
            })
        }
    }
}

struct ClockDialLabels: View {
    let divisionCount: Int
    let selectedValue: Int
    let selectingMinutes: Bool
    let center: CGPoint
    let radius: CGFloat

    private func labelPosition(_ index: Int) -> CGPoint {
        let angle = Double(index) * 2.0 * Double.pi / Double(divisionCount) - Double.pi / 2.0
        return CGPoint(x: center.x + CGFloat(cos(angle)) * radius,
                       y: center.y + CGFloat(sin(angle)) * radius)
    }

    var body: some View {
        ForEach(0..<divisionCount, id: \.self) { index in
            let label = selectingMinutes ? index * 5 : index
            Text(String(format: "%02d", label))
                .font(.system(size: selectingMinutes ? 11 : 10,
                              weight: index == selectedValue ? .bold : .medium,
                              design: .rounded))
                .foregroundColor(index == selectedValue ? SSTheme.textPrimary : SSTheme.textSecondary)
                .frame(width: 27, height: 27)
                .background(index == selectedValue ? SSTheme.accent : Color.clear)
                .clipShape(Circle())
                .position(labelPosition(index))
        }
    }
}

struct ClockHandsView: View {
    let hour: Int
    let minute: Int
    let center: CGPoint
    let radius: CGFloat
    let selectingMinutes: Bool

    private var hourEnd: CGPoint {
        let value = Double(hour % 12) + Double(minute) / 60.0
        let angle = value * 2.0 * Double.pi / 12.0 - Double.pi / 2.0
        return CGPoint(x: center.x + CGFloat(cos(angle)) * radius * 0.62,
                       y: center.y + CGFloat(sin(angle)) * radius * 0.62)
    }

    private var minuteEnd: CGPoint {
        let angle = Double(minute) * 2.0 * Double.pi / 60.0 - Double.pi / 2.0
        return CGPoint(x: center.x + CGFloat(cos(angle)) * radius * 0.88,
                       y: center.y + CGFloat(sin(angle)) * radius * 0.88)
    }

    var body: some View {
        ZStack {
            hand(to: hourEnd, color: SSTheme.accent,
                 width: selectingMinutes ? 5 : 6)
            hand(to: minuteEnd, color: SSTheme.accent,
                 width: selectingMinutes ? 4 : 3)
            Circle().fill(SSTheme.accent)
                .frame(width: 14, height: 14).position(center)
            Circle().fill(Color.white).frame(width: 5, height: 5).position(center)
        }
    }

    private func hand(to end: CGPoint, color: Color, width: CGFloat) -> some View {
        Path { path in
            path.move(to: center)
            path.addLine(to: end)
        }
        .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

struct EventEditForm: View {
    let event: MusicEvent
    let save: (String, String, String, String, String, String, Int?, Double, Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var title: String
    @State private var date: String
    @State private var venue: String
    @State private var start: String
    @State private var end: String
    @State private var address: String
    @State private var clientID: Int
    @State private var clientMode: String = "existing"
    @State private var newClientName = ""
    @State private var total: String
    @State private var deposit: String
    @State private var status: String
    @State private var clients: [(id: Int, name: String)] = []
    @State private var errorMessage: String?
    // Remboursements déjà enregistrés : le statut et l'acompte sont alors verrouillés (voir Database.updateEvent).
    @State private var hasRefunds = false

    init(event: MusicEvent, save: @escaping (String, String, String, String, String, String, Int?, Double, Double, String) -> Void) {
        self.event = event
        self.save = save
        _title = State(initialValue: event.title)
        _date = State(initialValue: event.eventDate)
        _venue = State(initialValue: event.venue)
        _start = State(initialValue: event.startTime)
        _end = State(initialValue: event.endTime)
        _address = State(initialValue: event.venueAddress)
        _clientID = State(initialValue: event.clientID ?? -1)
        _total = State(initialValue: String(format: "%.2f", event.totalAmount))
        _deposit = State(initialValue: String(format: "%.2f", event.deposit))
        _status = State(initialValue: event.status)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Modifier la prestation").ssModalTitle()

            GroupBox("Informations générales") {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Type de prestation", text: $title)
                    TextField("Date (AAAA-MM-JJ)", text: $date)
                    HStack(spacing: 14) {
                        ClockTimeField(title: "Début", value: $start)
                        ClockTimeField(title: "Fin", value: $end)
                    }
                    TextField("Salle / lieu", text: $venue)
                    TextField("Adresse complète", text: $address)
                }
            }

            GroupBox("Client") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Mode client", selection: $clientMode) {
                        Text("Client existant").tag("existing")
                        Text("Nouveau client").tag("new")
                    }
                    if clientMode == "existing" {
                        Picker("Client", selection: $clientID) {
                            Text("Non renseigné").tag(-1)
                            ForEach(clients, id: \.id) { client in
                                Text(client.name).tag(client.id)
                            }
                        }
                    } else {
                        TextField("Nom du nouveau client *", text: $newClientName)
                        Text("Le nouveau client sera ajouté au carnet et trié alphabétiquement.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }

            GroupBox("Statut et règlement") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Statut", selection: $status) {
                        Text("En attente").tag("pending")
                        Text("Confirmée").tag("confirmed")
                        Text("Annulée").tag("cancelled")
                    }
                    .disabled(hasRefunds)
                    TextField("Montant total (DT)", text: $total)
                    TextField("Acompte reçu (DT)", text: $deposit)
                        .disabled(hasRefunds)
                    if hasRefunds {
                        Label("Un remboursement a été enregistré : la prestation reste annulée et l'acompte ne se modifie plus ici.",
                              systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundColor(SSTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(.red)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    // Mêmes contrôles qu'à la création : date réelle, horaires lisibles, montants valides.
                    if let problem = eventInputError(date: date, start: start, end: end,
                                                     total: total, deposit: deposit) {
                        errorMessage = problem
                        return
                    }
                    guard let normalizedStart = normalizedClockTime(start),
                          let normalizedEnd = normalizedClockTime(end),
                          let totalValue = parsedAmount(total),
                          let depositValue = parsedAmount(deposit) else {
                        errorMessage = "Vérifiez les horaires et les montants saisis."
                        return
                    }
                    do {
                        let selectedClientID: Int?
                        if clientMode == "new" {
                            selectedClientID = try Database.shared.addOrFindClient(name: newClientName)
                        } else {
                            selectedClientID = clientID >= 0 ? clientID : nil
                        }
                        save(title.trimmingCharacters(in: .whitespacesAndNewlines),
                             date.trimmingCharacters(in: .whitespacesAndNewlines),
                             venue, normalizedStart, normalizedEnd, address,
                             selectedClientID,
                             totalValue, depositValue, status)
                        presentationMode.wrappedValue.dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date.isEmpty ||
                          (clientMode == "new" && newClientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(24).frame(width: 600)
        .ssModalSurface()
        .onAppear {
            clients = (try? Database.shared.clientChoices()) ?? []
            if event.clientID == nil { clientMode = "existing" }
            hasRefunds = ((try? Database.shared.eventRefundTotal(eventID: event.id)) ?? 0) > 0.0001
        }
    }

}

struct EventForm: View {
    let save: (String, String, String, String, String, String, Int?, Double, Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var title = "Mariage"
    @State private var date: String
    @State private var venue = ""
    @State private var startTime = "20:00"
    @State private var endTime = "01:00"
    @State private var venueAddress = ""
    @State private var clientMode = "existing"
    @State private var clientID = -1
    @State private var newClientName = ""
    @State private var total = ""
    @State private var deposit = ""
    @State private var status = "pending"
    @State private var clients: [(id: Int, name: String)] = []
    @State private var errorMessage: String?

    init(initialDate: String = ISO8601DateFormatter().string(from: Date()).components(separatedBy: "T").first ?? "",
         save: @escaping (String, String, String, String, String, String, Int?, Double, Double, String) -> Void) {
        self.save = save
        _date = State(initialValue: initialDate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nouvelle prestation").ssModalTitle()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Group {
                        Text("INFORMATIONS GÉNÉRALES")
                            .ssModalSection()
                        TextField("Type de prestation (mariage, soirée…)", text: $title)
                        TextField("Date (AAAA-MM-JJ)", text: $date)
                    }

                    Divider()

                    Group {
                        Text("HORAIRES ET LIEU")
                            .ssModalSection()
                        HStack(spacing: 14) {
                            ClockTimeField(title: "Début", value: $startTime)
                            ClockTimeField(title: "Fin", value: $endTime)
                        }
                        TextField("Salle / lieu", text: $venue)
                        TextField("Adresse complète", text: $venueAddress)
                    }

                    Divider()

                    Group {
                        Text("CLIENT ET FINANCES")
                            .ssModalSection()
                        SSDropdown(
                            title: "Mode client",
                            selection: $clientMode,
                            options: [
                                SSDropdownOption(title: "Client existant", value: "existing"),
                                SSDropdownOption(title: "Nouveau client", value: "new")
                            ]
                        )
                        if clientMode == "existing" {
                            SSDropdown(
                                title: "Client",
                                selection: $clientID,
                                options: [SSDropdownOption(title: "Non renseigné", value: -1)] + clients.map {
                                    SSDropdownOption(title: $0.name, value: $0.id)
                                }
                            )
                        } else {
                            TextField("Nom / raison sociale du nouveau client *", text: $newClientName)
                        }
                        Text("Les nouveaux clients seront ajoutés automatiquement au carnet des clients.")
                            .font(.caption).foregroundColor(.secondary)
                        TextField("Montant total (DT)", text: $total)
                        TextField("Acompte reçu (DT)", text: $deposit)
                        SSDropdown(
                            title: "Statut",
                            selection: $status,
                            options: [
                                SSDropdownOption(title: "En attente", value: "pending"),
                                SSDropdownOption(title: "Confirmée", value: "confirmed"),
                                SSDropdownOption(title: "Annulée", value: "cancelled")
                            ]
                        )
                    }
                    if let errorMessage = errorMessage {
                        Text(errorMessage).font(.caption).foregroundColor(.red)
                    }
                }
                .padding(.vertical, 8)
            }

            Divider()
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") { saveEvent() }
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date.isEmpty ||
                              (clientMode == "new" && newClientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .padding(24)
        .frame(minWidth: 560, idealWidth: 600, minHeight: 620, idealHeight: 680)
        .ssModalSurface()
        .onAppear { reloadClients() }
    }

    private func reloadClients() {
        clients = ((try? Database.shared.clientChoices()) ?? []).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private func saveEvent() {
        if let problem = eventInputError(date: date, start: startTime, end: endTime,
                                         total: total, deposit: deposit) {
            errorMessage = problem
            return
        }
        guard let normalizedStart = normalizedClockTime(startTime),
              let normalizedEnd = normalizedClockTime(endTime),
              let totalValue = parsedAmount(total),
              let depositValue = parsedAmount(deposit) else {
            errorMessage = "Vérifiez les horaires et les montants saisis."
            return
        }
        do {
            let resolvedClientID: Int?
            if clientMode == "new" {
                resolvedClientID = try Database.shared.addOrFindClient(name: newClientName)
                reloadClients()
            } else {
                resolvedClientID = clientID >= 0 ? clientID : nil
            }
            save(title.trimmingCharacters(in: .whitespacesAndNewlines),
                 date.trimmingCharacters(in: .whitespacesAndNewlines),
                 venue, normalizedStart, normalizedEnd, venueAddress,
                 resolvedClientID,
                 totalValue,
                 depositValue,
                 status)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct EventChargesView: View {
    @Environment(\.presentationMode) private var presentationMode
    let event: MusicEvent
    @State private var expenses: [EventExpense] = []
    @State private var showingExpense = false
    @State private var showingStaff = false
    @State private var showingRental = false
    @State private var showingArtist = false
    @State private var selectedFeeForPayment: EventArtistFee?
    @State private var selectedFeeForEdit: EventArtistFee?
    @State private var selectedFeeForHistory: EventArtistFee?
    @State private var artistFees: [EventArtistFee] = []
    @State private var staffLines: [EventStaffAssignment] = []
    @State private var rentalLines: [EventRental] = []
    @State private var pendingDeletion: ChargeDeletion?
    @State private var totals = (expenses: 0.0, staff: 0.0, rentals: 0.0, artists: 0.0)
    @State private var errorMessage: String?

    // Ligne de charge dont la suppression attend confirmation.
    private enum ChargeDeletion: Identifiable {
        case expense(EventExpense)
        case rental(EventRental)
        case staff(EventStaffAssignment)

        var id: String {
            switch self {
            case .expense(let item): return "expense-\(item.id)"
            case .rental(let item): return "rental-\(item.id)"
            case .staff(let item): return "staff-\(item.id)"
            }
        }

        var label: String {
            switch self {
            case .expense(let item): return "la dépense « \(item.description) »"
            case .rental(let item): return "la location « \(item.equipment) » (\(item.supplier))"
            case .staff(let item): return "l'affectation de \(item.name)"
            }
        }
    }

    private var totalCosts: Double { totals.expenses + totals.staff + totals.rentals + totals.artists }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Charges — \(event.title)").ssModalTitle()
            Text("\(event.eventDate) • \(event.startTime.isEmpty ? "Horaire non renseigné" : event.startTime + (event.endTime.isEmpty ? "" : " – " + event.endTime)) • \(event.venue)")
                .foregroundColor(.secondary)
            if !event.venueAddress.isEmpty {
                Text(event.venueAddress).font(.caption).foregroundColor(.secondary)
            }
            HStack(spacing: 10) {
                Button("Ajouter une dépense") { showingExpense = true }
                Button("Ajouter du staff") { showingStaff = true }
                Button("Location sonorisation") { showingRental = true }
                Button("Affecter un artiste") { showingArtist = true }
            }
            .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            List {
                Section("Dépenses diverses") {
                    if expenses.isEmpty {
                        Text("Aucune dépense diverse").foregroundColor(.secondary)
                    } else {
                        ForEach(expenses) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(item.description).font(.headline)
                                    Text("\(item.category) • \(item.supplier) • \(item.paymentStatus)")
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.2f DT", item.amount))
                                deleteButton(.expense(item))
                            }
                        }
                    }
                }
                Section("Cachets des artistes") {
                    if artistFees.isEmpty {
                        Text("Aucun artiste affecté à cette prestation").foregroundColor(.secondary)
                    } else {
                        ForEach(artistFees) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.artistName).font(.headline)
                                    Text(String(format: "Convenu %.2f DT • Payé %.2f DT • Reste %.2f DT",
                                                item.agreedFee, item.paidAmount, item.remaining))
                                        .font(.caption).foregroundColor(.secondary)
                                    if item.overpayment > 0.009 {
                                        Label(String(format: "Trop-perçu %.2f DT", item.overpayment),
                                              systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(SSTheme.warning)
                                    }
                                }
                                Spacer()
                                Button("Modifier") { selectedFeeForEdit = item }
                                    .buttonStyle(.bordered)
                                Button("Paiement") { selectedFeeForPayment = item }
                                    .buttonStyle(.bordered)
                                Button("Historique") { selectedFeeForHistory = item }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }
                Section("Personnel") {
                    if staffLines.isEmpty {
                        Text("Aucun membre du personnel affecté").foregroundColor(.secondary)
                    } else {
                        ForEach(staffLines) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.name).font(.headline)
                                    Text([item.role, item.staffType == "permanent" ? "Permanent" : "Occasionnel"]
                                            .filter { !$0.isEmpty }.joined(separator: " • "))
                                        .font(.caption).foregroundColor(.secondary)
                                    Text(String(format: "Convenu %.2f DT • Payé %.2f DT", item.agreedFee, item.paidAmount))
                                        .font(.caption).foregroundColor(.secondary)
                                    if item.overpayment > 0.009 {
                                        Label(String(format: "Trop-perçu %.2f DT", item.overpayment),
                                              systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
                                    }
                                }
                                Spacer()
                                if item.paidAmount > 0.0001 {
                                    Text("Versements dans Rémunérations")
                                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                                } else {
                                    deleteButton(.staff(item))
                                }
                            }
                        }
                    }
                }
                Section("Locations de matériel") {
                    if rentalLines.isEmpty {
                        Text("Aucune location enregistrée").foregroundColor(.secondary)
                    } else {
                        ForEach(rentalLines) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.equipment).font(.headline)
                                    Text(item.supplier + String(format: " • location %.2f + livraison %.2f + installation %.2f DT",
                                                item.rentalAmount, item.deliveryAmount, item.installationAmount))
                                        .font(.caption).foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.2f DT", item.total))
                                deleteButton(.rental(item))
                            }
                        }
                    }
                }
                Section("Récapitulatif") {
                    HStack { Text("Cachets artistes"); Spacer(); Text(String(format: "%.2f DT", totals.artists)) }
                    HStack { Text("Dépenses diverses"); Spacer(); Text(String(format: "%.2f DT", totals.expenses)) }
                    HStack { Text("Staff"); Spacer(); Text(String(format: "%.2f DT", totals.staff)) }
                    HStack { Text("Locations"); Spacer(); Text(String(format: "%.2f DT", totals.rentals)) }
                    HStack {
                        Text("Total des charges").bold()
                        Spacer()
                        Text(String(format: "%.2f DT", totalCosts)).bold()
                    }
                    HStack {
                        Text("Résultat opérationnel provisoire")
                        Spacer()
                        Text(String(format: "%.2f DT", event.totalAmount - totalCosts))
                            .foregroundColor(event.totalAmount - totalCosts >= 0 ? .green : .red)
                    }
                }
            }
            .listStyle(.inset)
            .background(SSTheme.surface)
            .cornerRadius(10)
            if let errorMessage = errorMessage { Text(errorMessage).font(.system(size: 13)).foregroundColor(SSTheme.danger) }
            HStack {
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
            }
        }
        .padding(24).frame(minWidth: 760, minHeight: 560)
        .onAppear(perform: reload)
        .sheet(isPresented: $showingExpense) {
            ExpenseForm { category, description, supplier, amount, status in
                do {
                    try Database.shared.addExpense(eventID: event.id, category: category,
                        description: description, supplier: supplier, amount: amount, paymentStatus: status)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingStaff) {
            StaffExpenseForm { name, role, type, fee in
                do {
                    try Database.shared.addStaffExpense(eventID: event.id, name: name,
                        role: role, staffType: type, fee: fee)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingRental) {
            RentalForm { supplier, equipment, rental, delivery, installation in
                do {
                    try Database.shared.addRentalExpense(eventID: event.id, supplier: supplier,
                        equipment: equipment, rental: rental, delivery: delivery, installation: installation)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(isPresented: $showingArtist) {
            ArtistFeeForm { artistID, artistName, defaultFee, agreedFee, paidAmount in
                do {
                    try Database.shared.addArtistFee(eventID: event.id, artistID: artistID,
                        artistName: artistName, defaultFee: defaultFee,
                        agreedFee: agreedFee, paidAmount: paidAmount)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedFeeForPayment) { fee in
            ArtistFeePaymentForm(fee: fee) { paymentAmount, note in
                do {
                    try Database.shared.updateArtistFeePayment(id: fee.id,
                        paymentAmount: paymentAmount, note: note)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedFeeForEdit) { fee in
            ArtistFeeEditForm(fee: fee) { newFee, note in
                do {
                    try Database.shared.updateArtistAgreedFee(id: fee.id, newFee: newFee, note: note)
                    reload()
                } catch { errorMessage = error.localizedDescription }
            }
        }
        .sheet(item: $selectedFeeForHistory) { fee in
            ArtistFeeHistoryView(fee: fee).ssModalSurface()
        }
        .alert(item: $pendingDeletion) { deletion in
            Alert(title: Text("Supprimer cette ligne ?"),
                  message: Text("Vous allez supprimer \(deletion.label). Cette suppression est définitive."),
                  primaryButton: .destructive(Text("Supprimer")) { performDeletion(deletion) },
                  secondaryButton: .cancel(Text("Annuler")))
        }
    }

    private func deleteButton(_ deletion: ChargeDeletion) -> some View {
        Button { pendingDeletion = deletion } label: {
            Image(systemName: "trash").foregroundColor(SSTheme.danger)
        }
        .buttonStyle(.borderless)
        .help("Supprimer cette ligne")
    }

    private func performDeletion(_ deletion: ChargeDeletion) {
        do {
            switch deletion {
            case .expense(let item): try Database.shared.deleteExpense(id: item.id)
            case .rental(let item): try Database.shared.deleteRental(id: item.id)
            case .staff(let item): try Database.shared.deleteStaffAssignment(id: item.id)
            }
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
        reload()
    }

    private func reload() {
        do {
            expenses = try Database.shared.expenses(eventID: event.id)
            artistFees = try Database.shared.eventArtistFees(eventID: event.id)
            staffLines = try Database.shared.staffAssignments(eventID: event.id)
            rentalLines = try Database.shared.rentals(eventID: event.id)
        } catch {
            errorMessage = "Lecture des charges impossible : \(error.localizedDescription)"
        }
        totals = Database.shared.eventCostTotals(eventID: event.id)
    }
}

struct ArtistFeeForm: View {
    let save: (Int, String, Double, Double, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var artists: [Artist] = []
    @State private var selectedArtistID = 0
    @State private var agreedFee = ""
    @State private var paidAmount = "0"
    @State private var confirmingOverpayment = false

    private var selectedArtist: Artist? { artists.first(where: { $0.id == selectedArtistID }) }
    private var agreedValue: Double? { parsedAmount(agreedFee, allowEmpty: false) }
    private var paidValue: Double? { parsedAmount(paidAmount) }
    private var excess: Double {
        guard let agreed = agreedValue, let paid = paidValue else { return 0 }
        return max(0, paid - agreed)
    }
    private var canSave: Bool { selectedArtist != nil && agreedValue != nil && paidValue != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Affecter un artiste").font(.title2.bold())
            if artists.isEmpty {
                Text("Ajoutez d'abord un artiste dans le menu Artistes.")
                    .foregroundColor(.secondary)
            } else {
                Picker("Artiste", selection: $selectedArtistID) {
                    ForEach(artists) { artist in
                        Text(artist.name).tag(artist.id)
                    }
                }
                if let artist = selectedArtist {
                    Text(String(format: "Cachet habituel : %.2f DT", artist.fee))
                        .font(.caption).foregroundColor(.secondary)
                }
                TextField("Cachet convenu pour cet événement (DT)", text: $agreedFee)
                TextField("Montant déjà payé (DT)", text: $paidAmount)
                if agreedValue == nil || paidValue == nil {
                    Text("Montant invalide : saisissez des nombres positifs.")
                        .font(.caption).foregroundColor(SSTheme.danger)
                }
                SSOverpaymentNotice(excess: excess,
                    detail: "Le montant déjà payé dépasse le cachet convenu. Il sera enregistré après confirmation.")
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    if excess > 0.009 { confirmingOverpayment = true } else { commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSave)
            }
        }
        .padding(24).frame(width: 460)
        .ssModalSurface()
        .alert("Enregistrer un trop-perçu ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer le trop-perçu") { commit() }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Le montant déjà payé dépasse de %.2f DT le cachet convenu.", excess))
        }
        .onAppear {
            artists = (try? Database.shared.artistChoices()) ?? []
            if let first = artists.first {
                selectedArtistID = first.id
                agreedFee = String(format: "%.2f", first.fee)
            }
        }
    }

    private func commit() {
        guard let artist = selectedArtist, let agreed = agreedValue, let paid = paidValue else { return }
        save(artist.id, artist.name, artist.fee, agreed, paid)
        presentationMode.wrappedValue.dismiss()
    }
}

struct ArtistFeeEditForm: View {
    let fee: EventArtistFee
    let save: (Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amount = ""
    @State private var note = ""
    @State private var confirmingOverpayment = false

    private var newFee: Double? { parsedAmount(amount, allowEmpty: false) }
    private var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    // Trop-perçu qui résulterait du nouveau cachet, au-delà de celui qui existe déjà.
    private var resultingExcess: Double {
        guard let value = newFee else { return 0 }
        return max(0, fee.paidAmount - value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Modifier le cachet — \(fee.artistName)").font(.title2.bold())
            Text(String(format: "Ancien cachet : %.2f DT • Déjà payé : %.2f DT", fee.agreedFee, fee.paidAmount))
                .foregroundColor(.secondary)
            TextField("Nouveau cachet convenu (DT)", text: $amount)
            TextField("Motif de la modification *", text: $note)
            if newFee == nil {
                Text("Cachet invalide : saisissez un nombre positif.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            } else if !hasNote {
                Text("Le motif est obligatoire : il est conservé dans l'historique du cachet.")
                    .font(.caption).foregroundColor(SSTheme.textSecondary)
            }
            SSOverpaymentNotice(excess: resultingExcess,
                detail: "Le nouveau cachet est inférieur aux sommes déjà versées. La différence apparaîtra comme trop-perçu.")
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    if resultingExcess > fee.overpayment + 0.009 { confirmingOverpayment = true } else { commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(newFee == nil || !hasNote)
            }
        }
        .padding(24).frame(width: 440)
        .ssModalSurface()
        .alert("Créer un trop-perçu ?", isPresented: $confirmingOverpayment) {
            Button("Confirmer le nouveau cachet") { commit() }
            Button("Corriger", role: .cancel) {}
        } message: {
            Text(String(format: "Avec ce cachet, l'artiste aura reçu %.2f DT de plus que le montant convenu.", resultingExcess))
        }
        .onAppear { amount = String(format: "%.2f", fee.agreedFee) }
    }

    private func commit() {
        guard let value = newFee, hasNote else { return }
        save(value, note.trimmingCharacters(in: .whitespacesAndNewlines))
        presentationMode.wrappedValue.dismiss()
    }
}

struct ArtistFeeHistoryView: View {
    @Environment(\.presentationMode) private var presentationMode
    let fee: EventArtistFee
    @State private var rows: [ArtistFeeHistoryEntry] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Historique — \(fee.artistName)").font(.title2.bold())
            Text(String(format: "Cachet actuel : %.2f DT • Payé : %.2f DT • Reste : %.2f DT",
                        fee.agreedFee, fee.paidAmount, fee.remaining))
                .font(.caption).foregroundColor(.secondary)
            if fee.overpayment > 0.009 {
                Label(String(format: "Trop-perçu : %.2f DT", fee.overpayment), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
            }
            if rows.isEmpty {
                Text("Aucun mouvement enregistré pour le moment.")
                    .foregroundColor(.secondary)
            } else {
                List(rows) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.entryType).font(.headline)
                            Text([row.createdAt, row.note].filter { !$0.isEmpty }.joined(separator: " • "))
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text(String(format: "%+.2f DT", row.amount))
                            .monospacedDigit()
                    }
                }
            }
            HStack { Spacer(); Button("Fermer") { presentationMode.wrappedValue.dismiss() } }
        }
        .padding(20).frame(minWidth: 560, minHeight: 380)
        .onAppear { rows = (try? Database.shared.artistFeeHistory(id: fee.id)) ?? [] }
    }
}

struct ArtistFeePaymentForm: View {
    let fee: EventArtistFee
    let save: (Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var paymentAmount = ""
    @State private var note = ""
    @State private var confirmingOverpayment = false

    private var enteredAmount: Double? { parsedAmount(paymentAmount, allowEmpty: false) }
    private var remaining: Double { max(0, fee.agreedFee - fee.paidAmount) }
    private var isValid: Bool {
        guard let amount = enteredAmount else { return false }
        return amount > 0
    }
    // Part du versement qui dépasse le reste à payer (même règle que le module Rémunérations).
    private var excess: Double {
        guard let amount = enteredAmount else { return 0 }
        return max(0, amount - remaining)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enregistrer un versement — \(fee.artistName)").font(.title2.bold())
            Text(String(format: "Cachet convenu : %.2f DT", fee.agreedFee))
                .foregroundColor(.secondary)
            Text(String(format: "Déjà payé : %.2f DT", fee.paidAmount))
                .foregroundColor(.secondary)
            Text(String(format: "Reste à payer : %.2f DT", remaining))
                .fontWeight(.semibold)
            TextField("Montant du nouveau versement (DT)", text: $paymentAmount)
            TextField("Note / mode de paiement (facultatif)", text: $note)
            Text("Saisissez uniquement le montant que vous versez maintenant.")
                .font(.caption).foregroundColor(.secondary)
            SSOverpaymentNotice(excess: excess)
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    if excess > 0.009 { confirmingOverpayment = true } else { commit() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValid)
            }
        }
        .padding(24).frame(width: 440)
        .ssModalSurface()
        .alert("Verser plus que le reste à payer ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer le trop-perçu") { commit() }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Ce versement dépasse le reste à payer de %.2f DT. L'excédent sera enregistré comme trop-perçu.", excess))
        }
        .onAppear { paymentAmount = remaining > 0.009 ? String(format: "%.2f", remaining) : "" }
    }

    private func commit() {
        guard let amount = enteredAmount, amount > 0 else { return }
        save(amount, note)
        presentationMode.wrappedValue.dismiss()
    }
}

struct ExpenseForm: View {
    let save: (String, String, String, Double, String) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var category = "Transport"
    @State private var description = ""
    @State private var supplier = ""
    @State private var amount = ""
    @State private var status = "pending"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nouvelle dépense").font(.title2.bold())
            Picker("Catégorie", selection: $category) {
                ForEach(["Transport", "Repas", "Hébergement", "Communication", "Sous-traitance", "Autre"], id: \.self) { Text($0) }
            }
            TextField("Description", text: $description)
            TextField("Fournisseur", text: $supplier)
            TextField("Montant (DT)", text: $amount)
            Picker("Paiement", selection: $status) {
                Text("En attente").tag("pending")
                Text("Payé").tag("paid")
                Text("Partiellement payé").tag("partial")
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let value = parsedAmount(amount, allowEmpty: false), value > 0 else { return }
                    save(category, description, supplier, value, status)
                    presentationMode.wrappedValue.dismiss()
                }.disabled(description.trimmingCharacters(in: .whitespaces).isEmpty || (parsedAmount(amount, allowEmpty: false) ?? 0) <= 0)
            }
        }.padding(24).frame(width: 420)
        .ssModalSurface()
    }
}

struct StaffExpenseForm: View {
    let save: (String, String, String, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var name = ""
    @State private var role = ""
    @State private var type = "occasional"
    @State private var fee = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Affecter un membre du staff").font(.title2.bold())
            TextField("Nom complet", text: $name)
            TextField("Fonction (sonorisation, matériel, manutention…)", text: $role)
            Picker("Type de collaboration", selection: $type) {
                Text("Permanent").tag("permanent")
                Text("Occasionnel").tag("occasional")
            }
            TextField("Rémunération (DT)", text: $fee)
            if parsedAmount(fee) == nil {
                Text("Rémunération invalide : saisissez un nombre positif.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard let feeValue = parsedAmount(fee) else { return }
                    save(name, role, type, feeValue)
                    presentationMode.wrappedValue.dismiss()
                }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || parsedAmount(fee) == nil)
            }
        }.padding(24).frame(width: 420)
        .ssModalSurface()
    }
}

struct RentalForm: View {
    let save: (String, String, Double, Double, Double) -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var supplier = ""
    @State private var equipment = "Sonorisation complète"
    @State private var rental = ""
    @State private var delivery = "0"
    @State private var installation = "0"
    private func number(_ value: String) -> Double {
        parsedAmount(value) ?? 0
    }
    // Une saisie illisible n'est plus convertie en 0 en silence : l'enregistrement est bloqué.
    private var hasInvalidAmount: Bool {
        parsedAmount(rental) == nil || parsedAmount(delivery) == nil || parsedAmount(installation) == nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Location externe de sonorisation").font(.title2.bold())
            TextField("Prestataire / fournisseur", text: $supplier)
            TextField("Matériel loué", text: $equipment)
            TextField("Prix de location (DT)", text: $rental)
            TextField("Livraison (DT)", text: $delivery)
            TextField("Installation (DT)", text: $installation)
            Text("Total location : \(String(format: "%.2f DT", number(rental) + number(delivery) + number(installation)))")
                .font(.headline).foregroundColor(.teal)
            if hasInvalidAmount {
                Text("Un des montants est invalide : saisissez des nombres positifs.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") {
                    guard !hasInvalidAmount else { return }
                    save(supplier, equipment, number(rental), number(delivery), number(installation))
                    presentationMode.wrappedValue.dismiss()
                }.disabled(supplier.trimmingCharacters(in: .whitespaces).isEmpty || number(rental) <= 0 || hasInvalidAmount)
            }
        }.padding(24).frame(width: 440)
        .ssModalSurface()
    }
}

struct EmptyState: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray").font(.system(size: 34)).foregroundColor(.secondary)
            Text(title).font(.headline)
            Text(subtitle).font(.callout).foregroundColor(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct RemunerationView: View {
    @State private var rows: [RemunerationRecord] = []
    @State private var selectedRecord: RemunerationRecord?
    @State private var historyRecord: RemunerationRecord?
    @State private var showBatchPayment = false
    @State private var errorMessage: String?

    private var totalDue: Double { rows.reduce(0) { $0 + $1.agreedFee } }
    private var totalPaid: Double { rows.reduce(0) { $0 + $1.paidAmount } }
    private var totalRemaining: Double { rows.reduce(0) { $0 + $1.remaining } }
    // Trop-perçus (option A) : affichés à part, jamais déduits en silence du reste à payer des autres personnes.
    private var totalOverpaid: Double { rows.reduce(0) { $0 + $1.overpayment } }
    private var overpaidCount: Int { rows.filter { $0.overpayment > 0.009 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Rémunérations").font(.title2.bold())
                    Text("Suivi des cachets et versements par prestation")
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Button("Paiement groupé") { showBatchPayment = true }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!rows.contains(where: { $0.remaining > 0.009 }))
                    .sheet(isPresented: $showBatchPayment, onDismiss: reload) {
                        RemunerationBatchPaymentForm(records: rows.filter { $0.remaining > 0.009 }) { items in
                            try Database.shared.recordRemunerationBatchPayments(items)
                        }
                        .ssModalSurface()
                    }
                Button(action: reload) { Label("Actualiser", systemImage: "arrow.clockwise") }
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                FinanceMetric(title: "Total convenu", value: totalDue, tint: .blue)
                FinanceMetric(title: "Total déjà payé", value: totalPaid, tint: SSTheme.success)
                FinanceMetric(title: "Reste à payer", value: totalRemaining, tint: SSTheme.warning)
            }
            if totalOverpaid > 0.009 {
                Label(String(format: "Trop-perçus enregistrés : %.2f DT (%ld rémunération(s)). Ils sont inclus dans « Total déjà payé » et ne réduisent pas le reste à payer.",
                             totalOverpaid, overpaidCount),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundColor(SSTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).foregroundColor(SSTheme.danger)
            }
            if rows.isEmpty {
                EmptyState(title: "Aucune rémunération enregistrée",
                           subtitle: "Les cachets des artistes et les affectations du staff apparaîtront ici.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(rows) { item in
                            remunerationRow(item)
                        }
                    }.padding(2)
                }
            }
        }
        .onAppear(perform: reload)
        .sheet(item: $selectedRecord, onDismiss: reload) { item in
            RemunerationPaymentForm(record: item) { amount, note in
                if item.source == "artist" {
                    try Database.shared.updateArtistFeePayment(id: item.sourceID, paymentAmount: amount, note: note)
                } else {
                    try Database.shared.updateStaffPayment(eventStaffID: item.sourceID, paymentAmount: amount, note: note)
                }
            }
            .ssModalSurface()
        }
        .sheet(item: $historyRecord, onDismiss: reload) { item in
            RemunerationHistoryView(record: item)
                .ssModalSurface()
        }
    }

    private func remunerationRow(_ item: RemunerationRecord) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.personName).font(.headline)
                    Text([item.role, item.eventTitle, item.eventDate].filter { !$0.isEmpty }.joined(separator: " • "))
                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                }
                Spacer()
                Text(item.source == "artist" ? "ARTISTE" : "STAFF")
                    .font(.system(size: 9, weight: .bold)).foregroundColor(SSTheme.accent)
            }
            HStack {
                Text(String(format: "Convenu %.2f DT", item.agreedFee))
                Text("•")
                Text(String(format: "Payé %.2f DT", item.paidAmount))
                Text("•")
                if item.overpayment > 0.009 {
                    Text(String(format: "Trop-perçu %.2f DT", item.overpayment))
                        .foregroundColor(SSTheme.warning)
                } else {
                    Text(String(format: "Reste %.2f DT", item.remaining))
                        .foregroundColor(item.remaining > 0.009 ? SSTheme.warning : SSTheme.success)
                }
                Spacer()
                Button("Historique") { historyRecord = item }
                    .buttonStyle(.bordered).controlSize(.small)
                if item.remaining > 0.009 {
                    Button("Enregistrer un versement") { selectedRecord = item }
                        .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                } else if item.overpayment > 0.009 {
                    Label("Trop-perçu", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundColor(SSTheme.warning)
                } else {
                    Label("Réglé", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundColor(SSTheme.success)
                }
            }
            .font(.caption.monospacedDigit())
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private func reload() {
        do {
            rows = try Database.shared.remunerationRecords()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RemunerationBatchPaymentForm: View {
    let records: [RemunerationRecord]
    let onSave: ([RemunerationBatchPayment]) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amounts: [String: String] = [:]
    @State private var note = "Paiement groupé"
    @State private var errorMessage: String?
    @State private var confirmingOverpayment = false

    private func enteredAmount(for record: RemunerationRecord) -> Double? {
        guard let raw = amounts[record.id] else { return nil }
        return parsedAmount(raw, allowEmpty: false)
    }

    private var payments: [RemunerationBatchPayment] {
        records.compactMap { record in
            guard let value = enteredAmount(for: record), value > 0 else { return nil }
            return RemunerationBatchPayment(id: record.id, source: record.source,
                sourceID: record.sourceID, amount: value, note: note.isEmpty ? "Paiement groupé" : note)
        }
    }

    private var invalidAmountExists: Bool {
        records.contains { record in
            guard let raw = amounts[record.id], !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
            guard let value = parsedAmount(raw, allowEmpty: false) else { return true }
            return value <= 0
        }
    }

    // Trop-perçu créé par la ligne saisie (option A : accepté après confirmation).
    private func excess(for record: RemunerationRecord) -> Double {
        guard let value = enteredAmount(for: record) else { return 0 }
        return max(0, value - record.remaining)
    }
    private var overpaidLines: [RemunerationRecord] { records.filter { excess(for: $0) > 0.009 } }
    private var totalExcess: Double { records.reduce(0) { $0 + excess(for: $1) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paiement groupé").font(.title2.bold())
            Text("Saisissez un montant pour chaque personne à payer. Laissez les autres lignes vides.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(records) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(record.personName).font(.subheadline.weight(.semibold))
                                    Text("\(record.source == "artist" ? "Artiste" : "Staff") • \(record.eventTitle)")
                                        .font(.caption).foregroundColor(SSTheme.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "Solde %.2f DT", record.remaining))
                                    .font(.caption.monospacedDigit()).foregroundColor(SSTheme.warning)
                            }
                            TextField("Montant à verser (DT)", text: amountBinding(for: record))
                            SSOverpaymentNotice(excess: excess(for: record))
                        }
                        .padding(10).ssCard(padding: 0, radius: 9)
                    }
                }
            }
            TextField("Note commune / mode de paiement", text: $note)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Text("Total à verser : \(String(format: "%.2f", payments.reduce(0) { $0 + $1.amount })) DT")
                    .font(.subheadline.bold())
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer les versements") { save() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(payments.isEmpty || invalidAmountExists)
            }
        }
        .padding(22).frame(width: 560, height: 560)
        .alert("Enregistrer des trop-perçus ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer les versements") { commit() }
            Button("Corriger les montants", role: .cancel) {}
        } message: {
            Text("\(overpaidLines.count) versement(s) dépassent le reste à payer, pour un trop-perçu total de "
                 + String(format: "%.2f DT", totalExcess)
                 + " : " + overpaidLines.map { $0.personName }.joined(separator: ", ") + ".")
        }
        .onAppear {
            amounts = Dictionary(uniqueKeysWithValues: records.map { ($0.id, "") })
        }
    }

    private func amountBinding(for record: RemunerationRecord) -> Binding<String> {
        Binding(get: { amounts[record.id] ?? "" }, set: { amounts[record.id] = $0 })
    }

    private func save() {
        guard !payments.isEmpty, !invalidAmountExists else {
            errorMessage = "Vérifiez les montants saisis avant de continuer."
            return
        }
        if !overpaidLines.isEmpty {
            confirmingOverpayment = true
        } else {
            commit()
        }
    }

    private func commit() {
        do {
            try onSave(payments)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RemunerationHistoryView: View {
    let record: RemunerationRecord
    @Environment(\.presentationMode) private var presentationMode
    @State private var entries: [RemunerationHistoryEntry] = []
    @State private var errorMessage: String?
    @State private var showingCorrection = false
    // Corrections enregistrées depuis l'ouverture de cette fenêtre (le record reçu est une copie figée).
    @State private var correctionDelta: Double = 0

    private var historyTotal: Double { entries.reduce(0) { $0 + $1.amount } }
    private var currentPaid: Double { record.paidAmount + correctionDelta }
    private var currentOverpayment: Double { max(0, currentPaid - record.agreedFee) }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Historique des versements").font(.title2.bold())
            Text(record.personName).font(.headline)
            Text("\(record.eventTitle) • \(record.eventDate)")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Total enregistré").font(.caption).foregroundColor(SSTheme.textSecondary)
                    Text(String(format: "%.2f DT", historyTotal)).font(.title3.bold())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("Cachet convenu").font(.caption).foregroundColor(SSTheme.textSecondary)
                    Text(String(format: "%.2f DT", record.agreedFee)).font(.title3.bold())
                }
            }
            if currentOverpayment > 0.009 {
                Label(String(format: "Trop-perçu : %.2f DT versés au-delà du montant convenu.", currentOverpayment),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
            }
            Divider()
            if let errorMessage = errorMessage {
                Text(errorMessage).foregroundColor(SSTheme.danger)
            } else if entries.isEmpty {
                EmptyState(title: "Aucun versement", subtitle: "Aucun paiement n'est encore enregistré pour cette rémunération.")
                    .frame(height: 130)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(entries) { entry in
                            HStack(alignment: .top, spacing: 12) {
                                // Les corrections ont un identifiant négatif (voir remunerationPaymentHistory).
                                Image(systemName: entry.id < 0 ? "arrow.uturn.backward.circle" : "banknote")
                                    .foregroundColor(entry.id < 0 ? SSTheme.warning : SSTheme.success)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.note.isEmpty ? "Versement" : entry.note).font(.subheadline.weight(.semibold))
                                    Text(entry.paidAt).font(.caption).foregroundColor(SSTheme.textSecondary)
                                }
                                Spacer()
                                Text(String(format: "%.2f DT", entry.amount))
                                    .font(.subheadline.monospacedDigit().bold())
                            }
                            .padding(11)
                            .ssCard(padding: 0, radius: 9)
                        }
                    }
                }
            }
            HStack {
                Button("Corriger un versement") { showingCorrection = true }
                    .buttonStyle(.bordered)
                    .help("Ajoute une correction tracée (positive ou négative) sans effacer l'historique.")
                Spacer()
                Button("Fermer") { presentationMode.wrappedValue.dismiss() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
            }
        }
        .padding(22).frame(width: 520, height: 460)
        .onAppear(perform: loadHistory)
        .sheet(isPresented: $showingCorrection) {
            RemunerationCorrectionForm(personName: record.personName, currentPaid: currentPaid,
                                       agreedFee: record.agreedFee) { amount, note in
                try Database.shared.correctRemunerationPayment(source: record.source, sourceID: record.sourceID,
                                                               amount: amount, note: note)
                correctionDelta += amount
                loadHistory()
            }
            .ssModalSurface()
        }
    }

    private func loadHistory() {
        do {
            entries = try Database.shared.remunerationPaymentHistory(source: record.source, sourceID: record.sourceID)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// Correction tracée d'un versement : montant signé (négatif pour retirer une somme saisie à tort), motif obligatoire.
struct RemunerationCorrectionForm: View {
    let personName: String
    let currentPaid: Double
    let agreedFee: Double
    let onSave: (Double, String) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amountText = ""
    @State private var note = ""
    @State private var errorMessage: String?
    @State private var confirming = false

    // Montant signé : "-50", "-50,5", "+20" ou "20".
    private var amount: Double? {
        let cleaned = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "+", with: "")
        guard let value = Double(cleaned), value.isFinite, abs(value) > 0.0001 else { return nil }
        return value
    }
    private var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var resultingPaid: Double? { amount.map { currentPaid + $0 } }
    private var isValid: Bool {
        guard let paid = resultingPaid else { return false }
        return hasNote && paid >= -0.0001
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Corriger un versement — \(personName)").font(.title2.bold())
            Text(String(format: "Déjà payé : %.2f DT • Montant convenu : %.2f DT", currentPaid, agreedFee))
                .foregroundColor(SSTheme.textSecondary)
            TextField("Montant de la correction (DT), ex. -50 pour retirer 50", text: $amountText)
            TextField("Motif de la correction *", text: $note)
            Text("Rien n'est effacé : la correction s'ajoute à l'historique avec son motif.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            if let paid = resultingPaid {
                if paid < -0.0001 {
                    Text(String(format: "Impossible : le montant payé deviendrait négatif (%.2f DT).", paid))
                        .font(.caption).foregroundColor(SSTheme.danger)
                } else {
                    Text(String(format: "Après correction : payé %.2f DT, ", paid)
                         + (paid > agreedFee + 0.009
                                ? String(format: "trop-perçu %.2f DT", paid - agreedFee)
                                : String(format: "reste à payer %.2f DT", max(0, agreedFee - paid))))
                        .font(.callout.weight(.semibold))
                }
            } else if !amountText.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Montant invalide : saisissez un nombre différent de zéro, par exemple -50.")
                    .font(.caption).foregroundColor(SSTheme.danger)
            }
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer la correction") { confirming = true }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!isValid)
            }
        }
        .padding(24).frame(width: 480)
        .alert("Enregistrer cette correction ?", isPresented: $confirming) {
            Button("Enregistrer") { save() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(String(format: "Correction de %+.2f DT pour ", amount ?? 0)
                 + personName + ". Elle restera visible dans l'historique.")
        }
    }

    private func save() {
        guard let value = amount, isValid else { return }
        do {
            try onSave(value, note.trimmingCharacters(in: .whitespacesAndNewlines))
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct RemunerationPaymentForm: View {
    let record: RemunerationRecord
    let onSave: (Double, String) throws -> Void
    @Environment(\.presentationMode) private var presentationMode
    @State private var amountText = ""
    @State private var note = ""
    @State private var errorMessage: String?
    @State private var confirmingOverpayment = false

    private var amount: Double? { parsedAmount(amountText, allowEmpty: false) }
    private var isValid: Bool {
        guard let amount = amount else { return false }
        return amount > 0
    }
    // Part du versement qui dépasse le reste à payer (option A : acceptée après confirmation).
    private var excess: Double {
        guard let amount = amount else { return 0 }
        return max(0, amount - record.remaining)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Versement — \(record.personName)").font(.title2.bold())
            Text("\(record.eventTitle) • \(record.eventDate)")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text(String(format: "Montant convenu : %.2f DT", record.agreedFee))
            Text(String(format: "Déjà payé : %.2f DT", record.paidAmount))
            Text(String(format: "Reste à payer : %.2f DT", record.remaining))
                .fontWeight(.semibold).foregroundColor(SSTheme.warning)
            TextField("Montant versé maintenant (DT)", text: $amountText)
            TextField("Note / mode de paiement (facultatif)", text: $note)
            SSOverpaymentNotice(excess: excess)
            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }
            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Enregistrer") { save() }
                    .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                    .disabled(!isValid)
            }
        }
        .padding(24).frame(width: 460)
        .ssModalSurface()
        .alert("Verser plus que le reste à payer ?", isPresented: $confirmingOverpayment) {
            Button("Enregistrer le trop-perçu") { commit() }
            Button("Corriger le montant", role: .cancel) {}
        } message: {
            Text(String(format: "Ce versement dépasse le reste à payer de %.2f DT. L'excédent sera enregistré comme trop-perçu.", excess))
        }
        .onAppear { amountText = String(format: "%.2f", record.remaining) }
    }

    private func save() {
        guard amount != nil, isValid else {
            errorMessage = "Saisissez un montant valide, supérieur à zéro."
            return
        }
        if excess > 0.009 {
            confirmingOverpayment = true
        } else {
            commit()
        }
    }

    private func commit() {
        guard let value = amount, isValid else { return }
        do {
            try onSave(value, note.isEmpty ? "Versement enregistré" : note)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct FinanceView: View {
    @State private var rows: [MusicEvent] = []
    @State private var errorMessage: String?
    @State private var refundEvent: MusicEvent?
    @State private var refundTotal: Double = 0

    private var activeRows: [MusicEvent] {
        rows.filter { $0.status != "cancelled" }
    }

    private var revenue: Double {
        activeRows.reduce(0) { $0 + $1.totalAmount }
    }

    private var deposits: Double {
        rows.reduce(0) { $0 + $1.deposit }
    }

    private var balances: Double {
        activeRows.reduce(0) { $0 + $1.balance }
    }

    private var expenses: Double {
        rows.reduce(0) { partial, event in
            let costs = Database.shared.eventCostTotals(eventID: event.id)
            // Même périmètre que l'écran Charges : cachets artistes inclus.
            return partial + costs.expenses + costs.staff + costs.rentals + costs.artists
        }
    }

    private var operatingResult: Double {
        revenue - expenses
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            headerSection
            metricsSection
            detailSection
            footerSection
        }
        .onAppear(perform: reload)
        .sheet(item: $refundEvent, onDismiss: reload) { event in
            RefundFormView(event: event) { amount, note in
                try Database.shared.addEventRefund(eventID: event.id, amount: amount, note: note)
            }
            .ssModalSurface()
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Vue financière").font(.title2.bold())
                Text("Synthèse des prestations enregistrées")
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button(action: reload) {
                Label("Actualiser", systemImage: "arrow.clockwise")
            }
        }
    }

    private var metricsSection: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
                GridItem(.flexible())
            ],
            spacing: 12
        ) {
            FinanceMetric(title: "Chiffre d'affaires prévu", value: revenue, tint: .blue)
            FinanceMetric(title: "Acomptes conservés", value: deposits, tint: .teal)
            FinanceMetric(title: "Remboursements effectués", value: refundTotal, tint: .orange)
            FinanceMetric(title: "Soldes à encaisser", value: balances, tint: .orange)
            FinanceMetric(title: "Charges enregistrées", value: expenses, tint: .red)
            FinanceMetric(
                title: "Résultat opérationnel provisoire",
                value: operatingResult,
                tint: operatingResult >= 0 ? .green : .red
            )
        }
    }

    @ViewBuilder
    private var detailSection: some View {
        Text("Détail par prestation").font(.headline)
        Text("Les prestations annulées sont exclues du chiffre d'affaires prévu. Les acomptes conservés diminuent automatiquement à chaque remboursement enregistré.")
            .font(.caption)
            .foregroundColor(SSTheme.textSecondary)

        if rows.isEmpty {
            EmptyState(
                title: "Aucune donnée financière",
                subtitle: "Créez une prestation dans Agenda pour commencer le suivi."
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 9) {
                    ForEach(rows) { event in
                        FinanceEventRow(event: event) {
                            refundEvent = event
                        }
                    }
                }
                .padding(2)
            }
            .background(SSTheme.background)
        }
    }

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Attention : le résultat est provisoire. Il inclut les cachets des artistes, le personnel, les locations et les dépenses saisies, mais pas les impôts ni les frais généraux non saisis.")
                .font(.caption)
                .foregroundColor(.secondary)
            if let errorMessage = errorMessage {
                Text(errorMessage).foregroundColor(.red)
            }
        }
    }

    private func reload() {
        do {
            rows = try Database.shared.events()
            refundTotal = try Database.shared.totalRefunds()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct FinanceEventRow: View {
    let event: MusicEvent
    let onRefund: () -> Void

    private var costs: (expenses: Double, staff: Double, rentals: Double, artists: Double) {
        Database.shared.eventCostTotals(eventID: event.id)
    }

    private var totalCosts: Double {
        // Même périmètre que l'écran Charges : cachets artistes inclus.
        let current = costs
        return current.expenses + current.staff + current.rentals + current.artists
    }

    private var refunds: [EventRefund] {
        (try? Database.shared.eventRefunds(eventID: event.id)) ?? []
    }

    private var refundedTotal: Double {
        refunds.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            titleLine
            Text("\(event.eventDate) • \(event.clientName.isEmpty ? "Client non précisé" : event.clientName)")
                .font(.caption)
                .foregroundColor(SSTheme.textSecondary)
            amountsLine

            if event.status == "cancelled" {
                refundLine
                refundHistory
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 0, radius: 10)
    }

    private var titleLine: some View {
        HStack {
            Text(event.title)
                .font(.headline)
                .foregroundColor(SSTheme.textPrimary)
            Spacer()
            Text(String(format: "%.2f DT", event.totalAmount))
                .font(.headline.monospacedDigit())
                .foregroundColor(SSTheme.textPrimary)
        }
    }

    private var amountsLine: some View {
        HStack {
            Text(String(format: "Acompte conservé %.2f DT", event.deposit))
            Text("•")
            Text(String(format: "Solde %.2f DT", event.balance))
            Spacer()
            Text(String(format: "Charges %.2f DT", totalCosts))
        }
        .font(.caption.monospacedDigit())
        .foregroundColor(SSTheme.textSecondary)
    }

    private var refundLine: some View {
        HStack {
            Text(String(format: "Remboursé : %.2f DT", refundedTotal))
                .font(.caption)
                .foregroundColor(SSTheme.textSecondary)
            Spacer()
            if event.deposit > 0.009 {
                Button(action: onRefund) {
                    Label("Enregistrer un remboursement", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.borderedProminent)
                .tint(SSTheme.accent)
            } else {
                Text("Aucun acompte à rembourser")
                    .font(.caption)
                    .foregroundColor(SSTheme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var refundHistory: some View {
        ForEach(refunds) { refund in
            HStack {
                Text(refund.refundDate)
                Text(String(format: "• %.2f DT", refund.amount))
                if !refund.note.isEmpty {
                    Text("• " + refund.note).lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundColor(SSTheme.textSecondary)
        }
    }
}

struct RefundFormView: View {
    let event: MusicEvent
    let onSave: (Double, String) throws -> Void

    @Environment(\.presentationMode) private var presentationMode
    @State private var amountText: String
    @State private var note = ""
    @State private var errorMessage: String?

    init(event: MusicEvent, onSave: @escaping (Double, String) throws -> Void) {
        self.event = event
        self.onSave = onSave
        _amountText = State(initialValue: String(format: "%.2f", event.deposit))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enregistrer un remboursement").font(.title2.bold())
            Text(event.title).font(.headline)
            Text("\(event.eventDate) • Acompte disponible : \(String(format: "%.2f", event.deposit)) DT")
                .font(.caption).foregroundColor(SSTheme.textSecondary)

            Text("Montant remboursé (DT)").font(.caption.bold())
            TextField("Ex. 500.00", text: $amountText)

            Text("Motif / référence (facultatif)").font(.caption.bold())
            TextField("Virement, espèces, référence…", text: $note)

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(SSTheme.danger)
            }

            HStack {
                Spacer()
                Button("Annuler") { presentationMode.wrappedValue.dismiss() }
                Button("Valider le remboursement") { save() }
                    .buttonStyle(.borderedProminent)
                    .tint(SSTheme.accent)
            }
        }
        .padding(22)
        .frame(width: 520)
    }

    private func save() {
        let normalized = amountText.replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(normalized), amount > 0 else {
            errorMessage = "Saisissez un montant valide supérieur à zéro."
            return
        }
        guard amount <= event.deposit + 0.0001 else {
            errorMessage = String(format: "Le montant ne peut pas dépasser %.2f DT.", event.deposit)
            return
        }
        do {
            try onSave(amount, note)
            presentationMode.wrappedValue.dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct FinanceMetric: View {
    let title: String
    let value: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(String(format: "%.2f DT", value))
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit().foregroundColor(tint)
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .padding(14).background(SSTheme.surface).clipShape(RoundedRectangle(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).stroke(SSTheme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 13))
    }
}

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

// MARK: - Paramètres

struct SettingsView: View {
    @AppStorage(ContractSettings.bandNameKey) private var bandName = ContractSettings.defaultBandName
    @AppStorage(ContractSettings.termsKey) private var terms = ContractSettings.defaultTerms
    @State private var statusMessage: String?
    @State private var statusIsError = false

    private let database = Database.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Paramètres").font(.title2.bold())
                    Text("Contrat, sauvegardes et informations sur l'application")
                        .foregroundColor(SSTheme.textSecondary)
                }

                contractCard
                dataCard
                aboutCard
            }
            .padding(2)
        }
        .background(SSTheme.background)
    }

    private var contractCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Contrat et documents", systemImage: "doc.text").font(.headline)
            Text("Ces informations apparaissent sur le contrat PDF exporté depuis une prestation.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text("Nom de la troupe").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
            TextField("Nom affiché en tête du contrat", text: $bandName)
            Text("Mentions et conditions du contrat").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
            TextEditor(text: $terms)
                .font(.system(size: 13))
                .frame(minHeight: 90)
                .padding(6)
                .background(SSTheme.input)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SSTheme.border, lineWidth: 1))
                .cornerRadius(8)
            HStack {
                Spacer()
                Button("Rétablir les valeurs par défaut") {
                    bandName = ContractSettings.defaultBandName
                    terms = ContractSettings.defaultTerms
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Données et sauvegardes", systemImage: "externaldrive").font(.headline)
            if database.isUsingCustomDatabasePath {
                Label("Base de test active (variable SEVEN_SKIES_DB_PATH)", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold)).foregroundColor(SSTheme.warning)
            }
            Text("Base ouverte").font(.caption.bold()).foregroundColor(SSTheme.textSecondary)
            Text(database.databasePath)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Text("Une copie automatique est faite au premier lancement de chaque journée, avant toute mise à jour de la base. Les \(Database.automaticBackupRetention) dernières sont conservées dans le dossier « \(Database.backupFolderName) ».")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { saveBackup() } label: {
                    Label("Sauvegarder la base maintenant…", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                Button { openBackupFolder() } label: {
                    Label("Ouvrir le dossier des sauvegardes", systemImage: "folder")
                }
            }
            if let statusMessage = statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundColor(statusIsError ? SSTheme.danger : SSTheme.success)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("À propos", systemImage: "info.circle").font(.headline)
            Text("Seven Skies Manager — Version 0.9.2")
            Text("Application locale : les données restent sur ce Mac.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text("Développé par Mohamed Sahby Mouakhar")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
            Text("© 2026 Mohamed Sahby Mouakhar. Tous droits réservés.")
                .font(.caption).foregroundColor(SSTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 18, radius: 14)
    }

    private func saveBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "sqlite") ?? .data]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmm"
        panel.nameFieldStringValue = "Sauvegarde-SevenSkies-\(formatter.string(from: Date())).sqlite"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try database.backupDatabase(to: url)
            statusIsError = false
            statusMessage = "Sauvegarde enregistrée : \(url.path)"
        } catch {
            statusIsError = true
            statusMessage = "Sauvegarde impossible : \(error.localizedDescription)"
        }
    }

    private func openBackupFolder() {
        let folder = database.backupFolderURL
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(folder)
        } catch {
            statusIsError = true
            statusMessage = "Dossier inaccessible : \(error.localizedDescription)"
        }
    }
}

struct PlaceholderView: View {
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold())
            Text("Ce module sera développé dans une prochaine étape du sprint.")
                .foregroundColor(.secondary)
        }
        .padding(24).frame(maxWidth: .infinity, minHeight: 220, alignment: .leading)
        .background(SSTheme.surface).overlay(RoundedRectangle(cornerRadius: 16).stroke(SSTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
