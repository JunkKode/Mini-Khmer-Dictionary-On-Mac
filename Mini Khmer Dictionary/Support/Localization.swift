//
//  Localization.swift
//  Mini Khmer Dictionary
//

import Combine
import Foundation
import SwiftUI

/// Supported interface languages for the app.
/// Khmer (`km`) is the default language when the user hasn't picked one yet.
nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case khmer = "km"
    case english = "en"

    /// Default language for the entire application.
    static let defaultLanguage: AppLanguage = .khmer

    static let storageKey = "appLanguage"

    /// Posted whenever the active language changes so AppKit menus and windows
    /// can refresh their titles alongside SwiftUI views.
    static let didChange = Notification.Name("AppLanguageDidChange")

    var id: String { rawValue }

    /// BCP-47 language code (`"km"` or `"en"`).
    var code: String { rawValue }

    var locale: Locale { Locale(identifier: rawValue) }

    /// Name written in the language itself so it stays recognizable in any locale.
    var nativeName: String {
        switch self {
            case .khmer: "ខ្មែរ"
            case .english: "English"
        }
    }

    /// Label shown in language pickers (uses the hardcoded inline localizer).
    var displayName: String {
        switch self {
            case .khmer:
                localized(km: "ខ្មែរ", en: "Khmer (ខ្មែរ)")
            case .english:
                localized(km: "អង់គ្លេស (English)", en: "English")
        }
    }

    /// Currently active language, defaulting to Khmer (`km`).
    static var current: AppLanguage {
        UserDefaults.standard.string(forKey: storageKey)
            .flatMap(AppLanguage.init(rawValue:)) ?? defaultLanguage
    }

    /// Returns the `.lproj` bundle for this language inside `baseBundle`,
    /// falling back to `baseBundle` if the `.lproj` folder is not present.
    /// Results are cached in memory so repeated lookups avoid filesystem hits.
    func bundle(in baseBundle: Bundle = .main) -> Bundle {
        LocalizationBundleCache.bundle(for: self, in: baseBundle)
    }

    @MainActor
    static func choose(_ language: AppLanguage) {
        LocalizationManager.shared.choose(language)
    }
}

private nonisolated enum LocalizationBundleCache {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var cache: [String: Bundle] = [:]

    static func bundle(for language: AppLanguage, in baseBundle: Bundle) -> Bundle {
        let key = "\(baseBundle.bundlePath)#\(language.rawValue)"
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolved: Bundle
        if let path = baseBundle.path(forResource: language.rawValue, ofType: "lproj"),
           let lprojBundle = Bundle(path: path) {
            resolved = lprojBundle
        } else {
            resolved = baseBundle
        }

        lock.lock()
        cache[key] = resolved
        lock.unlock()
        return resolved
    }
}

/// Shared observable state for live in-app language switching.
@MainActor
final class LocalizationManager: ObservableObject {
    static let shared = LocalizationManager()

    @Published private(set) var language: AppLanguage

    init(userDefaults: UserDefaults = .standard) {
        self.language = userDefaults.string(forKey: AppLanguage.storageKey)
            .flatMap(AppLanguage.init(rawValue:)) ?? AppLanguage.defaultLanguage
    }

    var locale: Locale { language.locale }

    var bundle: Bundle { language.bundle(in: .main) }

    func choose(_ newLanguage: AppLanguage) {
        UserDefaults.standard.set(newLanguage.rawValue, forKey: AppLanguage.storageKey)
        guard language != newLanguage else { return }
        language = newLanguage
        NotificationCenter.default.post(name: AppLanguage.didChange, object: newLanguage)
    }
}

// MARK: - Base Localization Namespace & Functions

