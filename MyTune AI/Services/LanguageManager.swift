//
//  LanguageManager.swift
//  MyTune AI
//
//  Manages app UI language. Default: English. User can change in Settings.
//

import SwiftUI

/// Supported app languages.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case en
    case es
    case ja
    case ko
    case fr
    case de
    case pt
    case it

    var id: String { rawValue }

    /// Display name in the language itself (for Settings picker).
    var displayName: String {
        switch self {
        case .system: return "System Default"
        case .en: return "English"
        case .es: return "Español"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .pt: return "Português"
        case .it: return "Italiano"
        }
    }

    /// Locale for this language (used for formatting when needed).
    var locale: Locale {
        switch self {
        case .system:
            return Locale.current
        default:
            return Locale(identifier: rawValue)
        }
    }
}

/// Single source of truth for app UI language. Persisted in UserDefaults.
@Observable
final class LanguageManager {
    static let shared = LanguageManager()

    private let userDefaultsKey = "app_language"

    /// Current app language. Changes trigger bundle update and UI refresh.
    var currentLanguage: AppLanguage {
        didSet {
            guard currentLanguage != oldValue else { return }
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: userDefaultsKey)
            updateBundle()
        }
    }

    /// Bundle for the current language. Use this for localized strings.
    private(set) var bundle: Bundle = .main

    /// Language code (e.g. "en", "ja") for .id() refresh.
    var currentLanguageCode: String { resolvedLanguageCode }

    private func updateBundle() {
        let code = resolvedLanguageCode
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let newBundle = Bundle(path: path) {
            self.bundle = newBundle
        } else {
            self.bundle = .main
        }
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: userDefaultsKey) ?? "en"
        self.currentLanguage = AppLanguage(rawValue: saved) ?? .en
        updateBundle()
    }

    func setLanguage(_ language: AppLanguage) {
        currentLanguage = language
    }

    private var resolvedLanguageCode: String {
        switch currentLanguage {
        case .system:
            return Bundle.main.preferredLocalizations.first ?? "en"
        default:
            return currentLanguage.rawValue
        }
    }
}
