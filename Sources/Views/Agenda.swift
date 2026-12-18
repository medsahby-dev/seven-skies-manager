import SwiftUI
import AppKit
import SQLite3
import UniformTypeIdentifiers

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
