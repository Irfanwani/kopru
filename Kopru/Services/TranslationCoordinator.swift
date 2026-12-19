import Foundation
import Translation
import Observation

/// Owns the translation sessions (EN→TR and TR→EN, split into a finals lane and a previews
/// lane per direction), keeps them alive, and feeds them work.
///
/// Sessions are created directly with `TranslationSession(installedSource:target:)` whenever
/// the language pair is already installed on this Mac — no SwiftUI hosting required, so startup
/// is deterministic. If a pair isn't installed yet (or the direct session doesn't warm up), the
/// app falls back to `.translationTask` hosts, whose `prepareTranslation()` can install packs.
/// Separating the lanes means a long live-preview translation never delays a finalized utterance.
@MainActor
@Observable
final class TranslationCoordinator {
    enum DirectionState: Equatable {
        case preparing
        case ready
        case failed(String)
    }

    enum SessionRole: Hashable {
        case finals
        case previews
    }

    private struct SessionKey: Hashable {
        let language: CallLanguage
        let role: SessionRole
    }

    /// Readiness of the finals lanes. Starting a call waits for these; previews can still warm up.
    private(set) var states: [CallLanguage: DirectionState] = [
        .english: .preparing,
        .turkish: .preparing
    ]

    private(set) var previewStates: [CallLanguage: DirectionState] = [
        .english: .preparing,
        .turkish: .preparing
    ]

    @ObservationIgnored var onFinalResult: ((UUID, Result<String, Error>) -> Void)?
    @ObservationIgnored var onPreviewResult: ((CallLanguage, String, String) -> Void)?

    private struct Job {
        let id: UUID
        let text: String
    }

