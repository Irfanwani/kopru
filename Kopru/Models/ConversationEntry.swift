import Foundation

enum EntryTranslationState: Equatable {
    case pending
    case done(String)
    case failed(String)

    var translatedText: String? {
        if case .done(let text) = self { return text }
        return nil
    }
}

/// One finalized utterance in the call, already translated or waiting for translation.
struct ConversationEntry: Identifiable, Equatable {
    let id: UUID
    let direction: TranslationDirection
    let sourceText: String
    let createdAt: Date
    let audioStart: Double
    let audioEnd: Double
    var translation: EntryTranslationState

    var sourceLanguage: CallLanguage { direction.source }
    var targetLanguage: CallLanguage { direction.target }

    init(
        id: UUID = UUID(),
        direction: TranslationDirection,
        sourceText: String,
        createdAt: Date = Date(),
        audioStart: Double = 0,
        audioEnd: Double = 0,
        translation: EntryTranslationState = .pending
    ) {
        self.id = id
        self.direction = direction
        self.sourceText = sourceText
        self.createdAt = createdAt
        self.audioStart = audioStart
        self.audioEnd = audioEnd
        self.translation = translation
    }
}

/// The in-progress utterance at the bottom of the conversation feed.
struct LivePartial: Identifiable, Equatable {
    let id: UUID
    let direction: TranslationDirection
    var sourceText: String
    var translation: String?
    /// The source text the currently shown `translation` was produced from. It may lag a little
    /// behind `sourceText` while the speaker keeps talking, in which case it's shown dimmed.
    var previewSource: String?
    var translationIsCurrent: Bool

    var language: CallLanguage { direction.source }
    var targetLanguage: CallLanguage { direction.target }

    init(
        id: UUID = UUID(),
        direction: TranslationDirection,
        sourceText: String,
        translation: String? = nil,
        previewSource: String? = nil,
        translationIsCurrent: Bool = false
    ) {
        self.id = id
        self.direction = direction
        self.sourceText = sourceText
        self.translation = translation
        self.previewSource = previewSource
        self.translationIsCurrent = translationIsCurrent
    }
}
