// TripMate — code sample (excerpt, simplified for the showcase)
//
// In-app language switching across 7 languages
// (English, Turkish, German, Russian, Spanish, Dutch, Swedish).
//
// String Catalogs resolve against the device language by default. TripMate lets
// travelers pick a different language inside the app, so every string, date and
// notification goes through one helper that uses the selected bundle + locale.
// The same locale is injected into the SwiftUI environment, so DatePicker,
// Text(date, style:) and number formatting follow the choice instantly.

import SwiftUI

enum AppLanguage: String, CaseIterable {
    case system
    case english = "en"
    case turkish = "tr"
    case russian = "ru"
    case german = "de"
    case spanish = "es"
    case dutch = "nl"
    case swedish = "sv"

    var locale: Locale {
        self == .system ? .autoupdatingCurrent : Locale(identifier: rawValue)
    }

    private static var stored: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .system
    }

    static var selectedLocale: Locale { stored.locale }

    static var selectedBundle: Bundle? {
        guard stored != .system,
              let path = Bundle.main.path(forResource: stored.rawValue, ofType: "lproj") else { return nil }
        return Bundle(path: path)
    }
}

/// Resolves a String Catalog entry in TripMate's in-app language rather than
/// the device language. Used by view models and services (notifications,
/// calendar export, PDF export) where SwiftUI's environment is not available.
func appLocalized(_ keyAndValue: String.LocalizationValue,
                  table: String? = nil,
                  bundle: Bundle = .main) -> String {
    String(localized: keyAndValue,
           table: table,
           bundle: AppLanguage.selectedBundle ?? bundle,
           locale: AppLanguage.selectedLocale)
}

// Usage at the root of the app:
//
// @AppStorage("appLanguage") private var appLanguage = AppLanguage.system.rawValue
//
// WindowGroup {
//     RootView()
//         .environment(\.locale, (AppLanguage(rawValue: appLanguage) ?? .system).locale)
// }