/// Central namespace holding the two base localization functions:
/// 1. `L10n.inline(km:en:language:)` — hardcoded inline localization.
/// 2. `L10n.string(_:...)` — lookup from `Localizable.xcstrings` / `Localizable.strings`.
nonisolated enum L10n {
    private static let missingKeySentinel = "__MKD_MISSING_LOCALIZED_KEY__"

    /// **Base Function 1 (Hardcoded Localize):**
    /// Picks between inline Khmer and English text for the active language
    /// (Khmer by default).
    static func inline(
        km: String,
        en: String,
        language: AppLanguage = .current
    ) -> String {
        switch language {
            case .khmer: km
            case .english: en
        }
    }

    /// **Base Function 2 (Get from Localizable String):**
    /// Resolves `key` from the compiled `Localizable.strings` / `Localizable.xcstrings`
    /// table for the active language, falling back to the default language (Khmer)
    /// and finally to `defaultValue ?? key`.
    static func string(
        _ key: String,
        defaultValue: String? = nil,
        table: String? = nil,
        bundle: Bundle = .main,
        language: AppLanguage = .current
    ) -> String {
        let resolvedBundle = language.bundle(in: bundle)
        let value = resolvedBundle.localizedString(
            forKey: key,
            value: missingKeySentinel,
            table: table
        )
        if value != missingKeySentinel {
            return value
        }

        if language != .defaultLanguage {
            let fallbackBundle = AppLanguage.defaultLanguage.bundle(in: bundle)
            let fallback = fallbackBundle.localizedString(
                forKey: key,
                value: missingKeySentinel,
                table: table
            )
            if fallback != missingKeySentinel {
                return fallback
            }
        }

        return defaultValue ?? key
    }

    /// **Base Function 2 (Formatted Overload):**
    /// Resolves a format string by `key` from `Localizable.strings` / `Localizable.xcstrings`
    /// and formats it using the active language's locale.
    static func string(
        _ key: String,
        _ firstArgument: CVarArg,
        _ remainingArguments: CVarArg...,
        table: String? = nil,
        bundle: Bundle = .main,
        language: AppLanguage = .current
    ) -> String {
        let format = string(key, table: table, bundle: bundle, language: language)
        let allArguments: [CVarArg] = [firstArgument] + remainingArguments
        return String(format: format, locale: language.locale, arguments: allArguments)
    }
}

/// **Base Function 1 (Hardcoded Localize):**
/// Returns the inline localized text for the active language (Khmer by default).
///
/// Example:
/// ```swift
/// Text(localized(km: "ភាសា", en: "Language"))
/// ```
nonisolated func localized(
    km: String,
    en: String,
    language: AppLanguage = .current
) -> String {
    L10n.inline(km: km, en: en, language: language)
}

/// **Base Function 2 (Get from Localizable String):**
/// Looks up a localized string by `key` from `Localizable.xcstrings` / `Localizable.strings`
/// for the active language (Khmer by default).
///
/// Example:
/// ```swift
/// Text(localized("settings.title"))
/// ```
nonisolated func localized(
    _ key: String,
    defaultValue: String? = nil,
    table: String? = nil,
    bundle: Bundle = .main,
    language: AppLanguage = .current
) -> String {
    L10n.string(key, defaultValue: defaultValue, table: table, bundle: bundle, language: language)
}

/// **Base Function 2 (Formatted Overload):**
/// Looks up a localized format string by `key` from `Localizable.xcstrings` / `Localizable.strings`
/// and interpolates `firstArgument` and any additional arguments.
///
/// Example:
/// ```swift
/// Text(localized("settings.version_format", updater.currentVersion))
/// ```
nonisolated func localized(
    _ key: String,
    _ firstArgument: CVarArg,
    _ remainingArguments: CVarArg...,
    table: String? = nil,
    bundle: Bundle = .main,
    language: AppLanguage = .current
) -> String {
    let format = L10n.string(key, table: table, bundle: bundle, language: language)
    let allArguments: [CVarArg] = [firstArgument] + remainingArguments
    return String(format: format, locale: language.locale, arguments: allArguments)
}

extension String {
    /// Looks up this string as a localization key via Base Function 2 (`localized(_:)`).
    nonisolated var localized: String {
        L10n.string(self)
    }

    /// Looks up this string as a localization key for a specific `language`.
    nonisolated func localized(for language: AppLanguage, bundle: Bundle = .main) -> String {
        L10n.string(self, bundle: bundle, language: language)
    }
}

// MARK: - SwiftUI Integration

private struct AppLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .defaultLanguage
}

extension EnvironmentValues {
    /// Active in-app language (Khmer by default). Reading this in a SwiftUI view
    /// causes it to update automatically whenever the language changes.
    var appLanguage: AppLanguage {
        get { self[AppLanguageEnvironmentKey.self] }
        set { self[AppLanguageEnvironmentKey.self] = newValue }
    }
}

private struct AppLocalizationModifier: ViewModifier {
    @ObservedObject private var manager = LocalizationManager.shared

    func body(content: Content) -> some View {
        content
            .id(manager.language)
            .font(.appBody)
            // Room for the marks above and below Khmer letters.
            .lineSpacing(3)
            .environment(\.locale, manager.locale)
            .environment(\.appLanguage, manager.language)
            .environmentObject(manager)
    }
}

extension View {
    /// Connects a root SwiftUI view tree to `LocalizationManager.shared` so
    /// switching languages updates `\.locale`, `\.appLanguage`, and observers live.
    func appLocalized() -> some View {
        modifier(AppLocalizationModifier())
    }
}
