import Foundation
import SwiftUI

/// The two spoken languages Köprü listens for during a call.
enum CallLanguage: String, CaseIterable, Codable, Sendable {
    case english
    case turkish

    var nativeName: String {
        switch self {
        case .english: return "English"
        case .turkish: return "Türkçe"
        }
    }

    var shortCode: String {
        switch self {
        case .english: return "EN"
        case .turkish: return "TR"
        }
    }

    var locale: Locale {
        switch self {
        case .english: return Locale(identifier: "en_US")
        case .turkish: return Locale(identifier: "tr_TR")
        }
    }

    var other: CallLanguage {
        self == .english ? .turkish : .english
    }

    var targetLocale: Locale { other.locale }

    /// Language identifier used with the Translation framework (e.g. "en" → "tr").
    var sourceLanguage: Locale.Language {
        Locale.Language(identifier: self == .english ? "en" : "tr")
    }

    var targetLanguage: Locale.Language { other.sourceLanguage }

    var directionLabel: String { "\(shortCode) → \(other.shortCode)" }

    var accent: Color {
        self == .english ? Theme.englishAccent : Theme.turkishAccent
    }

    var gradient: LinearGradient {
        switch self {
        case .english:
            return LinearGradient(
                colors: [Theme.englishAccent, Theme.englishDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .turkish:
            return LinearGradient(
                colors: [Theme.turkishAccent, Theme.turkishDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}
