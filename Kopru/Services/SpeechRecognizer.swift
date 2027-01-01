import Foundation
import AVFoundation
import Speech
import CoreMedia

/// Runs the on-device dictation recognizers for the active call languages (English plus the
/// selected partner language, or English + Turkish + Indonesian when auto-detect is on) on one
/// `SpeechAnalyzer`, decides where utterances begin and end, and arbitrates which recognizer
/// heard the speaker.
///
/// One instance is single-use: create it, call `start()`, feed 16 kHz mono Int16 buffers through
/// `ingest(_:)`, and call `stop()` when the session ends.
final class SpeechRecognizer: @unchecked Sendable {
    struct FinalUtterance: Sendable {
        let language: CallLanguage
        let text: String
        let confidence: Double
        let audioStart: Double
        let audioEnd: Double
    }

    struct PartialHypothesis: Sendable {
        let language: CallLanguage
        let text: String
    }

    var onPartial: (@Sendable (PartialHypothesis?) -> Void)?
    var onFinal: (@Sendable (FinalUtterance) -> Void)?
    var onError: (@Sendable (String) -> Void)?

    private struct RawResult: Sendable {
        let isFinal: Bool
        let text: String
        let confidence: Double?
        let start: Double
        let end: Double
    }

    private struct PendingFinal {
        let language: CallLanguage
        let text: String
        let confidence: Double?
        let start: Double
        let end: Double
    }

    private struct VolatileState {
        let text: String
        let start: Double
        let end: Double
    }

    // MARK: - Speech pipeline

    private let languages: [CallLanguage]
    private let modules: [CallLanguage: DictationTranscriber]
    private var analyzer: SpeechAnalyzer?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var collectorTasks: [Task<Void, Never>] = []
    private var finalizeTasks: [Task<Void, Never>] = []

    // MARK: - State confined to `stateQueue`

    private let stateQueue = DispatchQueue(label: "com.irfanwani.kopru.speech-state", qos: .userInitiated)
    private let stateQueueKey = DispatchSpecificKey<Void>()

    private var tracker = VoiceActivityTracker()
    private var pendingVADSamples: [Int16] = []
    private var totalSamples = 0
    private var lastCutSample = 0
    private var isStopping = false
    private var isClosed = false

    /// When a forced cut lands in the middle of a word, the sliver of audio before the speaker
    /// pauses becomes its own tiny segment that recognizers tend to hallucinate on ("And.").
    /// Those slivers are tracked here (in seconds) and their finals are dropped.
    private var postRolloverStartSample: Int?
    private var suppressWindows: [(start: Double, end: Double)] = []

    private var pendingFinals: [CallLanguage: PendingFinal] = [:]
    private var pendingToken = 0
    private let pairTimeout: TimeInterval = 0.5
    private var lastEmittedEnd: Double = 0
    private var lastEmittedKey: String = ""
    private var lastWinner: CallLanguage?

    private var volatileByLanguage: [CallLanguage: VolatileState] = [:]
    private var lastPartialLanguage: CallLanguage?
    private var lastPartialText: String = ""
    private var lastPartialEmit = Date.distantPast
    private var partialEvalScheduled = false

    // MARK: - Init

    /// - Parameter languages: The languages to listen for, e.g. `[.english, .turkish]` in manual
    ///   mode or `[.english, .turkish, .indonesian]` when auto-detect is on. English should come
    ///   first so it wins exact ties consistently.
    init(languages: [CallLanguage]) {
        var ordered: [CallLanguage] = []
        for language in languages where !ordered.contains(language) {
            ordered.append(language)
        }
        if ordered.isEmpty { ordered = [.english, .turkish] }
        var modules: [CallLanguage: DictationTranscriber] = [:]
        for language in ordered {
            modules[language] = SpeechRecognizer.makeModule(language)
        }
        self.languages = ordered
        self.modules = modules
        stateQueue.setSpecific(key: stateQueueKey, value: ())
    }

    static func makeModule(_ language: CallLanguage) -> DictationTranscriber {
        DictationTranscriber(
            locale: language.locale,
            contentHints: [],
            transcriptionOptions: [.punctuation],
            reportingOptions: [.volatileResults],
            attributeOptions: [.transcriptionConfidence, .audioTimeRange]
        )
    }

