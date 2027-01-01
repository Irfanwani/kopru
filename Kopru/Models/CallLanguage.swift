import Foundation
import SwiftUI

/// The spoken languages Köprü can recognize during a call: English plus the partner languages
/// (Turkish and Indonesian). English is always bridged with one partner language — either the one
/// the user picks manually, or whichever one auto-detect hears.
enum CallLanguage: String, CaseIterable, Codable, Sendable {
    case english
    case turkish
    case indonesian

    /// Languages that can be bridged with English, in picker order.
    static let partnerLanguages: [CallLanguage] = [.turkish, .indonesian]

    var nativeName: String {
        switch self {
        case .english: return "English"
        case .turkish: return "Türkçe"
        case .indonesian: return "Bahasa Indonesia"
        }
    }

    var shortCode: String {
        switch self {
        case .english: return "EN"
        case .turkish: return "TR"
        case .indonesian: return "ID"
        }
    }

    /// Language code used with the Translation framework and system voices (e.g. "en", "tr", "id").
    var languageCode: String {
        switch self {
        case .english: return "en"
        case .turkish: return "tr"
        case .indonesian: return "id"
        }
    }

    var locale: Locale {
        switch self {
        case .english: return Locale(identifier: "en_US")
        case .turkish: return Locale(identifier: "tr_TR")
        case .indonesian: return Locale(identifier: "id_ID")
        }
    }

    var sourceLanguage: Locale.Language {
        Locale.Language(identifier: languageCode)
    }

    var isPartnerLanguage: Bool { self != .english }

    var accent: Color {
        switch self {
        case .english: return Theme.englishAccent
        case .turkish: return Theme.turkishAccent
        case .indonesian: return Theme.indonesianAccent
        }
    }

    var deepAccent: Color {
        switch self {
        case .english: return Theme.englishDeep
        case .turkish: return Theme.turkishDeep
        case .indonesian: return Theme.indonesianDeep
        }
    }

    var gradient: LinearGradient {
        LinearGradient(
            colors: [accent, deepAccent],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
