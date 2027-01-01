import Foundation
import SwiftUI
import AppKit
import AVFoundation
import Speech
import Translation
import Observation

/// Top-level application state: permissions, model preparation, the live session, the
/// conversation feed, and the bridge between speech recognition and translation.
@MainActor
@Observable
final class AppModel {
    enum SpeechPrepState: Equatable {
        case preparing
        case ready
        case failed(String)
    }

    private enum Keys {
        static let deviceUID = "kopru.selectedDeviceUID"
        static let alwaysOnTop = "kopru.alwaysOnTop"
        static let skipRepeatedMessages = "kopru.skipRepeatedMessages"
        static let partnerLanguage = "kopru.partnerLanguage"
        static let autoDetectLanguage = "kopru.autoDetectLanguage"
    }

    // MARK: - Observable UI state

    var entries: [ConversationEntry] = []
    var livePartial: LivePartial?
    var isRunning = false
    var isStarting = false
    var speechPrep: SpeechPrepState = .preparing
    var speechPrepProgress: Double?
    var errorMessage: String?
    var permissionDenied = false
    var level: Float = 0
    var levelHistory: [Float] = Array(repeating: 0, count: 32)
    var elapsed: TimeInterval = 0
    var devices: [AudioInputDevice] = []
    var selectedDeviceUID: String? {
        didSet {
            if let uid = selectedDeviceUID {
                UserDefaults.standard.set(uid, forKey: Keys.deviceUID)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.deviceUID)
            }
        }
    }
    var alwaysOnTop: Bool = false {
        didSet { UserDefaults.standard.set(alwaysOnTop, forKey: Keys.alwaysOnTop) }
    }
    /// Opt-in: ignore utterances that repeat the last line or its translation (e.g. reading or
    /// playing the translation back into the microphone).
    var skipRepeatedMessages: Bool = false {
        didSet { UserDefaults.standard.set(skipRepeatedMessages, forKey: Keys.skipRepeatedMessages) }
    }
    /// The language bridged with English when auto-detect is off. Picked manually by the user and
    /// saved across launches (Türkçe by default).
    var partnerLanguage: CallLanguage = .turkish {
        didSet {
            guard partnerLanguage.isPartnerLanguage else {
                partnerLanguage = oldValue
                return
            }
            guard !isLoadingPreferences else { return }
            UserDefaults.standard.set(partnerLanguage.rawValue, forKey: Keys.partnerLanguage)
            if languageBatchDepth == 0, partnerLanguage != oldValue {
                languagePreferencesDidChange()
            }
        }
    }
    /// Opt-in: detect per utterance whether the non-English side is speaking Turkish or Indonesian.
    /// Off by default — otherwise the user chooses the partner language manually.
    var autoDetectLanguage: Bool = false {
        didSet {
            guard !isLoadingPreferences else { return }
            UserDefaults.standard.set(autoDetectLanguage, forKey: Keys.autoDetectLanguage)
            if languageBatchDepth == 0, autoDetectLanguage != oldValue {
                languagePreferencesDidChange()
            }
        }
    }
    var showDevicePicker = false
    var showLanguagePicker = false
    var showSettings = false
    var feedScrollToken = 0
    var feedScrollAnimated = false
    // Hosted `.translationTask` fallbacks. They stay nil while the direct (installed-pair)
    // sessions work and are only armed by `startTranslationWatchdog()` when a lane needs them.
    var enToTrConfig: TranslationSession.Configuration?
    var trToEnConfig: TranslationSession.Configuration?
    var enToIdConfig: TranslationSession.Configuration?
    var idToEnConfig: TranslationSession.Configuration?
    var enToTrPreviewConfig: TranslationSession.Configuration?
    var trToEnPreviewConfig: TranslationSession.Configuration?
    var enToIdPreviewConfig: TranslationSession.Configuration?
    var idToEnPreviewConfig: TranslationSession.Configuration?

    // MARK: - Non-observed internals

    @ObservationIgnored let translation = TranslationCoordinator()
    @ObservationIgnored let speaker = SpeechPlayer()
    @ObservationIgnored private var capture: AudioCapture?
    @ObservationIgnored private var testFeeder: Task<Void, Never>?
    @ObservationIgnored private var currentSession: SpeechRecognizer?
    @ObservationIgnored private var activeSessionID = UUID()
    @ObservationIgnored private var timerTask: Task<Void, Never>?
    @ObservationIgnored private var prepTask: Task<Void, Never>?
    @ObservationIgnored private var translationWatchdog: Task<Void, Never>?
    @ObservationIgnored private var sessionStartDate: Date?
    @ObservationIgnored private var sessionHasRun = false
    @ObservationIgnored private var lastPreviewRequestDate = Date.distantPast
    @ObservationIgnored private var lastPreviewRequestSource = ""
    @ObservationIgnored private var suppressingRepeatedPartial = false
    /// In auto-detect mode, the last non-English language heard. English lines are translated into
    /// this language (falling back to the manual `partnerLanguage` before anything is detected).
    @ObservationIgnored private var detectedPartnerLanguage: CallLanguage?
    @ObservationIgnored private var prepGeneration = 0
    /// Suppresses per-assignment preference reactions while several language settings change together.
    @ObservationIgnored private var languageBatchDepth = 0
    /// True while `init` applies saved settings / launch-argument overrides, so property observers
    /// neither persist test overrides nor kick off preparation before setup has finished.
    @ObservationIgnored private var isLoadingPreferences = true
    @ObservationIgnored private let testAudioURL: URL?
    @ObservationIgnored private let testExitAfter: Double?
    @ObservationIgnored private let micTestDuration: Double?
    @ObservationIgnored private let testPlayback: Bool
    @ObservationIgnored private let forceSkipRepeats: Bool
    let testAudioMode: Bool

    /// True for the developer test harnesses (`--test-audio <wav>` or `--test-mic <seconds>`):
    /// they start and stop a session on their own without any UI interaction.
    private var autoTestMode: Bool { testAudioURL != nil || micTestDuration != nil }

    // MARK: - Launch

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--debug-log"), index + 1 < arguments.count {
            let url = URL(fileURLWithPath: arguments[index + 1])
            try? FileManager.default.removeItem(at: url)
            DebugLog.fileURL = url
        }
        var audioURL: URL?
        if let index = arguments.firstIndex(of: "--test-audio"), index + 1 < arguments.count {
            audioURL = URL(fileURLWithPath: arguments[index + 1])
        }
        var exitAfter: Double?
        if let index = arguments.firstIndex(of: "--test-exit-after"), index + 1 < arguments.count {
            exitAfter = Double(arguments[index + 1])
        }
        var micDuration: Double?
        if let index = arguments.firstIndex(of: "--test-mic"), index + 1 < arguments.count {
            micDuration = Double(arguments[index + 1])
        }
        DebugLog.verbose = arguments.contains("--debug-verbose")
        testAudioURL = audioURL
        testExitAfter = exitAfter
        micTestDuration = micDuration
        testPlayback = arguments.contains("--test-play")
        forceSkipRepeats = arguments.contains("--test-skip-repeats")
        testAudioMode = audioURL != nil

        alwaysOnTop = UserDefaults.standard.bool(forKey: Keys.alwaysOnTop)
        skipRepeatedMessages = UserDefaults.standard.bool(forKey: Keys.skipRepeatedMessages)
        selectedDeviceUID = UserDefaults.standard.string(forKey: Keys.deviceUID)

        // Manual language choice (default: Türkçe) and the opt-in auto-detect mode.
        var partner = CallLanguage.turkish
        if let raw = UserDefaults.standard.string(forKey: Keys.partnerLanguage),
           let saved = CallLanguage(rawValue: raw), saved.isPartnerLanguage {
            partner = saved
        }
        if let index = arguments.firstIndex(of: "--test-language"), index + 1 < arguments.count {
            switch arguments[index + 1].lowercased() {
            case "id", "indonesian", "indonesia":
                partner = .indonesian
            case "tr", "turkish", "turkce", "türkçe":
                partner = .turkish
            default:
                break
            }
        }
        partnerLanguage = partner
        autoDetectLanguage = UserDefaults.standard.bool(forKey: Keys.autoDetectLanguage)
            || arguments.contains("--test-auto-detect")
        isLoadingPreferences = false

        translation.onFinalResult = { [weak self] id, result in
            self?.handleFinalTranslation(id: id, result: result)
        }
        translation.onPreviewResult = { [weak self] direction, source, translated in
            self?.handlePreviewTranslation(direction: direction, source: source, translated: translated)
        }

        refreshDevices()
        DebugLog.write("app launched testAudio=\(audioURL?.path ?? "none") partner=\(partnerLanguage.rawValue) autoDetect=\(autoDetectLanguage) devices=\(devices.map(\.name))")
        translation.setActiveDirections(Set(activeDirections))
        translation.startDirectBootstrap()
        prepTask = Task { [weak self] in
            await self?.prepareAll()
        }
        startTranslationWatchdog()
    }

    // MARK: - Derived state

    /// Partner languages active for the current mode: the manually picked one, or both when
    /// auto-detect is on.
    var activePartnerLanguages: [CallLanguage] {
        autoDetectLanguage ? CallLanguage.partnerLanguages : [partnerLanguage]
    }

    /// Languages the speech recognizer listens for: English plus the active partner languages.
    var activeSpeechLanguages: [CallLanguage] {
        [.english] + activePartnerLanguages
    }

    /// Translation lanes needed by the current mode (two manually, four with auto-detect).
    var activeDirections: [TranslationDirection] {
        TranslationDirection.directions(forPartners: activePartnerLanguages)
    }

    /// "English ⇄ Türkçe" or "English ⇄ Türkçe / Bahasa Indonesia" in auto-detect mode.
    var languagePairSummary: String {
        "English ⇄ \(activePartnerLanguages.map(\.nativeName).joined(separator: " / "))"
    }

    /// "Türkçe" or "Türkçe / Bahasa Indonesia".
    var partnerNamesSummary: String {
        activePartnerLanguages.map(\.nativeName).joined(separator: " / ")
    }

    /// "English and Türkçe" or "English, Türkçe and Bahasa Indonesia".
    var speechLanguageSummary: String {
        let names = activeSpeechLanguages.map(\.nativeName)
        guard let last = names.last else { return "English" }
        if names.count == 1 { return last }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    var speechModelsReady: Bool { speechPrep == .ready }

    var translationReady: Bool {
        activeDirections.allSatisfy { translation.isReady($0) }
    }

    var setupReady: Bool {
        speechModelsReady && translationReady
    }

    var canStart: Bool {
        speechModelsReady && translationReady && !isRunning && !isStarting
    }

    var elapsedLabel: String {
        let total = Int(elapsed.rounded(.down))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    var activeDeviceName: String {
        if let uid = selectedDeviceUID, let device = devices.first(where: { $0.uid == uid }) {
            return device.name
        }
        if let fallback = devices.first(where: { $0.isDefault }) ?? devices.first {
            return fallback.name
        }
        return "No microphone found"
    }

    // MARK: - Preparation

    private func prepareAll() async {
        await prepareSpeechModels()
        if autoTestMode {
            let deadline = Date().addingTimeInterval(12)
            while !translationReady, !Task.isCancelled, Date() < deadline {
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
            guard !Task.isCancelled else { return }
            DebugLog.write("test mode: launching session automatically")
            startSession()
        }
    }

    func prepareSpeechModels() async {
        prepGeneration += 1
        let generation = prepGeneration
        let languages = activeSpeechLanguages
        let names = languages.map(\.nativeName)
        let languageList = names.count > 1
            ? names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
            : names.first ?? "English"
        speechPrep = .preparing
        speechPrepProgress = nil
        DebugLog.write("preparing speech assets for \(languages.map(\.shortCode))")
        do {
            let modules = SpeechRecognizer.modules(for: languages)
            var status = await AssetInventory.status(forModules: modules)
            DebugLog.write("speech asset status=\(status)")
            if status == .unsupported {
                throw NSError(
                    domain: "Kopru", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "On-device \(languageList) dictation isn't supported on this Mac."]
                )
            }
            // `assetInstallationRequest` can return nil on the first call while the inventory
            // resolves or stages assets that are already on disk, so re-check instead of failing.
            var attempts = 0
            while status != .installed {
                try Task.checkCancellation()
                guard generation == prepGeneration else { return }
                attempts += 1
                if attempts > 45 {
                    throw NSError(
                        domain: "Kopru", code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "The \(languageList) dictation models couldn't be prepared. Check your internet connection and try again."]
                    )
                }
                if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) {
                    let progress = request.progress
                    let poller = Task { @MainActor [weak self] in
                        while !Task.isCancelled {
                            guard let self, self.prepGeneration == generation else { return }
                            self.speechPrepProgress = progress.fractionCompleted
                            try? await Task.sleep(nanoseconds: 120_000_000)
                        }
                    }
                    defer { poller.cancel() }
                    try await request.downloadAndInstall()
                } else {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                }
                try Task.checkCancellation()
                guard generation == prepGeneration else { return }
                status = await AssetInventory.status(forModules: modules)
                DebugLog.write("speech asset status after attempt \(attempts)=\(status)")
            }
            try Task.checkCancellation()
            guard generation == prepGeneration else { return }
            speechPrepProgress = 1.0
            speechPrep = .ready
            DebugLog.write("speech assets ready for \(languages.map(\.shortCode))")
        } catch is CancellationError {
            DebugLog.write("speech prep cancelled")
        } catch {
            guard generation == prepGeneration, !Task.isCancelled else {
                DebugLog.write("speech prep cancelled")
                return
            }
            DebugLog.write("speech prep failed: \(error)")
            speechPrep = .failed(error.localizedDescription)
        }
    }

    func retrySpeechPreparation() {
        guard !isRunning, !isStarting else { return }
        errorMessage = nil
        prepTask?.cancel()
        prepTask = Task { [weak self] in
            await self?.prepareSpeechModels()
        }
    }

    /// Switches to manual mode with `language` as the partner language (used by the language chip;
    /// turning auto-detect off makes the explicit choice take effect).
    func choosePartnerLanguage(_ language: CallLanguage) {
        guard language.isPartnerLanguage, !isRunning, !isStarting else { return }
        updateLanguagePreferences(autoDetect: false, partner: language)
    }

    /// Turns auto-detect on or off while idle. Keeps the manual partner language as the fallback
    /// used for English lines until a non-English language is heard.
    func setAutoDetectLanguage(_ enabled: Bool) {
        guard !isRunning, !isStarting else { return }
        updateLanguagePreferences(autoDetect: enabled, partner: nil)
    }

    private func updateLanguagePreferences(autoDetect: Bool?, partner: CallLanguage?) {
        let newAuto = autoDetect ?? autoDetectLanguage
        let newPartner = partner ?? partnerLanguage
        guard newAuto != autoDetectLanguage || newPartner != partnerLanguage else { return }
        languageBatchDepth += 1
        autoDetectLanguage = newAuto
        partnerLanguage = newPartner
        languageBatchDepth -= 1
        languagePreferencesDidChange()
    }

    /// Re-targets the speech models, translation lanes and hosted fallbacks when the user changes
    /// the partner language or toggles auto-detect. Language controls are disabled during a
    /// session, so this only runs while idle.
    private func languagePreferencesDidChange() {
        guard !isRunning, !isStarting else { return }
        DebugLog.write("language prefs changed partner=\(partnerLanguage.rawValue) autoDetect=\(autoDetectLanguage)")
        detectedPartnerLanguage = nil
        livePartial = nil
        resetLiveState()

        let directions = Set(activeDirections)
        translation.setActiveDirections(directions)
        for direction in TranslationDirection.allCases where !directions.contains(direction) {
            setConfig(nil, for: direction, role: .finals)
            setConfig(nil, for: direction, role: .previews)
        }
        translation.startDirectBootstrap()
        let pending = pendingHostedLanes()
        if !pending.isEmpty {
            armHostedLanes(pending, delay: 120_000_000)
        }

        prepTask?.cancel()
        prepTask = Task { [weak self] in
            await self?.prepareSpeechModels()
        }
    }

    // MARK: - Devices

    func refreshDevices() {
        devices = AudioDevices.inputDevices()
        if let uid = selectedDeviceUID, !devices.contains(where: { $0.uid == uid }) {
            selectedDeviceUID = nil
        }
    }

    func selectDevice(_ device: AudioInputDevice) {
        selectedDeviceUID = device.isDefault ? nil : device.uid
    }

    func isSelected(_ device: AudioInputDevice) -> Bool {
        if let uid = selectedDeviceUID {
            return device.uid == uid
        }
        return device.isDefault
    }

    // MARK: - Session control

    func toggleSession() {
        if isRunning || isStarting {
            stopSession()
        } else {
            startSession()
        }
    }

    func startSession() {
        guard !isRunning, !isStarting else { return }
        errorMessage = nil
        permissionDenied = false
        isStarting = true
        let sessionID = UUID()
        activeSessionID = sessionID
        resetLiveState()
        livePartial = nil
        detectedPartnerLanguage = nil
        Task { [weak self] in
            await self?.beginSession(id: sessionID)
        }
    }

    private func beginSession(id: UUID) async {
        defer { isStarting = false }
        guard id == activeSessionID else { return }

        if speechPrep != .ready {
            await prepareSpeechModels()
        }
        guard case .ready = speechPrep else {
            errorMessage = "On-device speech models aren't ready yet. Try again in a moment."
            return
        }

        if !autoTestMode {
            let granted = await ensureMicrophonePermission()
            guard id == activeSessionID else { return }
            if !granted {
                permissionDenied = true
                errorMessage = "Köprü needs microphone access to hear the call. Turn it on in System Settings › Privacy & Security › Microphone."
                return
            }
        }

        let session = SpeechRecognizer(languages: activeSpeechLanguages)
        session.onFinal = { [weak self] final in
            DispatchQueue.main.async {
                self?.handleFinal(final, sessionID: id)
            }
        }
        session.onPartial = { [weak self] partial in
            DispatchQueue.main.async {
                self?.handlePartial(partial, sessionID: id)
            }
        }
        session.onError = { [weak self] message in
            DispatchQueue.main.async {
                self?.handleSessionError(message, sessionID: id)
            }
        }

        do {
            try await session.start()
        } catch {
            DebugLog.write("speech start failed: \(error)")
            errorMessage = "Speech recognition couldn't start: \(error.localizedDescription)"
            return
        }
        guard id == activeSessionID else {
            Task { await session.stop() }
            return
        }
        currentSession = session

        if let url = testAudioURL {
            DebugLog.write("starting test audio feeder \(url.path)")
            sessionStartDate = Date()
            sessionHasRun = true
            elapsed = 0
            isRunning = true
            startTimer()
            testFeeder = Task { @MainActor [weak self] in
                await self?.runTestFeeder(url: url, session: session, sessionID: id)
            }
            return
        }

        let capture = AudioCapture(
            onBuffer: { buffer in session.ingest(buffer) },
            onLevel: { [weak self] level in self?.pushLevel(level) }
        )
        let deviceID = devices.first(where: { $0.uid == selectedDeviceUID })?.id
        do {
            try capture.start(deviceID: deviceID)
        } catch {
            DebugLog.write("audio capture start failed: \(error)")
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "The microphone couldn't start."
            Task { await session.stop() }
            return
        }
        guard id == activeSessionID else {
            capture.stop()
            Task { await session.stop() }
            return
        }
        self.capture = capture
        sessionStartDate = Date()
        sessionHasRun = true
        elapsed = 0
        isRunning = true
        startTimer()
        DebugLog.write("session started id=\(id) device=\(deviceID.map(String.init) ?? "default")")

        if let duration = micTestDuration {
            DebugLog.write("mic test: stopping automatically in \(duration)s")
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(0, duration) * 1_000_000_000))
                self?.stopSession()
            }
        }
    }

    func stopSession() {
        guard isRunning || isStarting || currentSession != nil else { return }
        let wasRunning = isRunning
        let wasStarting = isStarting
        let oldSession = currentSession
        let sessionID = activeSessionID

        testFeeder?.cancel()
        testFeeder = nil
        capture?.stop()
        capture = nil
        isRunning = false
        isStarting = false
        timerTask?.cancel()
        timerTask = nil
        livePartial = nil
        resetLiveState()
        pushLevel(0)

        // A start that hasn't produced a session yet can be cancelled outright; a running
        // session keeps its id so the flushed tail utterance still reaches the feed.
        if wasStarting && !wasRunning {
            activeSessionID = UUID()
            currentSession = nil
        }
        DebugLog.write("stop requested for \(sessionID)")

        guard let oldSession else { return }
        Task { [weak self] in
            await oldSession.stop()
            guard let self else { return }
            if self.currentSession === oldSession {
                self.currentSession = nil
            }
            DebugLog.write("stop completed for \(sessionID)")
            self.finishTestRunIfNeeded()
        }
    }

    private func finishTestRunIfNeeded() {
        guard autoTestMode, let delay = testExitAfter else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            DebugLog.write("test run complete, terminating")
            NSApp.terminate(nil)
        }
    }

    private func ensureMicrophonePermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    private func startTimer() {
        timerTask?.cancel()
        let start = sessionStartDate ?? Date()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                guard let self, self.isRunning else { break }
                self.elapsed = Date().timeIntervalSince(start)
            }
        }
    }

    private func resetLiveState() {
        lastPreviewRequestSource = ""
        lastPreviewRequestDate = .distantPast
        suppressingRepeatedPartial = false
        translation.cancelPreviews()
    }

    // MARK: - Repeat filter

    /// True when the opt-in repeat filter is on (or a test harness forces it for this run).
    private var repeatFilterEnabled: Bool { skipRepeatedMessages || forceSkipRepeats }

    private func repeatMatch(for text: String) -> RepeatFilter.Match? {
        guard repeatFilterEnabled, let last = entries.last else { return nil }
        return RepeatFilter.match(
            text,
            lastMessage: last.sourceText,
            lastTranslation: last.translation.translatedText
        )
    }

    private func isEchoInProgress(_ text: String) -> Bool {
        guard repeatFilterEnabled, let last = entries.last else { return false }
        return RepeatFilter.isEchoInProgress(
            text,
            lastMessage: last.sourceText,
            lastTranslation: last.translation.translatedText
        )
    }

    private func bumpFeedScroll(animated: Bool) {
        feedScrollAnimated = animated
        feedScrollToken &+= 1
    }

    // MARK: - Input level

    func pushLevel(_ newLevel: Float) {
        level = newLevel
        levelHistory.removeFirst()
        levelHistory.append(newLevel)
    }

    // MARK: - Speech callbacks

    private func handleSessionError(_ message: String, sessionID: UUID) {
        guard sessionID == activeSessionID else { return }
        errorMessage = message
    }

    private func handlePartial(_ partial: SpeechRecognizer.PartialHypothesis?, sessionID: UUID) {
        guard sessionID == activeSessionID else { return }
        guard let partial else {
            livePartial = nil
            suppressingRepeatedPartial = false
            return
        }
        let text = partial.text
        // When the repeat filter is on, an echo of the last line (or its translation) should not
        // flash up as a live card or trigger preview translations while it is being spoken.
        if isEchoInProgress(text) {
            if livePartial != nil {
                livePartial = nil
                resetLiveState()
            }
            if !suppressingRepeatedPartial {
                suppressingRepeatedPartial = true
                DebugLog.write("suppressing repeated partial \(partial.language.shortCode) | \(text)")
            }
            return
        }
        suppressingRepeatedPartial = false
        let direction = resolvedDirection(for: partial.language)
        if var existing = livePartial, existing.direction == direction {
            guard existing.sourceText != text else { return }
            existing.sourceText = text
            existing.translationIsCurrent = existing.previewSource.map {
                LanguageHeuristics.comparisonKey($0) == LanguageHeuristics.comparisonKey(text)
            } ?? false
            livePartial = existing
        } else {
            livePartial = LivePartial(direction: direction, sourceText: text)
            translation.cancelPreviews()
            lastPreviewRequestSource = ""
            lastPreviewRequestDate = .distantPast
        }
        bumpFeedScroll(animated: false)
        maybeRequestPreview()
    }

    /// Source → target lane for an utterance in the current language mode. English is bridged
    /// into the last non-English language heard in auto-detect mode (or the manual partner before
    /// anything is detected); Turkish and Indonesian always translate into English.
    private func resolvedDirection(for source: CallLanguage) -> TranslationDirection {
        if source == .english {
            let target = autoDetectLanguage ? (detectedPartnerLanguage ?? partnerLanguage) : partnerLanguage
            return TranslationDirection(partner: target, fromEnglish: true)
        }
        return TranslationDirection(partner: source, fromEnglish: false)
    }

    private func maybeRequestPreview() {
        guard let partial = livePartial else { return }
        let text = partial.sourceText
        guard LanguageHeuristics.wordCount(text) >= 2 else { return }
        guard text != lastPreviewRequestSource else { return }
        let now = Date()
        guard now.timeIntervalSince(lastPreviewRequestDate) >= 0.55 else { return }
        lastPreviewRequestDate = now
        lastPreviewRequestSource = text
        translation.requestPreview(direction: partial.direction, text: text)
        DebugLog.write("preview requested \(partial.direction.directionLabel) | \(text)")
    }

    private func handlePreviewTranslation(direction: TranslationDirection, source: String, translated: String) {
        guard var partial = livePartial, partial.direction == direction else { return }

        // The live transcript keeps growing while a preview is being translated, so an exact
        // match is rare. Accept the result when it was translated from a prefix of what is on
        // screen now; it is shown dimmed until a fresher preview catches up.
        let current = LanguageHeuristics.comparisonKey(partial.sourceText)
        let preview = LanguageHeuristics.comparisonKey(source)
        guard !preview.isEmpty else { return }
        let isExact = current == preview
        let isPrefix = current.hasPrefix(preview + " ")
        guard isExact || isPrefix else { return }

        if let shown = partial.previewSource.map({ LanguageHeuristics.comparisonKey($0) }),
           shown.count > preview.count, !isExact {
            return // Never replace a longer (fresher) preview with an older, shorter one.
        }

        partial.translation = translated
        partial.previewSource = source
        partial.translationIsCurrent = isExact
        livePartial = partial
    }

    private func handleFinal(_ final: SpeechRecognizer.FinalUtterance, sessionID: UUID) {
        guard sessionID == activeSessionID else { return }
        if let match = repeatMatch(for: final.text) {
            livePartial = nil
            resetLiveState()
            DebugLog.write(String(
                format: "skipped repeat of %@ %@ conf=%.2f | %@",
                match.rawValue, final.language.shortCode, final.confidence, final.text
            ))
            return
        }
        if autoDetectLanguage, final.language != .english, final.language.isPartnerLanguage {
            detectedPartnerLanguage = final.language
        }
        let direction = resolvedDirection(for: final.language)
        let entry = ConversationEntry(
            direction: direction,
            sourceText: final.text,
            audioStart: final.audioStart,
            audioEnd: final.audioEnd
        )
        entries.append(entry)
        livePartial = nil
        resetLiveState()
        translation.enqueueFinal(id: entry.id, direction: direction, text: final.text)
        bumpFeedScroll(animated: true)
        DebugLog.write(String(
            format: "entry added %@ conf=%.2f | %@",
            direction.directionLabel, final.confidence, final.text
        ))
    }

    // MARK: - Translation callbacks

    private func handleFinalTranslation(id: UUID, result: Result<String, Error>) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        switch result {
        case .success(let text):
            entries[index].translation = .done(text)
            // A finished translation makes the card grow; keep the newest card fully in view.
            if index == entries.count - 1 {
                bumpFeedScroll(animated: true)
            }
            if testPlayback {
                playTranslation(for: entries[index])
            }
        case .failure(let error):
            entries[index].translation = .failed("Translation didn't come through.")
            DebugLog.write("translation failure for \(id): \(error)")
        }
    }

    func retryTranslation(entryID: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else { return }
        guard case .failed = entries[index].translation else { return }
        entries[index].translation = .pending
        let entry = entries[index]
        translation.enqueueFinal(id: entry.id, direction: entry.direction, text: entry.sourceText)
    }

    /// Speaks the translation of a finished entry aloud (never the original line), or stops it
    /// if that entry is already playing.
    func playTranslation(for entry: ConversationEntry) {
        guard let translated = entry.translation.translatedText else { return }
        speaker.toggle(entryID: entry.id, text: translated, language: entry.targetLanguage)
    }

    func translationConfig(for direction: TranslationDirection) -> TranslationSession.Configuration {
        TranslationSession.Configuration(
            source: direction.source.sourceLanguage,
            target: direction.target.sourceLanguage
        )
    }

    func retryTranslationDirection(_ direction: TranslationDirection) {
        translation.reset(direction)
        armHostedLanes([(direction, .finals), (direction, .previews)], delay: 150_000_000)
    }

    /// Direct `TranslationSession(installedSource:target:)` sessions handle pairs that are already
    /// installed. For anything else — first run where packs still need downloading, or a session
    /// that dropped — the watchdog arms the `.translationTask` hosts, whose `prepareTranslation()`
    /// can install missing packs. This covers `.translationTask` occasionally not starting at
    /// launch (for example when the window appears behind another full-screen app).
    private func startTranslationWatchdog() {
        translationWatchdog = Task { [weak self] in
            var hostedAttempts = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self else { return }
                let pending = self.pendingHostedLanes()
                guard !pending.isEmpty else {
                    hostedAttempts = 0
                    continue
                }
                guard hostedAttempts < 16 else { continue }
                hostedAttempts += 1
                DebugLog.write("translation watchdog: arming hosted fallback for \(pending.count) lane(s) (attempt \(hostedAttempts))")
                self.armHostedLanes(pending, delay: 120_000_000)
            }
        }
    }

    private func pendingHostedLanes() -> [(TranslationDirection, TranslationCoordinator.SessionRole)] {
        var pending: [(TranslationDirection, TranslationCoordinator.SessionRole)] = []
        for direction in TranslationDirection.allCases {
            for role in [TranslationCoordinator.SessionRole.finals, .previews] {
                if translation.needsHostedAttach(direction, role: role) {
                    pending.append((direction, role))
                }
            }
        }
        return pending
    }

    private func armHostedLanes(_ lanes: [(TranslationDirection, TranslationCoordinator.SessionRole)], delay: UInt64) {
        for (direction, role) in lanes {
            setConfig(nil, for: direction, role: role)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                guard let self, self.translation.needsHostedAttach(direction, role: role) else { return }
                self.setConfig(self.translationConfig(for: direction), for: direction, role: role)
            }
        }
    }

    private func setConfig(
        _ config: TranslationSession.Configuration?,
        for direction: TranslationDirection,
        role: TranslationCoordinator.SessionRole
    ) {
        switch (direction, role) {
        case (.englishToTurkish, .finals): enToTrConfig = config
        case (.turkishToEnglish, .finals): trToEnConfig = config
        case (.englishToIndonesian, .finals): enToIdConfig = config
        case (.indonesianToEnglish, .finals): idToEnConfig = config
        case (.englishToTurkish, .previews): enToTrPreviewConfig = config
        case (.turkishToEnglish, .previews): trToEnPreviewConfig = config
        case (.englishToIndonesian, .previews): enToIdPreviewConfig = config
        case (.indonesianToEnglish, .previews): idToEnPreviewConfig = config
        }
    }

    // MARK: - Conversation actions

    func clearConversation() {
        speaker.stop()
        entries.removeAll()
        livePartial = nil
        resetLiveState()
        if !isRunning {
            elapsed = 0
            sessionHasRun = false
            levelHistory = Array(repeating: 0, count: levelHistory.count)
        }
    }

    func dismissError() {
        errorMessage = nil
        permissionDenied = false
    }

    func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Test audio feeder

    private func runTestFeeder(url: URL, session: SpeechRecognizer, sessionID: UUID) async {
        DebugLog.write("test feeder starting")
        do {
            let file = try AVAudioFile(forReading: url)
            let inputFormat = file.processingFormat
            guard let outputFormat = AVAudioFormat(
                commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true
            ), let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
                throw NSError(domain: "Kopru", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unsupported test audio format."])
            }
            let inputCapacity: AVAudioFrameCount = 4800
            let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: inputCapacity)!
            let outputBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: 1600)!
            var reachedEnd = false
            var fedSamples = 0
            let started = Date()

            while !Task.isCancelled {
                guard sessionID == activeSessionID, isRunning else { break }
                outputBuffer.frameLength = 0
                var conversionError: NSError?
                let status = converter.convert(to: outputBuffer, error: &conversionError) { _, outStatus in
                    if reachedEnd {
                        outStatus.pointee = .endOfStream
                        return nil
                    }
                    let remaining = file.length - file.framePosition
                    if remaining <= 0 {
                        reachedEnd = true
                        outStatus.pointee = .endOfStream
                        return nil
                    }
                    let count = min(inputCapacity, AVAudioFrameCount(remaining))
                    inputBuffer.frameLength = 0
                    do {
                        try file.read(into: inputBuffer, frameCount: count)
                    } catch {
                        reachedEnd = true
                        outStatus.pointee = .endOfStream
                        return nil
                    }
                    outStatus.pointee = .haveData
                    return inputBuffer
                }
                if status == .error {
                    DebugLog.write("test feeder conversion error: \(String(describing: conversionError))")
                    break
                }
                if outputBuffer.frameLength > 0 {
                    let count = Int(outputBuffer.frameLength)
                    let samples = Array(UnsafeBufferPointer(start: outputBuffer.int16ChannelData![0], count: count))
                    pushLevel(AudioMath.normalizedLevel(db: AudioMath.dbFs(int16: samples)))
                    if let copy = SpeechRecognizer.copyInt16(outputBuffer) {
                        session.ingest(copy)
                    }
                    fedSamples += count
                    let target = Double(fedSamples) / 16000.0
                    let wall = Date().timeIntervalSince(started)
                    if target + 0.03 > wall {
                        try? await Task.sleep(nanoseconds: UInt64(max(0, target - wall + 0.02) * 1_000_000_000))
                    }
                }
                if status == .endOfStream { break }
                if reachedEnd, status != .haveData { break }
            }

            guard !Task.isCancelled, sessionID == activeSessionID, isRunning else { return }
            DebugLog.write("test feeder finished")
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard sessionID == activeSessionID, isRunning else { return }
            stopSession()
        } catch {
            DebugLog.write("test feeder failed: \(error)")
            guard sessionID == activeSessionID else { return }
            errorMessage = "Test audio couldn't be read: \(error.localizedDescription)"
            stopSession()
        }
    }
}
