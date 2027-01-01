import Foundation

/// One translation lane: the language being spoken and the language it is translated into.
/// Köprü bridges English with Turkish and Indonesian, so there are four directions.
enum TranslationDirection: String, CaseIterable, Codable, Hashable, Sendable {
    case englishToTurkish
    case turkishToEnglish
    case englishToIndonesian
    case indonesianToEnglish

    init?(source: CallLanguage, target: CallLanguage) {
        switch (source, target) {
        case (.english, .turkish): self = .englishToTurkish
        case (.turkish, .english): self = .turkishToEnglish
        case (.english, .indonesian): self = .englishToIndonesian
        case (.indonesian, .english): self = .indonesianToEnglish
        default: return nil
        }
    }

    /// The direction bridging `partner` with English, in either direction.
    init(partner: CallLanguage, fromEnglish: Bool) {
        switch (partner, fromEnglish) {
        case (.turkish, true): self = .englishToTurkish
        case (.indonesian, true): self = .englishToIndonesian
        case (.indonesian, false): self = .indonesianToEnglish
        default: self = .turkishToEnglish
        }
    }

    var source: CallLanguage {
        switch self {
        case .englishToTurkish, .englishToIndonesian: return .english
        case .turkishToEnglish: return .turkish
        case .indonesianToEnglish: return .indonesian
        }
    }

    var target: CallLanguage {
        switch self {
        case .englishToTurkish: return .turkish
        case .englishToIndonesian: return .indonesian
        case .turkishToEnglish, .indonesianToEnglish: return .english
        }
    }

    /// The Turkish or Indonesian side of this direction.
    var partner: CallLanguage {
        source == .english ? target : source
    }

    var reversed: TranslationDirection {
        TranslationDirection(partner: partner, fromEnglish: source != .english)
    }

    var directionLabel: String {
        "\(source.shortCode) → \(target.shortCode)"
    }

    /// Language pair name with English first, e.g. "English ↔ Türkçe".
    var pairName: String {
        source == .english
            ? "\(source.nativeName) ↔ \(target.nativeName)"
            : "\(target.nativeName) ↔ \(source.nativeName)"
    }

    /// Both lanes needed to bridge English with one partner language.
    static func directions(for partner: CallLanguage) -> [TranslationDirection] {
        guard partner.isPartnerLanguage else { return [] }
        return [
            TranslationDirection(partner: partner, fromEnglish: true),
            TranslationDirection(partner: partner, fromEnglish: false)
        ]
    }

    static func directions(forPartners partners: [CallLanguage]) -> [TranslationDirection] {
        partners.flatMap { directions(for: $0) }
    }
}
