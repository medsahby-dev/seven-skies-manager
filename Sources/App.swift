import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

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
                // Version de démonstration : une utilisation est comptée par lancement réussi.
                if LicenseManager.isDemoBuild { LicenseManager.recordLaunch() }
                LicenseStatus.shared.refresh()
                DispatchQueue.main.async {
                    // Rappels macOS : programmés dès que la base est prête.
                    ReminderScheduler.shared.reschedule()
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

struct WaveAccent: Shape {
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

struct MainView: View {
    @State private var selection: AppSection = MainView.initialSection

    // Écran affiché au démarrage : le tableau de bord, sauf demande explicite (captures d'écran de la CI).
    private static var initialSection: AppSection {
        let requested = ProcessInfo.processInfo.environment["SEVEN_SKIES_INITIAL_SECTION"] ?? ""
        return AppSection.allCases.first { "\($0)" == requested } ?? .dashboard
    }
    @State private var refreshToken = UUID()
    @ObservedObject private var licence = LicenseStatus.shared
    @State private var showingTerms = false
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
                LicenseBanner(state: licence.state) { selection = .settings }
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
                    case .music: RepertoireView()
                    case .documents: DocumentsView()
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
        .onReceive(NotificationCenter.default.publisher(for: .ssmDatabaseDidReset)) { _ in
            refreshToken = UUID()
            ReminderScheduler.shared.reschedule()
        }
        // Rappels tenus à jour : retour dans l'application, données modifiées, changement d'écran.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            ReminderScheduler.shared.reschedule()
        }
        .onChange(of: refreshToken) { _ in ReminderScheduler.shared.reschedule() }
        .onChange(of: selection) { _ in ReminderScheduler.shared.reschedule() }
        .onAppear {
            licence.refresh()
            // Version de démonstration : conditions d'utilisation à accepter une fois, au premier lancement.
            if LicenseManager.isDemoBuild && !LicenseManager.termsAccepted { showingTerms = true }
        }
        .sheet(isPresented: $showingTerms) {
            LicenseTermsSheet(requiresAcceptance: true) {
                LicenseManager.termsAccepted = true
                showingTerms = false
            }
            .ssModalSurface()
        }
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
                Label("Version 0.10.0 • BASE DE TEST", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.35))
                    .lineLimit(1)
                    .padding(.bottom, 12)
                    .help("Base ouverte : \(Database.shared.databasePath)")
            } else {
                Text("Version 0.10.0 • Local").font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.55)).padding(.bottom, 12)
            }
        }
        .padding(.horizontal, 14).frame(width: 235).frame(maxHeight: .infinity, alignment: .top)
        .background(SSTheme.sidebar).foregroundColor(SSTheme.textPrimary)
    }
}

// MARK: - Licence : interface (bandeau, conditions d'utilisation, carte des Paramètres)

// Bandeau discret affiché uniquement dans la version de démonstration.
struct LicenseBanner: View {
    let state: LicenseState
    let openSettings: () -> Void

    var body: some View {
        switch state {
        case .demo(let remaining):
            banner(text: "Version de démonstration — \(remaining) utilisation(s) restante(s)",
                   color: SSTheme.accent, button: "Saisir une clé")
        case .demoExpired:
            banner(text: "Version de démonstration : limite atteinte. Vos données restent accessibles ; la création de nouvelles prestations nécessite une clé de licence.",
                   color: SSTheme.warning, button: "Ouvrir Paramètres")
        default:
            EmptyView()
        }
    }

    private func banner(text: String, color: Color, button: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundColor(color)
            Text(text).font(.callout).foregroundColor(SSTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(button, action: openSettings).buttonStyle(.bordered)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(color.opacity(0.12))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(color.opacity(0.45), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}

// Conditions d'utilisation : à accepter au premier lancement de la version démo, ou simplement consultées.
struct LicenseTermsSheet: View {
    let requiresAcceptance: Bool
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Conditions d'utilisation").ssModalTitle()
            ScrollView {
                Text(LicenseManager.termsText)
                    .font(.system(size: 12))
                    .foregroundColor(SSTheme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(12)
            }
            .background(SSTheme.surface)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(SSTheme.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            HStack {
                if requiresAcceptance {
                    Button("Refuser et quitter") { NSApp.terminate(nil) }
                    Spacer()
                    Button("J'accepte les conditions") { onDone() }
                        .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                } else {
                    Spacer()
                    Button("Fermer") { onDone() }
                        .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                }
            }
        }
        .padding(24)
        .frame(width: 620, height: 520)
    }
}

// Carte « Licence » de l'écran Paramètres.
struct LicenseCardView: View {
    @ObservedObject private var licence = LicenseStatus.shared
    @State private var keyText = ""
    @State private var message: String?
    @State private var isError = false
    @State private var showingTerms = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Licence", systemImage: "key").font(.headline)
            Text(stateDescription)
                .font(.callout)
                .foregroundColor(licence.state == .demoExpired ? SSTheme.warning : SSTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if LicenseManager.isDemoBuild {
                TextField("Collez ici votre clé de licence", text: $keyText)
                HStack {
                    Button("Activer la licence") { activate() }
                        .buttonStyle(.borderedProminent).tint(SSTheme.accent)
                        .disabled(keyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Spacer()
                    Button("Conditions d'utilisation") { showingTerms = true }
                }
                if let message = message {
                    Text(message).font(.caption)
                        .foregroundColor(isError ? SSTheme.danger : SSTheme.success)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Button("Conditions d'utilisation") { showingTerms = true }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ssCard(padding: 16, radius: 12)
        .onAppear { licence.refresh() }
        .sheet(isPresented: $showingTerms) {
            LicenseTermsSheet(requiresAcceptance: false) { showingTerms = false }.ssModalSurface()
        }
    }

    private var stateDescription: String {
        switch licence.state {
        case .full: return "Version complète : aucune limite d'utilisation."
        case .licensed(let name): return "Licence activée au nom de \(name)."
        case .demo(let remaining):
            return "Version de démonstration : \(remaining) utilisation(s) restante(s) sur \(LicenseCore.demoLaunchLimit)."
        case .demoExpired:
            return "Version de démonstration : limite de \(LicenseCore.demoLaunchLimit) utilisations atteinte. Vos données restent consultables et modifiables ; une clé est nécessaire pour créer de nouvelles prestations."
        }
    }

    private func activate() {
        do {
            let payload = try LicenseManager.activate(key: keyText)
            isError = false
            message = "Licence activée au nom de \(payload.n). Merci !"
            keyText = ""
        } catch {
            isError = true
            message = error.localizedDescription
        }
        licence.refresh()
    }
}
