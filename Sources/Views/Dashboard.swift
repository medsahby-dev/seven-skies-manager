import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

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
