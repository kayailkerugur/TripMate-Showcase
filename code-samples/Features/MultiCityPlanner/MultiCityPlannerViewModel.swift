// TripMate — code sample (condensed from the planning screen's view model)
//
// The multi-city part of the trip planner (v2.1).
//
// What this shows:
//   • Validation lives in the view model and returns ONE actionable message,
//     checked in the order a traveler would fix things (dates → stops →
//     day allocation → stop details → interests).
//   • Editing anything clears the error, so the message never goes stale.
//   • The draft is autosaved; if saving fails the screen shows a retry
//     instead of silently losing work, and plan generation is blocked until
//     the draft is safe.
//   • Server errors are mapped to localized, human messages (validation
//     details, expired session, rate limit, maintenance).
//   • A template or an outdated draft asks for new dates before anything else.

import Foundation
import SwiftData

@MainActor
final class MultiCityPlannerViewModel: ObservableObject {
    @Published var destinations: [TripDestinationDraft] = []
    @Published var optimizeDestinationOrder = true
    @Published var startDate = Date()
    @Published var endDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @Published var categories: [Category] = []

    @Published var error: String?
    @Published private(set) var draftSaveFailed = false
    @Published private(set) var requiresDraftDates = false
    @Published private(set) var isGenerating = false

    private(set) var draftReference: TripDraftReference?
    private var savedDraftPayload: TripDraftPayload?

    var tripDayCount: Int {
        let calendar = Calendar.current
        let first = calendar.startOfDay(for: startDate)
        let last = calendar.startOfDay(for: endDate)
        return (calendar.dateComponents([.day], from: first, to: last).day ?? -1) + 1
    }

    // MARK: Editing — every change clears a stale error

    func updateDestination(_ destination: TripDestinationDraft) {
        if let index = destinations.firstIndex(where: { $0.id == destination.id }) {
            destinations[index] = destination
        } else if destinations.count < TripDestinationDraft.maximumCount {
            destinations.append(destination)
        }
        error = nil
    }

    func moveDestination(from index: Int, by offset: Int) {
        let target = index + offset
        guard destinations.indices.contains(index), destinations.indices.contains(target) else { return }
        destinations.swapAt(index, target)
        error = nil
    }

    func removeDestination(id: UUID) {
        destinations.removeAll { $0.id == id }
        error = nil
    }

    func confirmDraftDates() {
        guard requiresDraftDates else { return }
        requiresDraftDates = false
        error = destinationDaysError
    }

    // MARK: Validation

    /// Stops can have a fixed number of days or be "automatic".
    /// The fixed days must fit the trip and leave at least one day per automatic stop.
    private var destinationDaysError: String? {
        let days = tripDayCount
        let assigned = destinations.compactMap(\.days)
        let assignedTotal = assigned.reduce(0, +)
        let automaticCount = destinations.count - assigned.count

        if days < destinations.count || days > 366 {
            return appLocalized("multiCity.error.tripDays")
        }
        if automaticCount == 0 && assignedTotal != days {
            return appLocalized("multiCity.error.fixedDays")
        }
        if assignedTotal + automaticCount > days {
            return appLocalized("multiCity.error.remainingDays")
        }
        return nil
    }

    func makeRequest() -> MultiCityTripRequest? {
        let placeTypes = Set(categories.flatMap(\.googlePlaceTypes)).sorted()

        let message: String?
        if requiresDraftDates {
            message = appLocalized("tripDraft.chooseDates")
        } else if !(1...TripDestinationDraft.maximumCount).contains(destinations.count) {
            message = appLocalized("multiCity.error.destinationCount")   // "Add between 1 and 10 cities."
        } else if let allocation = destinationDaysError {
            message = allocation
        } else if destinations.contains(where: { !$0.isValid }) {
            message = appLocalized("multiCity.error.destination")
        } else if !(1...30).contains(placeTypes.count) {
            message = appLocalized("multiCity.error.categories")
        } else {
            message = nil
        }

        error = message
        guard message == nil else { return nil }
        return MultiCityTripRequest(
            startDate: TripDraftDates.string(startDate),
            endDate: TripDraftDates.string(endDate),
            categories: placeTypes,
            destinations: destinations.enumerated().compactMap { $1.request(at: $0) },
            optimizeOrder: optimizeDestinationOrder
        )
    }

    // MARK: Drafts — autosave with a visible retry

    var draftPayload: TripDraftPayload? {
        guard !requiresDraftDates, !destinations.isEmpty || draftReference != nil else { return nil }
        return TripDraftPayload(from: self)
    }

    @discardableResult
    func saveDraft(ownerID: UUID?, in container: ModelContainer) -> Bool {
        guard let payload = draftPayload else { return true }
        guard payload != savedDraftPayload else { draftSaveFailed = false; return true }
        do {
            guard let ownerID else { throw TripDraftError.unavailable }
            let reference = draftReference ?? TripDraftReference(id: UUID(), ownerID: ownerID)
            try TripDraftStore.save(payload, reference: reference,
                                    existing: draftReference != nil, in: container)
            draftReference = reference
            savedDraftPayload = payload
            draftSaveFailed = false
            return true
        } catch {
            draftSaveFailed = true      // the view shows "Couldn't save draft" + Retry
            return false
        }
    }

    /// Reopening a finished trip turns it into a template: same plan, new dates.
    func openDraft(_ draft: TripDraftData, payload: TripDraftPayload) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let first = TripDraftDates.day(payload.startDate),
              let last = TripDraftDates.day(payload.endDate) else { return }

        let isTemplate = draft.completedAt != nil
        draftReference = isTemplate ? nil : draft.reference
        requiresDraftDates = isTemplate || first < today
        if isTemplate {
            let length = calendar.dateComponents([.day], from: first, to: last).day ?? 0
            startDate = today
            endDate = calendar.date(byAdding: .day, value: max(0, length), to: today) ?? today
        } else {
            startDate = first
            endDate = last
        }
        destinations = payload.destinations
        optimizeDestinationOrder = payload.optimizeOrder
        savedDraftPayload = requiresDraftDates ? nil : payload
    }

    // MARK: Generation — recover from server errors with a clear message

    func generate(ownerID: UUID?, in container: ModelContainer,
                  using service: TripPlanningService) async -> MultiCityPlan? {
        guard !isGenerating,
              let request = makeRequest(),
              saveDraft(ownerID: ownerID, in: container) else { return nil }

        isGenerating = true
        defer { isGenerating = false }
        do {
            let plan = try await service.createMultiCityPlan(request)
            guard !plan.days.isEmpty else {
                error = appLocalized("multiCity.error.request")
                return nil
            }
            return plan
        } catch let networkError as NetworkError {
            error = Self.message(for: networkError)
            return nil   // inputs and draft are untouched, so the user can fix and retry
        } catch {
            self.error = appLocalized("multiCity.error.request")
            return nil
        }
    }

    static func message(for error: NetworkError) -> String {
        guard case let .http(status, body) = error else { return appLocalized("multiCity.error.request") }
        switch status {
        case 400:
            let response = try? JSONDecoder().decode(MultiCityValidationResponse.self, from: body)
            if let errors = response?.errors, !errors.isEmpty { return errors.joined(separator: "\n") }
            return response?.message ?? appLocalized("multiCity.error.request")
        case 401: return appLocalized("multiCity.error.signIn")
        case 429: return appLocalized("multiCity.error.rateLimit")
        case 503: return appLocalized("multiCity.error.unavailable")
        default:  return appLocalized("multiCity.error.request")
        }
    }
}