    /// Fresh modules used for checking / installing the on-device dictation assets.
    static func modules(for languages: [CallLanguage]) -> [any SpeechModule] {
        var ordered: [CallLanguage] = []
        for language in languages where !ordered.contains(language) {
            ordered.append(language)
        }
        return ordered.map { makeModule($0) }
    }

    // MARK: - Start

    func start() async throws {
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .unbounded)
        inputContinuation = continuation

        // Start collecting before the analyzer begins producing results.
        let moduleMap = modules
        for language in languages {
            guard let module = moduleMap[language] else { continue }
            collectorTasks.append(Task.detached(priority: .userInitiated) { [weak self] in
                do {
                    for try await result in module.results {
                        self?.enqueue(language, SpeechRecognizer.makeRaw(result))
                    }
                } catch {
                    self?.handleStreamEnd(language, error: error)
                }
            })
        }

        // `ignoresResourceLimits` only exists in the macOS 27 SDK (Xcode 27+). Gate it on the
        // compiler so the project still builds with Xcode 26 and the macOS 26 SDK.
        let options: SpeechAnalyzer.Options
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) {
            options = SpeechAnalyzer.Options(
                priority: .userInitiated,
                modelRetention: .processLifetime,
                ignoresResourceLimits: true
            )
        } else {
            options = SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .processLifetime)
        }
        #else
        options = SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .processLifetime)
        #endif

        let activeModules = languages.compactMap { moduleMap[$0] }
        let analyzer = SpeechAnalyzer(
            inputSequence: stream,
            modules: activeModules,
            options: options
        )
        self.analyzer = analyzer
        DebugLog.write("speech analyzer started languages=\(languages.map(\.shortCode))")
    }

    // MARK: - Audio input

    /// Feeds one converted 16 kHz mono Int16 buffer. Safe to call from the audio thread.
    func ingest(_ buffer: AVAudioPCMBuffer) {
        guard let copy = SpeechRecognizer.copyInt16(buffer), copy.frameLength > 0 else { return }
        let samples = Array(
            UnsafeBufferPointer(start: copy.int16ChannelData![0], count: Int(copy.frameLength))
        )
        inputContinuation?.yield(AnalyzerInput(buffer: copy))
        stateQueue.async { [weak self] in
            self?.processVAD(samples)
        }
    }

    static func copyInt16(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.format.commonFormat == .pcmFormatInt16,
              let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength),
              let source = buffer.int16ChannelData else { return nil }
        copy.frameLength = buffer.frameLength
        let channels = Int(buffer.format.channelCount)
        guard let destination = copy.int16ChannelData else { return nil }
        for channel in 0..<channels {
            destination[channel].update(from: source[channel], count: Int(buffer.frameLength))
        }
        return copy
    }

    // MARK: - Voice activity + cuts

    private func processVAD(_ samples: [Int16]) {
        guard !isClosed, !isStopping else { return }
        pendingVADSamples.append(contentsOf: samples)
        totalSamples += samples.count

        let frameSize = tracker.config.frameSamples
        var offset = 0
        while pendingVADSamples.count - offset >= frameSize {
            let db = pendingVADSamples.withUnsafeBufferPointer { pointer -> Double in
                let slice = UnsafeBufferPointer(rebasing: pointer[offset..<(offset + frameSize)])
                var sum = 0.0
                for value in slice {
                    let normalized = Double(value) / 32768.0
                    sum += normalized * normalized
                }
                let rms = sqrt(sum / Double(frameSize))
                return max(-120, min(0, 20.0 * log10(max(rms, 1e-6))))
            }
            let events = tracker.process(frameDb: db)
            offset += frameSize
            for event in events {
                if case .cut(let sample) = event {
                    let cut = min(sample, totalSamples)
                    if let rolloverStart = postRolloverStartSample {
                        postRolloverStartSample = nil
                        let tailSeconds = Double(cut - rolloverStart) / 16000.0
                        if tailSeconds > 0, tailSeconds < 0.55 {
                            let window = (start: Double(rolloverStart) / 16000.0, end: Double(cut) / 16000.0)
                            suppressWindows.append(window)
                            DebugLog.write(String(format: "tail guard armed [%.2f-%.2f]", window.start, window.end))
                        }
                    }
                    let continuesSpeaking = tracker.inSpeech
                    scheduleFinalize(throughSample: cut, reason: "vad")
                    if continuesSpeaking {
                        postRolloverStartSample = cut
                    }
                }
            }
        }
        if offset > 0 {
            pendingVADSamples.removeFirst(offset)
        }
    }

    private func scheduleFinalize(throughSample sample: Int, reason: String) {
        guard sample > lastCutSample, let analyzer else { return }
        lastCutSample = sample
        let time = CMTime(value: CMTimeValue(sample), timescale: 16000)
        DebugLog.write(String(
            format: "speech cut %.2fs (%@) fed=%.2fs",
            Double(sample) / 16000.0, reason, Double(totalSamples) / 16000.0
        ))
        let task = Task.detached(priority: .userInitiated) {
            do {
                try await analyzer.finalize(through: time)
            } catch {
                DebugLog.write("finalize(through:) error: \(error)")
            }
        }
        finalizeTasks.append(task)
        if finalizeTasks.count > 32 {
            finalizeTasks.removeFirst(finalizeTasks.count - 32)
        }
    }

    // MARK: - Result collection

    private static func makeRaw(_ result: DictationTranscriber.Result) -> RawResult {
        RawResult(
            isFinal: result.isFinal,
            text: String(result.text.characters),
            confidence: LanguageHeuristics.confidence(of: result.text),
            start: seconds(result.range.start),
            end: seconds(result.range.end)
        )
    }

    private static func seconds(_ time: CMTime) -> Double {
        let value = CMTimeGetSeconds(time)
        return value.isFinite ? max(0, value) : 0
    }

    private func enqueue(_ language: CallLanguage, _ raw: RawResult) {
        stateQueue.async { [weak self] in
            self?.handle(language, raw)
        }
    }

    private func handleStreamEnd(_ language: CallLanguage, error: Error) {
        if error is CancellationError { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        DebugLog.write("speech \(language.shortCode) results ended: \(error)")
        guard !isStopping, let onError else { return }
        DispatchQueue.main.async {
            onError("Speech recognition stopped unexpectedly. Stop and start the session to try again.")
        }
    }

    private func handle(_ language: CallLanguage, _ raw: RawResult) {
        guard !isClosed else { return }
        if DebugLog.verbose {
            DebugLog.write(String(
                format: "raw %@ %@ [%.2f-%.2f] conf=%.2f | %@",
                raw.isFinal ? "FINAL" : "live", language.shortCode, raw.start, raw.end, raw.confidence ?? -1, raw.text
            ))
        }
        if raw.isFinal {
            handleFinal(language, raw)
        } else {
            handleVolatile(language, raw)
        }
    }

    // MARK: - Live partials

    private func handleVolatile(_ language: CallLanguage, _ raw: RawResult) {
        guard raw.end > lastEmittedEnd + 0.05 else { return }
        guard LanguageHeuristics.hasLetters(raw.text) else { return }
        volatileByLanguage[language] = VolatileState(text: raw.text, start: raw.start, end: raw.end)
        schedulePartialEvaluation()
    }

    private func schedulePartialEvaluation() {
        let elapsed = Date().timeIntervalSince(lastPartialEmit)
        let delay = max(0, 0.09 - elapsed)
        if delay <= 0.001 {
            evaluatePartial()
        } else if !partialEvalScheduled {
            partialEvalScheduled = true
            stateQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.partialEvalScheduled = false
                self.evaluatePartial()
            }
        }
    }

    private func evaluatePartial() {
        guard !isClosed else { return }
        let referenceEnd = languages.reduce(0.0) { partial, language in
            max(partial, volatileByLanguage[language]?.end ?? 0)
        }
        var texts: [CallLanguage: String] = [:]
        for language in languages {
            texts[language] = activeVolatileText(language, referenceEnd: referenceEnd)
        }

        let choice: LanguageHeuristics.LiveChoice?
        if let candidate = LanguageHeuristics.liveChoice(
            texts: texts,
            lastLanguage: lastWinner,
            stickyLanguage: lastPartialLanguage
        ),
           LanguageHeuristics.wordCount(candidate.text) >= 2 {
            choice = candidate
        } else {
            choice = nil
        }

        switch choice {
        case .some(let candidate):
            if candidate.language == lastPartialLanguage, candidate.text == lastPartialText { return }
            lastPartialLanguage = candidate.language
            lastPartialText = candidate.text
            lastPartialEmit = Date()
            emitPartial(PartialHypothesis(language: candidate.language, text: candidate.text))
        case .none:
            guard lastPartialLanguage != nil || !lastPartialText.isEmpty else { return }
            lastPartialLanguage = nil
            lastPartialText = ""
            lastPartialEmit = Date()
            emitPartial(nil)
        }
    }

    private func activeVolatileText(_ language: CallLanguage, referenceEnd: Double) -> String {
        guard let state = volatileByLanguage[language] else { return "" }
        guard state.end > lastEmittedEnd + 0.05 else { return "" }
        guard referenceEnd - state.end <= 0.9 else { return "" }
        return state.text
    }

    private func emitPartial(_ partial: PartialHypothesis?) {
        guard let onPartial else { return }
        DispatchQueue.main.async {
            onPartial(partial)
        }
    }

    // MARK: - Final arbitration

    private func handleFinal(_ language: CallLanguage, _ raw: RawResult) {
        // Drop hallucinated finals produced by a sub-0.55 s sliver after a mid-word forced cut.
        suppressWindows.removeAll { raw.start > $0.end + 1.5 }
        if suppressWindows.contains(where: { raw.start >= $0.start - 0.02 && raw.start <= $0.end + 0.12 }) {
            DebugLog.write(String(
                format: "tail guard dropped %@ [%.2f-%.2f] | %@", language.shortCode, raw.start, raw.end, raw.text
            ))
            lastEmittedEnd = max(lastEmittedEnd, raw.end)
            clearVolatiles(through: raw.end)
            clearPartial()
            return
        }

        let end = raw.end
        if end <= lastEmittedEnd + 0.12 {
            DebugLog.write(String(
                format: "ignored stale final %@ end=%.2f last=%.2f | %@",
                language.shortCode, end, lastEmittedEnd, raw.text
            ))
            return
        }

        let incoming = PendingFinal(
            language: language,
            text: raw.text,
            confidence: raw.confidence,
            start: raw.start,
            end: end
        )

        // Finals for the same utterance arrive from every active recognizer within a short window.
        // Collect them into one batch so the winning language is chosen against all alternatives.
        if !pendingFinals.isEmpty {
            let batchEnd = pendingFinals.values.map(\.end).max() ?? 0
            let compatible = pendingFinals[language] == nil && abs(batchEnd - end) <= 0.45
            if !compatible {
                flushPendingFinals()
            }
        }

        if pendingFinals.isEmpty {
            pendingFinals[language] = incoming
            pendingToken += 1
            let token = pendingToken
            stateQueue.asyncAfter(deadline: .now() + pairTimeout) { [weak self] in
                guard let self, self.pendingToken == token else { return }
                self.flushPendingFinals()
            }
        } else {
            pendingFinals[language] = incoming
            if pendingFinals.count >= languages.count {
                // Every recognizer reported for this window; resolve without waiting out the timer.
                flushPendingFinals()
            }
        }
    }

    private func flushPendingFinals() {
        guard !pendingFinals.isEmpty else { return }
        let batch = pendingFinals
        pendingFinals.removeAll()
        pendingToken += 1

        let windowEnd = batch.values.map(\.end).max() ?? 0
        guard windowEnd > lastEmittedEnd + 0.12 else { return }

        let ordered = languages.compactMap { batch[$0] }
        guard !ordered.isEmpty else { return }

        let hypotheses = ordered.map {
            LanguageHeuristics.Hypothesis(
                language: $0.language,
                text: $0.text,
                confidence: $0.confidence
            )
        }
        guard let resolution = LanguageHeuristics.resolveFinal(hypotheses) else {
            let summary = ordered
                .map { "\($0.language.shortCode)(\(String(format: "%.2f", $0.confidence ?? -1)))='\($0.text)'" }
                .joined(separator: " ")
            DebugLog.write("final batch rejected \(summary)")
            lastEmittedEnd = max(lastEmittedEnd, windowEnd)
            clearVolatiles(through: windowEnd)
            return
        }

        guard let winner = batch[resolution.language] else { return }
        emitFinal(
            resolution,
            winnerStart: winner.start,
            winnerEnd: winner.end,
            windowEnd: windowEnd,
            source: ordered.count > 1 ? "paired" : "lone-\(winner.language.shortCode)"
        )
    }

    private func emitFinal(
        _ resolution: LanguageHeuristics.FinalResolution,
        winnerStart: Double,
        winnerEnd: Double,
        windowEnd: Double,
        source: String
    ) {
        let delta = windowEnd - lastEmittedEnd
        guard delta > 0.1 else { return }
        lastEmittedEnd = max(lastEmittedEnd, windowEnd)
        clearVolatiles(through: windowEnd)
        clearPartial()

        let key = LanguageHeuristics.comparisonKey(resolution.text)
        if key == lastEmittedKey, delta < 1.2 {
            DebugLog.write("deduped final \(resolution.language.shortCode) | \(resolution.text)")
            return
        }
        lastEmittedKey = key
        lastWinner = resolution.language

        let final = FinalUtterance(
            language: resolution.language,
            text: resolution.text,
            confidence: resolution.confidence,
            audioStart: winnerStart,
            audioEnd: winnerEnd
        )
        DebugLog.write(String(
            format: "FINAL %@ [%.2f-%.2f] conf=%.2f src=%@ | %@",
            resolution.language.shortCode, winnerStart, winnerEnd, resolution.confidence, source, resolution.text
        ))
        if let onFinal {
            DispatchQueue.main.async {
                onFinal(final)
            }
        }
    }

    private func clearVolatiles(through windowEnd: Double) {
        // Volatiles for anything finalized at or before `windowEnd` are stale, and a losing
        // recognizer's tail often keeps running past the cut. Drop every volatile that started
        // inside the finalized window or earlier so it can't leak into the next utterance's
        // live partial; fresh volatiles arrive within a few hundred milliseconds.
        for language in languages {
            if let state = volatileByLanguage[language],
               state.end <= windowEnd + 0.05 || state.start <= windowEnd - 0.2 {
                volatileByLanguage[language] = nil
            }
        }
    }

    private func clearPartial() {
        guard lastPartialLanguage != nil || !lastPartialText.isEmpty else { return }
        lastPartialLanguage = nil
        lastPartialText = ""
        lastPartialEmit = Date()
        emitPartial(nil)
    }

    // MARK: - Stop

    /// Ends the audio stream, flushes the last utterance, and tears the analyzer down.
    func stop() async {
        let alreadyStopping: Bool = await withCheckedContinuation { continuation in
            stateQueue.async {
                if self.isStopping {
                    continuation.resume(returning: true)
                } else {
                    self.isStopping = true
                    continuation.resume(returning: false)
                }
            }
        }
        if alreadyStopping { return }
        DebugLog.write("speech stop requested")

        inputContinuation?.finish()
        inputContinuation = nil

        if let analyzer {
            let gate = ResumeOnce()
            Task.detached(priority: .userInitiated) {
                do {
                    try await analyzer.finalizeAndFinishThroughEndOfInput()
                } catch {
                    DebugLog.write("finalizeAndFinish error: \(error)")
                }
                gate.signal()
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) {
                gate.signal()
            }
            await gate.wait()
            // Give the results streams a moment to deliver the tail finals.
            try? await Task.sleep(nanoseconds: 450_000_000)
        }

        let gate = ResumeOnce()
        stateQueue.async { [weak self] in
            guard let self else { gate.signal(); return }
            self.flushPendingFinals()
            self.clearPartial()
            self.isClosed = true
            gate.signal()
        }
        await gate.wait()

        for task in collectorTasks { task.cancel() }
        collectorTasks.removeAll()
        if let analyzer {
            await analyzer.cancelAndFinishNow()
        }
        DebugLog.write("speech stop complete")
    }
}

/// Lets several racers (a completion and a timeout) wake a single continuation exactly once.
final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.lock()
            if resumed {
                lock.unlock()
                continuation.resume()
                return
            }
            self.continuation = continuation
            lock.unlock()
        }
    }

    func signal() {
        lock.lock()
        if resumed {
            lock.unlock()
            return
        }
        resumed = true
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume()
    }
}
