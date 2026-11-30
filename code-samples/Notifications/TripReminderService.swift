// TripMate — code sample (excerpt, simplified for the showcase)
//
// Local trip reminders (a week before, the day before, the morning of).
//
// • Handles every authorization state, including provisional/ephemeral.
// • Uses deterministic identifiers per trip + reminder kind, so rescheduling
//   replaces old reminders instead of duplicating them.
// • All copy comes from the String Catalog via appLocalized(_:) and follows the
//   language chosen inside the app (see Localization/AppLanguage.swift).

import Foundation
import UserNotifications

@MainActor
final class TripReminderService {
    enum ReminderError: Error { case accessDenied, noSelection, noFutureDates }

    struct Options {
        let weekBefore: Bool
        let dayBefore: Bool
        let morningOf: Bool
    }

    private struct Candidate {
        let kind: String
        let date: Date
        let title: String
        let body: String
    }

    private let center = UNUserNotificationCenter.current()

    func schedule(for trip: TripPlanData, options: Options) async throws -> [String] {
        guard options.weekBefore || options.dayBefore || options.morningOf else {
            throw ReminderError.noSelection
        }
        try await ensureAuthorization()

        cancel(identifiers: trip.tripReminderIdentifiers)

        let candidates = candidates(for: trip, options: options).filter { $0.date > .now }
        guard !candidates.isEmpty else { throw ReminderError.noFutureDates }

        var identifiers: [String] = []
        for candidate in candidates {
            let identifier = "tripmate.trip.\(trip.id.uuidString).\(candidate.kind)"
            let content = UNMutableNotificationContent()
            content.title = candidate.title
            content.body = candidate.body
            content.sound = .default
            content.userInfo = ["type": "trip-reminder", "tripId": trip.id.uuidString]

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: candidate.date
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            identifiers.append(identifier)
        }
        return identifiers
    }

    func cancel(identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    private func ensureAuthorization() async throws {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined:
            guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else {
                throw ReminderError.accessDenied
            }
        case .authorized, .provisional, .ephemeral:
            break
        case .denied:
            throw ReminderError.accessDenied
        @unknown default:
            throw ReminderError.accessDenied
        }
    }

    private func candidates(for trip: TripPlanData, options: Options) -> [Candidate] {
        let calendar = Calendar.current
        let tripDay = calendar.startOfDay(for: trip.startDate)
        let destination = trip.city.isEmpty ? appLocalized("tripDetail.defaultTitle") : trip.city

        func at(daysBefore: Int, hour: Int) -> Date? {
            calendar.date(byAdding: .day, value: -daysBefore, to: tripDay)
                .flatMap { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: $0) }
        }

        var result: [Candidate] = []
        if options.weekBefore, let date = at(daysBefore: 7, hour: 9) {
            result.append(Candidate(kind: "week", date: date,
                                    title: appLocalized("tripReminder.notification.week.title"),
                                    body: appLocalized("tripReminder.notification.week.body \(destination)")))
        }
        if options.dayBefore, let date = at(daysBefore: 1, hour: 9) {
            result.append(Candidate(kind: "day", date: date,
                                    title: appLocalized("tripReminder.notification.day.title"),
                                    body: appLocalized("tripReminder.notification.day.body \(destination)")))
        }
        if options.morningOf, let date = at(daysBefore: 0, hour: 8) {
            // Trip starts today and 08:00 has passed: deliver right away instead of skipping.
            let delivery = (date <= .now && calendar.isDateInToday(tripDay)) ? .now.addingTimeInterval(5) : date
            result.append(Candidate(kind: "morning", date: delivery,
                                    title: appLocalized("tripReminder.notification.morning.title"),
                                    body: appLocalized("tripReminder.notification.morning.body \(destination)")))
        }
        return result
    }
}
