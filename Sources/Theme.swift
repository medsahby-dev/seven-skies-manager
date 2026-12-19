import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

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

struct SSDropdownOption<Value: Hashable>: Identifiable {
    let title: String
    let value: Value
    var id: Value { value }
}

struct SSDropdown<Value: Hashable>: View {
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
struct SSFocusRingSuppressor: NSViewRepresentable {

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

final class SSFocusProbeView: NSView {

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

struct SSInputFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        SSFocusableField(field: configuration)
    }
}

// Champ Seven Skies : l'anneau natif reste neutralisé, mais le champ actif reçoit un contour turquoise
// (auparavant aucun indice ne montrait au clavier quel champ était en cours de saisie).
struct SSFocusableField<Field: View>: View {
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

struct SSGroupBoxStyle: GroupBoxStyle {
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

struct SSCardModifier: ViewModifier {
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
struct SSModalSurfaceModifier: ViewModifier {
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
struct SSModalTitleModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 22, weight: .bold))
            .foregroundColor(SSTheme.textPrimary)
    }
}

struct SSModalSectionModifier: ViewModifier {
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
struct SSCompactModalSurfaceModifier: ViewModifier {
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

// Bandeau d'avertissement affiché dès qu'un montant saisi crée ou augmente un trop-perçu.
struct SSOverpaymentNotice: View {
    let excess: Double
    var detail: String = "Le versement sera accepté après confirmation et apparaîtra comme trop-perçu."

    var body: some View {
        if excess > moneyEpsilon {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(SSTheme.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "Trop-perçu : %.3f DT", excess))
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

struct FinanceMetric: View {
    let title: String
    let value: Double
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(String(format: "%.3f DT", value))
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit().foregroundColor(tint)
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .padding(14).background(SSTheme.surface).clipShape(RoundedRectangle(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).stroke(SSTheme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 13))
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
