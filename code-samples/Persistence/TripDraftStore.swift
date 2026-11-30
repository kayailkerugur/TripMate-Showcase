// TripMate — code sample (excerpt, simplified for the showcase)
//
// Reusable trip drafts (v2.1). A draft keeps the user's planning choices so
// they can resume later or reuse a finished plan as a template with new dates.
//
// Design choices:
//   • The draft is scoped to its owner with a #Predicate, so signing in with
//     another account on the same device never exposes someone else's drafts.
//   • The payload is stored as versioned JSON (`version`), validated on read,
//     so older drafts can be migrated instead of crashing the model.
//   • Each write uses its own ModelContext with autosave off and a single
//     explicit save(): completing a draft and inserting the trip is atomic.

import Foundation
import SwiftData

struct TripDraftPayload: Codable, Hashable {
    struct TimeWindow: Codable, Hashable { let start: String; let end: String }
    struct Meal: Codable, Hashable { let enabled: Bool; let window: TimeWindow }

    var version = 1
    let startDate: String
    let endDate: String
    let destinations: [TripDestinationDraft]
    let optimizeOrder: Bool
    let categoryTypes: [CategoryType]
    let breakfast: Meal
    let lunch: Meal
    let dinner: Meal
    let freeTimes: [TimeWindow]

    /// "Tokyo → Kyoto → Osaka"
    var routeTitle: String {
        destinations.map(\.trimmedName).filter { !$0.isEmpty }.joined(separator: " → ")
    }
}

struct TripDraftReference: Hashable {
    let id: UUID
    let ownerID: UUID
}

enum TripDraftError: Error { case unavailable, invalidPayload }

@Model
final class TripDraftData {
    @Attribute(.unique) var id: UUID
    var ownerID: UUID
    var createdAt: Date
    var updatedAt: Date
    var completedAt: Date?
    var routeTitle: String
    var startDate: String
    var endDate: String
    var payloadData: Data

    init(reference: TripDraftReference, payload: TripDraftPayload, payloadData: Data, now: Date) {
        id = reference.id
        ownerID = reference.ownerID
        createdAt = now
        updatedAt = now
        routeTitle = payload.routeTitle
        startDate = payload.startDate
        endDate = payload.endDate
        self.payloadData = payloadData
    }

    func payload() throws -> TripDraftPayload {
        let payload = try JSONDecoder().decode(TripDraftPayload.self, from: payloadData)
        guard payload.version == 1,
              payload.destinations.count <= TripDestinationDraft.maximumCount else {
            throw TripDraftError.invalidPayload
        }
        return payload
    }
}

@MainActor
enum TripDraftStore {
    static func find(_ reference: TripDraftReference, in context: ModelContext) throws -> TripDraftData? {
        let id = reference.id
        let ownerID = reference.ownerID
        var request = FetchDescriptor<TripDraftData>(predicate: #Predicate {
            $0.id == id && $0.ownerID == ownerID
        })
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    static func save(_ payload: TripDraftPayload,
                     reference: TripDraftReference,
                     existing: Bool,
                     in container: ModelContainer) throws {
        let data = try JSONEncoder().encode(payload)
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let now = Date()

        if let draft = try find(reference, in: context) {
            guard draft.completedAt == nil else { throw TripDraftError.unavailable }
            draft.updatedAt = now
            draft.routeTitle = payload.routeTitle
            draft.startDate = payload.startDate
            draft.endDate = payload.endDate
            draft.payloadData = data
        } else {
            // The caller expected to update a draft that was deleted elsewhere.
            guard !existing else { throw TripDraftError.unavailable }
            context.insert(TripDraftData(reference: reference, payload: payload, payloadData: data, now: now))
        }
        try context.save()
    }

    /// Marks the draft as completed and stores the generated trip in one save.
    static func complete(_ reference: TripDraftReference,
                         saving trip: TripPlanData,
                         in container: ModelContainer) throws {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        guard let draft = try find(reference, in: context),
              draft.completedAt == nil else { throw TripDraftError.unavailable }
        let now = Date()
        draft.completedAt = now
        draft.updatedAt = now
        context.insert(trip)
        try context.save()
    }
}
