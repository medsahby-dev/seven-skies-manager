import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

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
