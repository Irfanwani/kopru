import XCTest

final class VoiceActivityTrackerTests: XCTestCase {
    private let speechDb = -20.0
    private let silenceDb = -70.0

    /// Feeds calibration frames at the given level and returns the tracker ready for speech.
    /// With the default 25-frame calibration, live speech starts at global frame index 25.
    private func makeTracker(noiseFloorDb: Double = -70.0) -> VoiceActivityTracker {
        var tracker = VoiceActivityTracker()
        for _ in 0..<tracker.config.calibrationFrames {
            _ = tracker.process(frameDb: noiseFloorDb)
        }
        return tracker
    }

    private func feed(_ tracker: inout VoiceActivityTracker, db: Double, frames: Int) -> [VoiceActivityTracker.Event] {
        var events: [VoiceActivityTracker.Event] = []
        for _ in 0..<frames {
            events.append(contentsOf: tracker.process(frameDb: db))
        }
        return events
    }

    private func cuts(in events: [VoiceActivityTracker.Event]) -> [Int] {
        events.compactMap {
            if case .cut(let sample) = $0 { return sample }
            return nil
        }
    }

    func testSilenceCutHappensAfterConfiguredPause() {
        var tracker = makeTracker()
        let calibration = tracker.config.calibrationFrames
        let pause = tracker.config.silenceCutFrames
        XCTAssertEqual(calibration, 25)
        XCTAssertEqual(pause, 38)

        var events = feed(&tracker, db: speechDb, frames: 60) // 0.6 s of speech
        XCTAssertTrue(events.contains(.speechStarted))
        XCTAssertTrue(tracker.inSpeech)

        events = feed(&tracker, db: silenceDb, frames: pause - 1)
        XCTAssertTrue(cuts(in: events).isEmpty, "must not cut before the full pause has elapsed")
        XCTAssertTrue(tracker.inSpeech)

        events = feed(&tracker, db: silenceDb, frames: 1)
        // Cut lands at the end of the last speech frame: frame (calibration + 60) * 160 samples.
        XCTAssertEqual(cuts(in: events), [(calibration + 60) * 160])
        XCTAssertFalse(tracker.inSpeech)
        XCTAssertTrue(events.contains(.speechEnded))
    }

    func testShortBlipIsIgnored() {
        var tracker = makeTracker()
        let pause = tracker.config.silenceCutFrames
        var events = feed(&tracker, db: speechDb, frames: 10) // 100 ms blip, below minSpeechFrames (28)
        events += feed(&tracker, db: silenceDb, frames: pause + 5)
        XCTAssertTrue(cuts(in: events).isEmpty)
        XCTAssertFalse(tracker.inSpeech)
        XCTAssertTrue(events.contains(.speechEnded))
    }

    func testForcedCutAtMaxSpeechWhileSpeakerContinues() {
        var tracker = makeTracker()
        let calibration = tracker.config.calibrationFrames
        let max = tracker.config.maxSpeechFrames
        XCTAssertEqual(max, 1000, "ten seconds of continuous speech before a forced cut")

        var events = feed(&tracker, db: speechDb, frames: max - 1)
        XCTAssertTrue(cuts(in: events).isEmpty)
        XCTAssertTrue(tracker.inSpeech)

        events = feed(&tracker, db: speechDb, frames: 1)
        XCTAssertEqual(cuts(in: events), [(calibration + max) * 160])
        XCTAssertTrue(tracker.inSpeech, "speaker is still talking: roll over into the next segment")
        XCTAssertFalse(events.contains(.speechEnded))

        // The next segment gets its own full budget before another forced cut.
        events = feed(&tracker, db: speechDb, frames: max - 1)
        XCTAssertTrue(cuts(in: events).isEmpty)
        events = feed(&tracker, db: speechDb, frames: 1)
        XCTAssertEqual(cuts(in: events), [(calibration + 2 * max) * 160])
    }

    func testTrailingPauseBeforeForcedCutEndsNormally() {
        var tracker = makeTracker()
        let calibration = tracker.config.calibrationFrames
        let pause = tracker.config.silenceCutFrames
        _ = feed(&tracker, db: speechDb, frames: 200)
        var events = feed(&tracker, db: silenceDb, frames: pause + 1)
        XCTAssertEqual(cuts(in: events), [(calibration + 200) * 160])
        XCTAssertFalse(tracker.inSpeech)
        // Subsequent silence must not produce more cuts.
        events = feed(&tracker, db: silenceDb, frames: 100)
        XCTAssertTrue(cuts(in: events).isEmpty)
    }

    func testNoiseFloorCalibrationClampsToExpectedRange() {
        let quiet = makeTracker(noiseFloorDb: -100)
        XCTAssertEqual(quiet.noiseFloorDb, -70, accuracy: 0.001)
        let loud = makeTracker(noiseFloorDb: -10)
        XCTAssertEqual(loud.noiseFloorDb, -46, accuracy: 0.001)
    }

    func testSpeechOverLoudNoiseFloorCanStillTrigger() {
        // Floor learned at -50 dB; speech at -30 dB rises 20 dB above it -> speech starts.
        var tracker = makeTracker(noiseFloorDb: -50)
        let events = feed(&tracker, db: -30, frames: 5)
        XCTAssertTrue(events.contains(.speechStarted))
        XCTAssertTrue(tracker.inSpeech)
    }
}
