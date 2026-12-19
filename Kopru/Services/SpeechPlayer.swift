import AVFoundation
import Foundation
import Observation

/// Speaks translated lines aloud using the system voice for the translation's language.
/// Only one line plays at a time; starting another line, or calling `stop()`, cancels the
/// current one.
@MainActor
@Observable
final class SpeechPlayer: NSObject, AVSpeechSynthesizerDelegate {
    /// The entry whose translation is currently being spoken, if any.
    private(set) var speakingEntryID: UUID?

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var currentUtterance: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Starts speaking `text` in `language`, or stops if `entryID` is already playing.
    func toggle(entryID: UUID, text: String, language: CallLanguage) {
        if speakingEntryID == entryID {
            stop()
            return
        }
        stop()

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = Self.voice(for: language)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = 1
        utterance.volume = 1

        currentUtterance = utterance
        speakingEntryID = entryID
        synthesizer.speak(utterance)
        let voiceName = utterance.voice.map { "\($0.name) [\($0.language)]" } ?? "default"
        DebugLog.write("speech play start \(language.shortCode) voice=\(voiceName) chars=\(trimmed.count)")
    }

    /// Stops any ongoing playback.
    func stop() {
        guard currentUtterance != nil || synthesizer.isSpeaking else { return }
        // Clear the current utterance first so the asynchronous cancel callback for it is ignored.
        currentUtterance = nil
        speakingEntryID = nil
        synthesizer.stopSpeaking(at: .immediate)
        DebugLog.write("speech play stopped")
    }

    // MARK: - AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.finish(utterance)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.finish(utterance)
        }
    }

    private func finish(_ utterance: AVSpeechUtterance) {
        guard utterance === currentUtterance else { return }
        currentUtterance = nil
        speakingEntryID = nil
        DebugLog.write("speech play finished")
    }

    /// Picks the system voice for the language being spoken. `CallLanguage.locale` uses an
    /// underscore (`tr_TR`), while `AVSpeechSynthesisVoice` expects a BCP-47 identifier (`tr-TR`).
    private static func voice(for language: CallLanguage) -> AVSpeechSynthesisVoice? {
        let identifier = language.locale.identifier.replacingOccurrences(of: "_", with: "-")
        if let voice = AVSpeechSynthesisVoice(language: identifier) {
            return voice
        }
        let prefix = language == .turkish ? "tr" : "en"
        return AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix(prefix) }
    }
}