    @ObservationIgnored private var sessions: [SessionKey: TranslationSession] = [:]
    @ObservationIgnored private var generations: [SessionKey: Int] = [:]
    @ObservationIgnored private var directLoads: [SessionKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var finalQueues: [CallLanguage: [Job]] = [.english: [], .turkish: []]
    @ObservationIgnored private var pendingPreview: [CallLanguage: String] = [:]
    @ObservationIgnored private var lastPreviewSource: [CallLanguage: String] = [:]
    @ObservationIgnored private var workerTasks: [SessionKey: Task<Void, Never>] = [:]

    init() {
        for language in CallLanguage.allCases {
            for role in [SessionRole.finals, .previews] {
                let key = SessionKey(language: language, role: role)
                workerTasks[key] = Task { [weak self] in
                    await self?.workerLoop(for: language, role: role)
                }
            }
        }
    }

    func state(for language: CallLanguage) -> DirectionState {
        states[language] ?? .preparing
    }

    func isReady(_ language: CallLanguage) -> Bool {
        states[language] == .ready
    }

    /// True when a lane has no session and no direct load in flight, so the app should arm the
    /// `.translationTask` host (which can also download/prepare missing language packs).
    func needsHostedAttach(_ language: CallLanguage, role: SessionRole = .finals) -> Bool {
        let key = SessionKey(language: language, role: role)
        if sessions[key] != nil || directLoads[key] != nil { return false }
        if case .failed = state(for: language, role: role) { return false }
        return true
    }

    private func state(for language: CallLanguage, role: SessionRole) -> DirectionState {
        role == .finals ? (states[language] ?? .preparing) : (previewStates[language] ?? .preparing)
    }

    private func setState(_ state: DirectionState, for language: CallLanguage, role: SessionRole) {
        if role == .finals {
            states[language] = state
        } else {
            previewStates[language] = state
        }
    }

    // MARK: - Direct sessions (installed language pairs)

    /// Tries to bring up every lane directly. Lanes whose language pair isn't installed yet are
    /// left to the `.translationTask` fallback hosts.
    func startDirectBootstrap() {
        for language in CallLanguage.allCases {
            for role in [SessionRole.finals, .previews] {
                bootstrapDirect(language, role: role)
            }
        }
    }

    private func bootstrapDirect(_ language: CallLanguage, role: SessionRole) {
        let key = SessionKey(language: language, role: role)
        guard sessions[key] == nil, directLoads[key] == nil else { return }
        let source = language.sourceLanguage
        let target = language.targetLanguage
        directLoads[key] = Task { [weak self] in
            let availability = await LanguageAvailability().status(from: source, to: target)
            guard let self else { return }
            self.directLoads[key] = nil
            guard availability == .installed else {
                DebugLog.write("translation direct skipped \(language.directionLabel) \(role): pair not installed")
                return
            }
            guard self.sessions[key] == nil else { return }
            let session = TranslationSession(installedSource: source, target: target)
            await self.runDirectSession(session, language: language, role: role)
        }
    }

    private func runDirectSession(_ session: TranslationSession, language: CallLanguage, role: SessionRole) async {
        let key = SessionKey(language: language, role: role)
        let generation = (generations[key] ?? 0) + 1
        generations[key] = generation
        sessions[key] = session
        setState(.preparing, for: language, role: role)
        DebugLog.write("translation direct session \(language.directionLabel) \(role) gen=\(generation)")

        let warmed = await warmUp(session, language: language, role: role, key: key, generation: generation, markFailed: false)
        if !warmed {
            // Release the lane so the hosted fallback (or a later retry) can take over.
            if generations[key] == generation {
                sessions[key] = nil
                if state(for: language, role: role) == .ready {
                    setState(.preparing, for: language, role: role)
                }
            }
        }
    }

    // MARK: - Hosted sessions (`.translationTask`, also installs missing packs)

    /// Called from the SwiftUI `.translationTask` action. Keeps the session alive until the
    /// action's task is cancelled so queued translation work can run.
    func attach(_ language: CallLanguage, role: SessionRole = .finals, session: TranslationSession) async {
        let key = SessionKey(language: language, role: role)
        // A direct session already owns this lane; let the hosted one go.
        if sessions[key] != nil, state(for: language, role: role) == .ready { return }

        let generation = (generations[key] ?? 0) + 1
        generations[key] = generation
        sessions[key] = session
        setState(.preparing, for: language, role: role)
        DebugLog.write("translation attach \(language.directionLabel) \(role) gen=\(generation)")

        defer {
            // Runs on every exit path (cancellation, failure, or session end) so the host can be re-armed.
            if generations[key] == generation {
                sessions[key] = nil
                if state(for: language, role: role) == .ready {
                    setState(.preparing, for: language, role: role)
                }
                DebugLog.write("translation session ended \(language.directionLabel) \(role) gen=\(generation)")
            }
        }

        do {
            try await session.prepareTranslation()
        } catch {
            guard !Task.isCancelled, generations[key] == generation else { return }
            DebugLog.write("translation prepare failed \(language.directionLabel) \(role): \(error)")
            setState(
                .failed("English ↔ Türkçe translation isn't ready. Make sure both language packs are downloaded."),
                for: language, role: role
            )
            return
        }
        guard !Task.isCancelled, generations[key] == generation else { return }

        let warmed = await warmUp(session, language: language, role: role, key: key, generation: generation, markFailed: true)
        guard warmed else { return }

        while !Task.isCancelled, generations[key] == generation {
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
    }

    /// Clears a failed state so the lane can be armed again from Settings → Retry.
    func reset(_ language: CallLanguage) {
        states[language] = .preparing
        previewStates[language] = .preparing
    }

    /// Translates a warm-up phrase so the first real utterance returns quickly.
    private func warmUp(
        _ session: TranslationSession,
        language: CallLanguage,
        role: SessionRole,
        key: SessionKey,
        generation: Int,
        markFailed: Bool
    ) async -> Bool {
        let warmup = language == .english ? "Hello, it's so nice to meet you." : "Merhaba, tanıştığımıza çok sevindim."
        let started = Date()
        do {
            _ = try await session.translate(warmup)
            guard !Task.isCancelled, generations[key] == generation else { return false }
            DebugLog.write(String(
                format: "translation ready %@ %@ warmup=%.0fms gen=%d",
                language.directionLabel, String(describing: role), Date().timeIntervalSince(started) * 1000, generation
            ))
            setState(.ready, for: language, role: role)
            return true
        } catch {
            guard !Task.isCancelled, generations[key] == generation else { return false }
            DebugLog.write("translation warmup failed \(language.directionLabel) \(role): \(error)")
            if markFailed {
                setState(
                    .failed("English ↔ Türkçe translation isn't ready. Make sure both language packs are downloaded."),
                    for: language, role: role
                )
            }
            return false
        }
    }

    // MARK: - Work submission

    func enqueueFinal(id: UUID, language: CallLanguage, text: String) {
        pendingPreview[language] = nil
        lastPreviewSource[language] = nil
        finalQueues[language, default: []].append(Job(id: id, text: text))
        DebugLog.write("translation queued \(language.directionLabel) | \(text)")
    }

    func requestPreview(language: CallLanguage, text: String) {
        pendingPreview[language.other] = nil
        pendingPreview[language] = text
    }

    func cancelPreviews() {
        pendingPreview.removeAll()
        lastPreviewSource.removeAll()
    }

    // MARK: - Workers

    private func requeue(_ job: Job, for language: CallLanguage) {
        var queue = finalQueues[language] ?? []
        queue.insert(job, at: 0)
        finalQueues[language] = queue
    }

    private func workerLoop(for language: CallLanguage, role: SessionRole) async {
        let key = SessionKey(language: language, role: role)
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 25_000_000)
            guard state(for: language, role: role) == .ready, let session = sessions[key] else { continue }
            let generation = generations[key] ?? 0

            if role == .finals {
                await runFinalJob(for: language, key: key, generation: generation, session: session)
            } else {
                await runPreviewJob(for: language, key: key, generation: generation, session: session)
            }
        }
    }

