import Foundation
import Translation
import Observation

/// Owns the translation sessions (one finals lane and one previews lane per language direction),
/// keeps them alive, and feeds them work. Only the directions needed by the current language
/// mode are active: either English ↔ the manually selected partner language, or English ↔ both
/// Turkish and Indonesian when auto-detect is on.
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
        let direction: TranslationDirection
        let role: SessionRole
    }

    /// Readiness of the finals lanes. Starting a call waits for the active directions; previews
    /// can still warm up.
    private(set) var states: [TranslationDirection: DirectionState] = Dictionary(
        uniqueKeysWithValues: TranslationDirection.allCases.map { ($0, .preparing) }
    )

    private(set) var previewStates: [TranslationDirection: DirectionState] = Dictionary(
        uniqueKeysWithValues: TranslationDirection.allCases.map { ($0, .preparing) }
    )

    /// Directions required by the current language mode. Inactive directions are not bootstrapped
    /// and do not block starting a session.
    @ObservationIgnored private(set) var activeDirections: Set<TranslationDirection> = Set(TranslationDirection.allCases)

    @ObservationIgnored var onFinalResult: ((UUID, Result<String, Error>) -> Void)?
    @ObservationIgnored var onPreviewResult: ((TranslationDirection, String, String) -> Void)?

    private struct Job {
        let id: UUID
        let text: String
    }

    @ObservationIgnored private var sessions: [SessionKey: TranslationSession] = [:]
    @ObservationIgnored private var generations: [SessionKey: Int] = [:]
    @ObservationIgnored private var directLoads: [SessionKey: Task<Void, Never>] = [:]
    @ObservationIgnored private var finalQueues: [TranslationDirection: [Job]] = [:]
    @ObservationIgnored private var pendingPreview: [TranslationDirection: String] = [:]
    @ObservationIgnored private var lastPreviewSource: [TranslationDirection: String] = [:]
    @ObservationIgnored private var workerTasks: [SessionKey: Task<Void, Never>] = [:]

    init() {
        for direction in TranslationDirection.allCases {
            for role in [SessionRole.finals, .previews] {
                let key = SessionKey(direction: direction, role: role)
                workerTasks[key] = Task { [weak self] in
                    await self?.workerLoop(for: direction, role: role)
                }
            }
        }
    }

    func state(for direction: TranslationDirection) -> DirectionState {
        states[direction] ?? .preparing
    }

    func isReady(_ direction: TranslationDirection) -> Bool {
        states[direction] == .ready
    }

    /// Updates which directions the current language mode needs. Newly activated directions that
    /// had previously failed are reset so they get another chance to prepare.
    func setActiveDirections(_ directions: Set<TranslationDirection>) {
        let newlyActive = directions.subtracting(activeDirections)
        activeDirections = directions
        for direction in newlyActive {
            // Reset only lanes that failed; lanes that are still ready keep their live session.
            if case .failed = state(for: direction, role: .finals) {
                states[direction] = .preparing
            }
            if case .failed = state(for: direction, role: .previews) {
                previewStates[direction] = .preparing
            }
        }
    }

    /// True when a lane has no session and no direct load in flight, so the app should arm the
    /// `.translationTask` host (which can also download/prepare missing language packs).
    func needsHostedAttach(_ direction: TranslationDirection, role: SessionRole = .finals) -> Bool {
        guard activeDirections.contains(direction) else { return false }
        let key = SessionKey(direction: direction, role: role)
        if sessions[key] != nil || directLoads[key] != nil { return false }
        if case .failed = state(for: direction, role: role) { return false }
        return true
    }

    private func state(for direction: TranslationDirection, role: SessionRole) -> DirectionState {
        role == .finals ? (states[direction] ?? .preparing) : (previewStates[direction] ?? .preparing)
    }

    private func setState(_ state: DirectionState, for direction: TranslationDirection, role: SessionRole) {
        if role == .finals {
            states[direction] = state
        } else {
            previewStates[direction] = state
        }
    }

    private static func failureMessage(for direction: TranslationDirection) -> String {
        "\(direction.pairName) translation isn't ready. Make sure both language packs are downloaded."
    }

    // MARK: - Direct sessions (installed language pairs)

    /// Tries to bring up every lane for the active directions. Lanes whose language pair isn't
    /// installed yet are left to the `.translationTask` fallback hosts.
    func startDirectBootstrap() {
        for direction in TranslationDirection.allCases where activeDirections.contains(direction) {
            for role in [SessionRole.finals, .previews] {
                bootstrapDirect(direction, role: role)
            }
        }
    }

    private func bootstrapDirect(_ direction: TranslationDirection, role: SessionRole) {
        let key = SessionKey(direction: direction, role: role)
        guard sessions[key] == nil, directLoads[key] == nil else { return }
        let source = direction.source.sourceLanguage
        let target = direction.target.sourceLanguage
        directLoads[key] = Task { [weak self] in
            let availability = await LanguageAvailability().status(from: source, to: target)
            guard let self else { return }
            self.directLoads[key] = nil
            guard self.activeDirections.contains(direction) else { return }
            guard availability == .installed else {
                DebugLog.write("translation direct skipped \(direction.directionLabel) \(role): pair not installed")
                return
            }
            guard self.sessions[key] == nil else { return }
            let session = TranslationSession(installedSource: source, target: target)
            await self.runDirectSession(session, direction: direction, role: role)
        }
    }

    private func runDirectSession(_ session: TranslationSession, direction: TranslationDirection, role: SessionRole) async {
        let key = SessionKey(direction: direction, role: role)
        let generation = (generations[key] ?? 0) + 1
        generations[key] = generation
        sessions[key] = session
        setState(.preparing, for: direction, role: role)
        DebugLog.write("translation direct session \(direction.directionLabel) \(role) gen=\(generation)")

        let warmed = await warmUp(session, direction: direction, role: role, key: key, generation: generation, markFailed: false)
        if !warmed {
            // Release the lane so the hosted fallback (or a later retry) can take over.
            if generations[key] == generation {
                sessions[key] = nil
                if state(for: direction, role: role) == .ready {
                    setState(.preparing, for: direction, role: role)
                }
            }
        }
    }

    // MARK: - Hosted sessions (`.translationTask`, also installs missing packs)

    /// Called from the SwiftUI `.translationTask` action. Keeps the session alive until the
    /// action's task is cancelled so queued translation work can run.
    func attach(_ direction: TranslationDirection, role: SessionRole = .finals, session: TranslationSession) async {
        let key = SessionKey(direction: direction, role: role)
        // A direct session already owns this lane; let the hosted one go.
        if sessions[key] != nil, state(for: direction, role: role) == .ready { return }

        let generation = (generations[key] ?? 0) + 1
        generations[key] = generation
        sessions[key] = session
        setState(.preparing, for: direction, role: role)
        DebugLog.write("translation attach \(direction.directionLabel) \(role) gen=\(generation)")

        defer {
            // Runs on every exit path (cancellation, failure, or session end) so the host can be re-armed.
            if generations[key] == generation {
                sessions[key] = nil
                if state(for: direction, role: role) == .ready {
                    setState(.preparing, for: direction, role: role)
                }
                DebugLog.write("translation session ended \(direction.directionLabel) \(role) gen=\(generation)")
            }
        }

        do {
            try await session.prepareTranslation()
        } catch {
            guard !Task.isCancelled, generations[key] == generation else { return }
            DebugLog.write("translation prepare failed \(direction.directionLabel) \(role): \(error)")
            setState(.failed(Self.failureMessage(for: direction)), for: direction, role: role)
            return
        }
        guard !Task.isCancelled, generations[key] == generation else { return }

        let warmed = await warmUp(session, direction: direction, role: role, key: key, generation: generation, markFailed: true)
        guard warmed else { return }

        while !Task.isCancelled, generations[key] == generation {
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
    }

    /// Clears failed states so the failed lanes can be armed again from Settings → Retry. A lane
    /// that is still ready keeps its live session and state.
    func reset(_ direction: TranslationDirection) {
        if case .failed = state(for: direction, role: .finals) {
            states[direction] = .preparing
        }
        if case .failed = state(for: direction, role: .previews) {
            previewStates[direction] = .preparing
        }
    }

    /// Translates a warm-up phrase so the first real utterance returns quickly.
    private func warmUp(
        _ session: TranslationSession,
        direction: TranslationDirection,
        role: SessionRole,
        key: SessionKey,
        generation: Int,
        markFailed: Bool
    ) async -> Bool {
        let warmup: String
        switch direction.source {
        case .english: warmup = "Hello, it's so nice to meet you."
        case .turkish: warmup = "Merhaba, tanıştığımıza çok sevindim."
        case .indonesian: warmup = "Halo, senang sekali bisa bertemu denganmu."
        }
        let started = Date()
        do {
            _ = try await session.translate(warmup)
            guard !Task.isCancelled, generations[key] == generation else { return false }
            DebugLog.write(String(
                format: "translation ready %@ %@ warmup=%.0fms gen=%d",
                direction.directionLabel, String(describing: role), Date().timeIntervalSince(started) * 1000, generation
            ))
            setState(.ready, for: direction, role: role)
            return true
        } catch {
            guard !Task.isCancelled, generations[key] == generation else { return false }
            DebugLog.write("translation warmup failed \(direction.directionLabel) \(role): \(error)")
            if markFailed {
                setState(.failed(Self.failureMessage(for: direction)), for: direction, role: role)
            }
            return false
        }
    }

    // MARK: - Work submission

    func enqueueFinal(id: UUID, direction: TranslationDirection, text: String) {
        pendingPreview[direction] = nil
        lastPreviewSource[direction] = nil
        finalQueues[direction, default: []].append(Job(id: id, text: text))
        DebugLog.write("translation queued \(direction.directionLabel) | \(text)")
    }

    func requestPreview(direction: TranslationDirection, text: String) {
        // Live previews belong to the speaker currently on screen, so drop pending previews for
        // every other direction (e.g. an English preview when the other side starts talking).
        for key in pendingPreview.keys where key != direction {
            pendingPreview[key] = nil
        }
        pendingPreview[direction] = text
    }

    func cancelPreviews() {
        pendingPreview.removeAll()
        lastPreviewSource.removeAll()
    }

    // MARK: - Workers

    private func requeue(_ job: Job, for direction: TranslationDirection) {
        var queue = finalQueues[direction] ?? []
        queue.insert(job, at: 0)
        finalQueues[direction] = queue
    }

    private func workerLoop(for direction: TranslationDirection, role: SessionRole) async {
        let key = SessionKey(direction: direction, role: role)
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 25_000_000)
            guard state(for: direction, role: role) == .ready, let session = sessions[key] else { continue }
            let generation = generations[key] ?? 0

            if role == .finals {
                await runFinalJob(for: direction, key: key, generation: generation, session: session)
            } else {
                await runPreviewJob(for: direction, key: key, generation: generation, session: session)
            }
        }
    }

    private func runFinalJob(for direction: TranslationDirection, key: SessionKey, generation: Int, session: TranslationSession) async {
        guard var queue = finalQueues[direction], !queue.isEmpty else { return }
        let job = queue.removeFirst()
        finalQueues[direction] = queue
        let started = Date()
        do {
            let response = try await session.translate(job.text)
            if generations[key] == generation, state(for: direction, role: .finals) == .ready {
                DebugLog.write(String(
                    format: "translated final %@ %.0fms | %@ => %@",
                    direction.directionLabel, Date().timeIntervalSince(started) * 1000,
                    job.text, response.targetText
                ))
                onFinalResult?(job.id, .success(response.targetText))
            } else {
                requeue(job, for: direction)
            }
        } catch {
            if generations[key] != generation || state(for: direction, role: .finals) != .ready {
                requeue(job, for: direction)
            } else {
                DebugLog.write("translation final failed \(direction.directionLabel): \(error)")
                onFinalResult?(job.id, .failure(error))
            }
        }
    }

    private func runPreviewJob(for direction: TranslationDirection, key: SessionKey, generation: Int, session: TranslationSession) async {
        guard let text = pendingPreview[direction] else { return }
        pendingPreview[direction] = nil
        guard lastPreviewSource[direction] != text else { return }
        let started = Date()
        do {
            let response = try await session.translate(text)
            if generations[key] == generation, state(for: direction, role: .previews) == .ready {
                lastPreviewSource[direction] = text
                DebugLog.write(String(
                    format: "translated preview %@ %.0fms | %@ => %@",
                    direction.directionLabel, Date().timeIntervalSince(started) * 1000,
                    text, response.targetText
                ))
                onPreviewResult?(direction, text, response.targetText)
            }
        } catch {
            DebugLog.write("translation preview failed \(direction.directionLabel): \(error)")
        }
    }
}
