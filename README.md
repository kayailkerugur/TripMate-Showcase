<div align="center">

# TripMate

**A native iOS travel planner, built and shipped by one developer.**

Plan a trip across one or more cities, get a day-by-day itinerary, plan it together with friends, and keep everything with you while you travel.

[![App Store](https://img.shields.io/badge/App_Store-Available-0D96F6?logo=apple&logoColor=white)](https://apps.apple.com/tr/app/tripmate/id6761005038)
![Swift](https://img.shields.io/badge/Swift-Concurrency-F05138?logo=swift&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-26-000000?logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-1575F9)
![SwiftData](https://img.shields.io/badge/Persistence-SwiftData-5856D6)
![Languages](https://img.shields.io/badge/Localized-7_languages-34C759)

<img src="screenshots/v2/01-today.png" width="200" alt="Today dashboard">
<img src="screenshots/v2/02-trips.png" width="200" alt="My trips">
<img src="screenshots/v2/04-trip-detail.png" width="200" alt="Trip detail">
<img src="screenshots/v2/03-explore.png" width="200" alt="Explore">

</div>

> [!NOTE]
> TripMate is a production app on the App Store. Its source code is private, so this repository is a case study with **selected, cleaned-up code samples** in [`code-samples/`](code-samples). They contain no endpoints, keys, tokens or production configuration.

---

## At a glance

| | |
| --- | --- |
| **Role** | Solo developer: product, design, iOS client and backend integration |
| **Timeline** | Oct 2025 to today; v1.0 → **v2.1.2** |
| **Codebase** | ~250 Swift files, ~41k lines, an app target, a WidgetKit extension and an XCTest target |
| **Localization** | 7 languages (EN · TR · DE · RU · ES · NL · SV), ~1,750 String Catalog keys, switchable inside the app |
| **Apple frameworks** | SwiftUI, SwiftData, MapKit, WidgetKit, UserNotifications, EventKit, PhotosUI, QuickLook, AuthenticationServices, AVFoundation, Network, Swift Concurrency |

## What the app does

- **Smart planning.** Pick a destination, dates, interests, meal windows and free time, and get a day-by-day itinerary.
- **Multi-city trips (v2.1).** One itinerary across several cities (e.g. Tokyo → Kyoto → Osaka), with stay length per city and optional route-order optimization.
- **Drafts and templates (v2.1).** Save a half-finished plan and come back to it later, or reuse a finished trip with new dates.
- **Plan together.** Invite friends to a trip with role-based permissions (owner / editor / viewer).
- **On the road.** A Today dashboard with the next stop, day timelines, a trip map, checklists, expenses, notes, reservations with documents, and a travel journal with photos and video.
- **Out of the app.** A Home Screen widget, local reminders, Calendar export, PDF export and share sheets.
- **Community.** Shared routes, posts, comments and travelers to follow.
- **Accounts.** Sign in with Apple and Google, email verification, and sessions stored in the Keychain.

## How it evolved

TripMate began as a single-city itinerary generator. Over a year of releases it became a full travel companion. In 2.0 I redesigned the whole interface from scratch.

| Version | Highlights |
| --- | --- |
| **1.x** | Itinerary generation, MapKit place selection, SwiftData storage, community, collaborative trips with roles, first localizations |
| **1.4** | Calendar export, smart reminders, offline access, PDF sharing, expenses and notes, trip widget, SwiftData migration checks, accessibility work, full DE/RU |
| **2.0** | New design system and tab-based app shell (Today · Trips · Explore · Profile), adaptive light/dark themes, in-app language switching |
| **2.1** | Multi-city planning, reusable drafts/templates, more robust auth and networking, paginated community |
| **2.1.1–2.1.2** | Spanish, Dutch and Swedish; dates follow the app language |

<details>
<summary><b>The 1.x interface, for comparison</b></summary>
<br>
<p>
  <img src="screenshots/v1/home.png" width="160" alt="v1 trip creation">
  <img src="screenshots/v1/trip-setup.png" width="160" alt="v1 date selection">
  <img src="screenshots/v1/categories.png" width="160" alt="v1 categories">
  <img src="screenshots/v1/map-selection.png" width="160" alt="v1 map selection">
  <img src="screenshots/v1/itinerary.png" width="160" alt="v1 itinerary">
  <img src="screenshots/v1/trip-detail.png" width="160" alt="v1 trip detail">
</p>
</details>

## Architecture

The app is organized by feature with MVVM: views handle presentation, while `@MainActor` view models own state and business logic. Shared services handle networking, the session, notifications, exports and the widget.

```mermaid
flowchart LR
    subgraph App["TripMate app"]
        V["SwiftUI views<br/>(feature folders)"] --> VM["@MainActor<br/>view models"]
        VM --> S["Services<br/>Network · Session · Reminders<br/>Calendar · PDF · Journal"]
        VM --> SD[("SwiftData<br/>trips · days · places<br/>drafts · journal")]
        S --> KC[("Keychain<br/>session")]
        S -- "snapshot" --> AG[("App Group")]
    end
    AG --> W["WidgetKit<br/>extension"]
    S <--> API["REST backend<br/>(private)"]
    VM --> MK["MapKit /<br/>place search"]
```

```
TripMate/
├── Core/          Feature modules (V2 app shell, Trips, TripDetail, Explore, Community, Auth, Menu…)
│   └── <Feature>/ View.swift · Components/ · ViewModel/
├── Models/        API request/response and domain models
├── Service/       Networking, session, notifications, exports, widget snapshot
├── SwiftData/     Persistence models and stores
├── Extensions/    Formatting and styling helpers
└── Utility/       Error parsing, date helpers, constants
TripMateWidget/    WidgetKit extension
TripMateTests/     XCTest suite
```

## Engineering highlights

Each item below links to a code sample from the app. The samples are trimmed and lightly simplified so they read on their own.

### 1. Token refresh that survives concurrent requests
[`code-samples/Networking/SingleFlightTokenRefresh.swift`](code-samples/Networking/SingleFlightTokenRefresh.swift)

When an access token expires, several screens get a `401` at the same moment. If each one refreshed on its own, the refresh token would rotate several times and the user would be logged out. The network layer runs on `@MainActor` and shares **one in-flight refresh `Task`** between all callers. Each session also carries a revision ID, so a response that arrives after the user signs out is ignored.

```swift
let revision = tokens.sessionRevision
// Join the refresh that is already running for this session.
if let pendingRefresh, pendingRefresh.revision == revision {
    return await pendingRefresh.task.value
}
```

### 2. Testable by design
[`code-samples/Tests/NetworkControllerTests.swift`](code-samples/Tests/NetworkControllerTests.swift)

The HTTP transport is injected as a closure, so both races can be reproduced deterministically in XCTest using expectations with timeouts, so a regression fails quickly instead of hanging:

- Two requests fail together, exactly one refresh happens, and both retry with the new token.
- The user signs out while a refresh is in flight. The refresh then succeeds, but its late tokens are never stored or used.

```swift
async let pending = network.data(for: request)
await fulfillment(of: [refreshStarted], timeout: 2)
tokens.requireSignIn()                 // the user signs out mid-refresh
signedOut.fulfill()
// … the late 200 response arrives …
XCTAssertEqual(savedRefreshes, 0)      // the old session stays gone
XCTAssertFalse(retriedWithNewToken)
```

I checked that the second test catches the bug it is meant to catch: when I removed the session-revision check from the network layer, the test failed. The full suite also covers validation, error parsing, multi-city trips and drafts.

### 3. A SwiftUI screen and its view model: multi-city planning
[`MultiCityPlannerView.swift`](code-samples/Features/MultiCityPlanner/MultiCityPlannerView.swift) · [`MultiCityPlannerViewModel.swift`](code-samples/Features/MultiCityPlanner/MultiCityPlannerViewModel.swift)

This sample is a condensed version of the planner screen from v2.1. The view only displays state; the view model owns validation, drafts and error handling.

- **Validation** returns a single, actionable message. Problems are checked in the order a traveler would fix them: dates, number of stops, how days are split between stops, stop details, then interests. Any edit clears the message, so it never goes out of date.
- **Error recovery:** if a draft fails to save, an inline *Retry* appears, and plan generation waits until the draft is saved. Server errors become localized messages (validation details, expired session, rate limit, maintenance). The user's input is never lost.
- **UI decisions:** system text styles so the screen scales with Dynamic Type, 44 pt tap targets, and a *Move up / Move down / Remove* menu instead of drag-only reordering, so VoiceOver and Switch Control users can reorder stops. Error messages appear right above the button the user just tapped.

```swift
if requiresDraftDates {
    message = appLocalized("tripDraft.chooseDates")
} else if !(1...TripDestinationDraft.maximumCount).contains(destinations.count) {
    message = appLocalized("multiCity.error.destinationCount")   // "Add between 1 and 10 cities."
} else if let allocation = destinationDaysError {
    message = allocation
} …
```

<p>
  <img src="screenshots/accessibility/multi-city-default.png" width="220" alt="Multi-city planner at the default text size">
  <img src="screenshots/accessibility/multi-city-ax-xl.png" width="220" alt="The same screen at Accessibility Extra Large text size">
  <img src="screenshots/accessibility/multi-city-validation-ax-xl.png" width="220" alt="Validation error at Accessibility Extra Large text size">
</p>

<sub>The same screen at the default text size, at <b>Accessibility XL</b>, and showing the validation message that appears when you tap <i>Create My Plan</i> without adding a city.</sub>

### 4. SwiftData drafts that are scoped to their owner and saved atomically
[`code-samples/Persistence/TripDraftStore.swift`](code-samples/Persistence/TripDraftStore.swift)

Drafts are filtered by owner with `#Predicate`, so a second account on the same device never sees them. Their contents are stored as versioned, validated JSON. Each write uses its own `ModelContext` with autosave turned off, so completing a draft and inserting the new trip happen in a single `save()`.

```swift
var request = FetchDescriptor<TripDraftData>(predicate: #Predicate {
    $0.id == id && $0.ownerID == ownerID
})
request.fetchLimit = 1
```

### 5. A lightweight widget fed through an App Group
[`code-samples/Widget/UpcomingTripWidget.swift`](code-samples/Widget/UpcomingTripWidget.swift)

The widget never opens the database. Whenever trips change, the app writes a small `Codable` snapshot to a shared App Group and reloads the timeline. The widget reloads again only at midnight, when "N days until your trip" changes. Tapping it opens the trip through a deep link.

### 6. Local reminders that never duplicate
[`code-samples/Notifications/TripReminderService.swift`](code-samples/Notifications/TripReminderService.swift)

The service handles every authorization state, including provisional and ephemeral. Each reminder has a fixed identifier per trip and reminder type, so rescheduling replaces the old reminder instead of adding a second one. If a trip starts today and the morning reminder time has already passed, the reminder is still delivered.

### 7. In-app language switching across 7 languages
[`code-samples/Localization/AppLanguage.swift`](code-samples/Localization/AppLanguage.swift)

Travelers can choose a language other than the device language. Every string, including text built outside SwiftUI for notifications, Calendar events and PDFs, goes through one `appLocalized(_:)` helper backed by String Catalogs. The same locale is injected into the SwiftUI environment, so dates and numbers follow the choice right away.

## Quality and privacy

- **Session security:** tokens live in the Keychain; a forced sign-out invalidates the session revision, so stale requests can't bring the session back.
- **Offline-aware:** an `NWPathMonitor`-based monitor plus local SwiftData copies keep saved trips available without a connection.
- **Accessibility and theming:** accessibility labels on icon-only controls, Dynamic Type in the planning flow (see the screenshots under highlight 3), and adaptive light/dark themes from the v2 design system. Some v2 dashboard cards still use fixed type sizes; moving them to text styles is the next step.
- **Resilient storage:** if the persistent SwiftData store can't be opened, the app falls back to an in-memory store instead of crashing.
- **Privacy:** the app asks for location, notification, calendar and photo access only when you use the feature that needs it.

## About this repository

The production source code and backend are private. This repository contains:

- product screenshots from the iOS Simulator
- code samples adapted from the app, with endpoints, hosts, identifiers and credentials removed or replaced by placeholders

The samples are here to show how the app is written. They are not a buildable project and do not grant a license to the TripMate application.

## Developer

**İlker Kaya**, iOS developer

[App Store](https://apps.apple.com/tr/app/tripmate/id6761005038) · [Portfolio](https://www.ilkerkaya.me/) · [LinkedIn](https://www.linkedin.com/in/ilker-ugur-kaya/)

---

<sub>© İlker Kaya. TripMate and its product materials are shown here for portfolio purposes.</sub>