    private func runFinalJob(for language: CallLanguage, key: SessionKey, generation: Int, session: TranslationSession) async {
        guard var queue = finalQueues[language], !queue.isEmpty else { return }
        let job = queue.removeFirst()
        finalQueues[language] = queue
        let started = Date()
        do {
            let response = try await session.translate(job.text)
            if generations[key] == generation, state(for: language, role: .finals) == .ready {
                DebugLog.write(String(
                    format: "translated final %@ %.0fms | %@ => %@",
                    language.directionLabel, Date().timeIntervalSince(started) * 1000,
                    job.text, response.targetText
                ))
                onFinalResult?(job.id, .success(response.targetText))
            } else {
                requeue(job, for: language)
            }
        } catch {
            if generations[key] != generation || state(for: language, role: .finals) != .ready {
                requeue(job, for: language)
            } else {
                DebugLog.write("translation final failed \(language.directionLabel): \(error)")
                onFinalResult?(job.id, .failure(error))
            }
        }
    }

    private func runPreviewJob(for language: CallLanguage, key: SessionKey, generation: Int, session: TranslationSession) async {
        guard let text = pendingPreview[language] else { return }
        pendingPreview[language] = nil
        guard lastPreviewSource[language] != text else { return }
        let started = Date()
        do {
            let response = try await session.translate(text)
            if generations[key] == generation, state(for: language, role: .previews) == .ready {
                lastPreviewSource[language] = text
                DebugLog.write(String(
                    format: "translated preview %@ %.0fms | %@ => %@",
                    language.directionLabel, Date().timeIntervalSince(started) * 1000,
                    text, response.targetText
                ))
                onPreviewResult?(language, text, response.targetText)
            }
        } catch {
            DebugLog.write("translation preview failed \(language.directionLabel): \(error)")
        }
    }
}
