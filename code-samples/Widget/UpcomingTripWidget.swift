// TripMate — code sample (excerpt, simplified for the showcase)
//
// Home Screen widget for the next upcoming trip.
//
// The app owns the SwiftData store; the widget extension only reads a small
// Codable snapshot through a shared App Group. The app refreshes the snapshot
// whenever trips change and asks WidgetKit to reload, so the widget never
// opens the database and stays well within its memory budget.
// Tapping the widget deep-links straight into the trip.
//
// The App Group identifier is a placeholder.

import SwiftUI
import SwiftData
import WidgetKit

// MARK: - Shared contract

struct TripWidgetSnapshot: Codable, Equatable {
    let tripID: UUID
    let city: String
    let startDate: Date
    let endDate: Date
    let nextStopName: String?
    let nextStopDate: Date?
}

enum WidgetShared {
    static let appGroup = "group.com.example.tripmate"
    static let snapshotKey = "tripmate.widget.snapshot"
    static let kind = "TripMateUpcomingTripWidget"
}

// MARK: - App side

enum TripWidgetSnapshotService {
    @MainActor
    static func refresh(using container: ModelContainer) {
        let context = ModelContext(container)
        let trips = (try? context.fetch(
            FetchDescriptor<TripPlanData>(sortBy: [SortDescriptor(\.startDate)])
        )) ?? []
        let today = Calendar.current.startOfDay(for: .now)

        guard let trip = trips.first(where: { $0.endDate >= today }) else { return clear() }

        let nextVisit = trip.days
            .flatMap(\.blocks)
            .filter { $0.type == .visit && $0.end >= .now && $0.assignedPlace != nil }
            .min { $0.start < $1.start }

        let snapshot = TripWidgetSnapshot(
            tripID: trip.id, city: trip.city,
            startDate: trip.startDate, endDate: trip.endDate,
            nextStopName: nextVisit?.assignedPlace?.name,
            nextStopDate: nextVisit?.start
        )
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults(suiteName: WidgetShared.appGroup)?.set(data, forKey: WidgetShared.snapshotKey)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetShared.kind)
    }

    static func clear() {
        UserDefaults(suiteName: WidgetShared.appGroup)?.removeObject(forKey: WidgetShared.snapshotKey)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetShared.kind)
    }
}

// MARK: - Widget extension side

struct UpcomingTripEntry: TimelineEntry {
    let date: Date
    let snapshot: TripWidgetSnapshot?
}

struct UpcomingTripProvider: TimelineProvider {
    func placeholder(in context: Context) -> UpcomingTripEntry {
        UpcomingTripEntry(date: .now, snapshot: TripWidgetSnapshot(
            tripID: UUID(), city: "İstanbul",
            startDate: .now.addingTimeInterval(8 * 86_400),
            endDate: .now.addingTimeInterval(11 * 86_400),
            nextStopName: "Galata Tower", nextStopDate: nil
        ))
    }

    func getSnapshot(in context: Context, completion: @escaping (UpcomingTripEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UpcomingTripEntry>) -> Void) {
        // "N days until your trip" changes at midnight, so that is the only reload we need.
        let nextMidnight = Calendar.current.nextDate(
            after: .now, matching: DateComponents(hour: 0, minute: 1), matchingPolicy: .nextTime
        ) ?? .now.addingTimeInterval(3600)
        completion(Timeline(entries: [loadEntry()], policy: .after(nextMidnight)))
    }

    private func loadEntry() -> UpcomingTripEntry {
        guard let data = UserDefaults(suiteName: WidgetShared.appGroup)?.data(forKey: WidgetShared.snapshotKey),
              let snapshot = try? JSONDecoder().decode(TripWidgetSnapshot.self, from: data)
        else { return UpcomingTripEntry(date: .now, snapshot: nil) }
        return UpcomingTripEntry(date: .now, snapshot: snapshot)
    }
}

struct UpcomingTripWidgetView: View {
    let entry: UpcomingTripEntry

    var body: some View {
        Group {
            if let trip = entry.snapshot {
                VStack(alignment: .leading, spacing: 8) {
                    Label("TripMate", systemImage: "airplane.circle.fill")
                        .font(.caption.weight(.semibold))
                    Text(trip.city).font(.title3.bold())
                    Text(trip.startDate, style: .relative).font(.caption)
                    if let stop = trip.nextStopName {
                        Label(stop, systemImage: "mappin").font(.caption2).lineLimit(1)
                    }
                }
            } else {
                Text("widget.empty") // localized in the widget's String Catalog
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(entry.snapshot.flatMap { URL(string: "tripmate://trip/\($0.tripID.uuidString)") })
    }
}

struct UpcomingTripWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShared.kind, provider: UpcomingTripProvider()) {
            UpcomingTripWidgetView(entry: $0)
        }
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
