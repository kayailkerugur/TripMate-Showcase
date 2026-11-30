// TripMate — code sample (condensed from the planning screen and MultiCityDestinationsCard)
//
// The view only presents state from MultiCityPlannerViewModel.
//
// UI decisions visible here:
//   • System text styles everywhere, so the card scales with Dynamic Type
//     (see screenshots/accessibility).
//   • 44 pt minimum tap targets; the icon-only "…" menu has its own
//     accessibility label.
//   • Reordering is a Menu (Move up / Move down / Remove) instead of
//     drag-only, so it works with VoiceOver and Switch Control.
//   • Errors sit right above the primary button, where the user's eyes are
//     when the tap fails; a failed draft save gets an inline Retry.
//   • The draft is saved on every change, when the app goes to the
//     background and when the screen closes.
//   • All strings are String Catalog keys (7 languages).

import SwiftUI
import SwiftData

struct MultiCityPlannerView: View {
    @StateObject private var viewModel = MultiCityPlannerViewModel()
    @EnvironmentObject private var session: SessionStore
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var editingDestination: TripDestinationDraft?
    @State private var plannedTrip: MultiCityPlan?

    let service: TripPlanningService

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                destinationsCard
                DateRangeCard(start: $viewModel.startDate, end: $viewModel.endDate)
                CategoryGrid(selection: $viewModel.categories)
                feedback
                generateButton
            }
            .padding(.horizontal, 16)
        }
        .background(TripMateV2Theme.background)
        .onChange(of: viewModel.draftPayload) { _, _ in saveDraft() }
        .onChange(of: scenePhase) { _, phase in if phase == .background { saveDraft() } }
        .onDisappear(perform: saveDraft)
        .fullScreenCover(item: $editingDestination) { destination in
            TripDestinationMapPicker(
                destination: destination,
                otherStops: viewModel.destinations.filter { $0.id != destination.id },
                tripDays: viewModel.tripDayCount,
                onSelect: viewModel.updateDestination
            )
        }
        .navigationDestination(item: $plannedTrip) { TripPreviewView(plan: $0) }
    }

    // MARK: Stops

    private var destinationsCard: some View {
        DSCard {
            DSSectionLabel(icon: "point.topleft.down.to.point.bottomright.curvepath",
                           title: "multiCity.stops")

            ForEach(Array(viewModel.destinations.enumerated()), id: \.element.id) { index, stop in
                if index > 0 { Divider() }
                destinationRow(stop, at: index)
            }

            Button {
                editingDestination = TripDestinationDraft()
            } label: {
                Label("multiCity.addStop", systemImage: "plus.circle")
                    .frame(minHeight: 36, alignment: .leading)
            }
            .disabled(viewModel.destinations.count >= TripDestinationDraft.maximumCount)

            Divider()

            Toggle("multiCity.optimizeOrder", isOn: $viewModel.optimizeDestinationOrder)
                .font(.subheadline)
            Text(viewModel.optimizeDestinationOrder
                 ? LocalizedStringKey("multiCity.optimizeOrder.on")
                 : "multiCity.optimizeOrder.off")
                .font(.footnote)
                .foregroundStyle(TripMateV2Theme.textSecondary)
        }
        .tint(TripMateV2Theme.ocean)
    }

    private func destinationRow(_ stop: TripDestinationDraft, at index: Int) -> some View {
        HStack {
            Button { editingDestination = stop } label: {
                HStack(spacing: 10) {
                    Image(systemName: "mappin.circle.fill")
                        .foregroundStyle(TripMateV2Theme.ocean)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(stop.displayName(at: index))
                            .font(.subheadline.weight(.semibold))
                        if let role = role(at: index) {
                            Text(role)
                                .font(.footnote)
                                .foregroundStyle(TripMateV2Theme.textSecondary)
                        }
                    }
                    Spacer()
                    if let days = stop.days {
                        Text("multiCity.daysCount \(days)")
                    } else {
                        Text("multiCity.automatic")
                    }
                }
                .font(.footnote)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button { viewModel.moveDestination(from: index, by: -1) } label: {
                    Label("multiCity.moveUp", systemImage: "arrow.up")
                }
                .disabled(index == 0)
                Button { viewModel.moveDestination(from: index, by: 1) } label: {
                    Label("multiCity.moveDown", systemImage: "arrow.down")
                }
                .disabled(index == viewModel.destinations.count - 1)
                Button(role: .destructive) { viewModel.removeDestination(id: stop.id) } label: {
                    Label("multiCity.removeStop", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("multiCity.stop.actions")
        }
    }

    private func role(at index: Int) -> LocalizedStringKey? {
        if viewModel.destinations.count == 1 { return "multiCity.startAndEnd" }
        if index == 0 { return "multiCity.start" }
        if index == viewModel.destinations.count - 1 { return "multiCity.end" }
        return nil
    }

    // MARK: Errors and recovery

    @ViewBuilder
    private var feedback: some View {
        if viewModel.draftSaveFailed {
            Label("tripDraft.saveError", systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(.red)
            Button("common.retry", action: saveDraft)
        }
        if let error = viewModel.error {
            Label(error, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private var generateButton: some View {
        Button {
            Task {
                plannedTrip = await viewModel.generate(
                    ownerID: session.userID, in: modelContext.container, using: service
                )
            }
        } label: {
            Label("home.createPlan", systemImage: "paperplane.fill")
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent)
        .disabled(viewModel.isGenerating)
    }

    private func saveDraft() {
        viewModel.saveDraft(ownerID: session.userID, in: modelContext.container)
    }
}
