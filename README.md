# TripMate

**AI-powered travel planning for iOS.**

TripMate is a native iOS application designed to help travelers create personalized travel plans around their destination, travel dates, activity preferences, accommodation, meal choices, and available time. It brings trip setup, interactive location selection, and detailed daily itineraries into one experience.

> **Private source · Product showcase**  
> TripMate is a production iOS application. Its source code is private; this repository serves as a product and technical showcase.

**Developed by İlker Kaya** · Swift · SwiftUI · MapKit

## Overview

Travelers choose a city and travel dates, select activities, configure meal windows, and reserve free time. Accommodation entry and interactive location selection support the planning flow; daily itinerary views and saved trip details make the resulting schedule easy to browse.

## Screenshots

Follow the product journey from trip creation to the finished itinerary.

*Actual TripMate screens captured on the iPhone 17 Pro Max simulator.*

<p>
  <img src="screenshots/home.png" alt="TripMate trip creation screen" width="240">
  <img src="screenshots/trip-setup.png" alt="Travel date range selection" width="240">
</p>

**01 · Trip creation** — Start a personalized plan.  
**02 · Travel dates** — Choose the start and end of a trip.

<p>
  <img src="screenshots/categories.png" alt="Activity category selection" width="240">
  <img src="screenshots/map-selection.png" alt="Interactive map and location selection" width="240">
</p>

**03 · Categories** — Choose activities that match your interests.  
**04 · Map selection** — Find and select locations interactively.

<p>
  <img src="screenshots/itinerary.png" alt="Generated daily itinerary" width="240">
  <img src="screenshots/trip-detail.png" alt="Saved trip detail screen" width="240">
</p>

**05 · Generated itinerary** — Browse the plan day by day.  
**06 · Trip detail** — Review a saved trip and its daily schedule.

## My Role

I’m İlker Kaya, the developer behind TripMate. My work spans native iOS development and application architecture, from implementing the SwiftUI planning interface to integrating remote services and local trip storage.

- Built trip creation flows, observable state management, and reusable SwiftUI components.
- Integrated REST APIs, MapKit search and selection, and SwiftData persistence.
- Implemented daily itinerary presentation and loading feedback during plan generation.

## Key Features

- **AI-generated travel itineraries** built from trip preferences
- **Single-city trip planning** with date-range based trip creation
- **Activity/category selection** to personalize the experience
- **Hotel stay management** with accommodation entry and stay dates
- **Interactive MapKit location selection** with place search
- **Food preference configuration** for meal selection and time windows
- **Free-time planning** through configurable time ranges
- **Detailed daily itinerary views** for browsing generated plans
- **Trip plan detail screen** for reviewing saved travel plans

## Technical Overview

| Technology | Role in the application |
| --- | --- |
| Swift | Native application development and feature logic |
| SwiftUI | Declarative screens, navigation, forms, and reusable components |
| MapKit | Interactive maps, place search, and location selection |
| SwiftData | Local persistence for saved trip information |
| Combine | Observable view models and published state |
| REST APIs | Communication with remote application services |
| Swift concurrency / async-await | Asynchronous operations such as place search |

## Architecture

TripMate uses a feature-oriented SwiftUI structure with MVVM-style view models. Views compose the interface and manage presentation state; observable view models support feature state, preparation of trip preferences, and service interactions.

Shared services handle networking and other cross-feature responsibilities, while dedicated models represent application data and SwiftData supports local persistence. This separation helps organize presentation, business logic, networking, and data handling as the product grows.

This overview intentionally stays at the responsibility level. Production code, service endpoints, integration configuration, and backend implementation details remain private.

## Product Development Highlights

- **Dynamic trip creation:** Connected configurable form sections to observable state and prepared the selected preferences for itinerary generation.
- **Date-based planning:** Kept travel dates consistent and represented meal windows, hotel dates, and free-time ranges in the planning flow.
- **Interactive maps:** Coordinated asynchronous place search, map selection, and location naming within selection sheets.
- **Readable itineraries:** Represented generated travel plans as daily views with reusable components for places and meals.
- **Generation feedback:** Added a loading overlay and disabled repeated submission while itinerary generation is in progress.
- **Reusable UI:** Built shared cards, selection controls, sheets, and itinerary components to keep related screens consistent.
- **Saved trip access:** Connected generated itineraries to SwiftData storage and saved-trip views.

## Privacy & Source Code

The production source code is private. The public showcase is limited to this product case study and approved visual materials:

- No production credentials
- No API keys
- No backend secrets or private service URLs
- No proprietary source code or production configuration

Screenshots and product information are provided for portfolio purposes. This showcase does not grant an open-source license to the TripMate application.

## Available on the App Store

**Official App Store URL: [TripMate](https://apps.apple.com/tr/app/tripmate/id6761005038)**

The verified TripMate App Store link will be added here. No unverified store URL is provided.

<!-- Replace this comment with the verified official App Store link: APP_STORE_URL_HERE -->

## About the Developer

**Developer: İlker Kaya**

- [Portfolio](https://www.ilkerkaya.me/)
- [LinkedIn](https://www.linkedin.com/in/ilker-ugur-kaya/)

---

© İlker Kaya. TripMate and its associated product materials are presented for portfolio and showcase purposes.
