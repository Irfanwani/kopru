import Foundation

/// Small audio helpers shared by microphone capture, the test feeder and the voice activity tracker.
enum AudioMath {
    /// RMS level in dBFS for 16-bit mono samples. Digital silence maps to roughly -120 dB.
    static func dbFs(int16 samples: [Int16]) -> Double {
        guard !samples.isEmpty else { return -120 }
        var sum = 0.0
        for sample in samples {
            let value = Double(sample) / 32768.0
            sum += value * value
        }
        return level(rms: sqrt(sum / Double(samples.count)))
    }

    /// RMS level in dBFS for 32-bit float samples.
    static func dbFs(float samples: UnsafeBufferPointer<Float>) -> Double {
        guard !samples.isEmpty else { return -120 }
        var sum = 0.0
        for sample in samples {
            let value = Double(sample)
            sum += value * value
        }
        return level(rms: sqrt(sum / Double(samples.count)))
    }

    private static func level(rms: Double) -> Double {
        let db = 20.0 * log10(max(rms, 1e-6))
        return max(-120, min(0, db))
    }

    /// Maps dBFS into a 0...1 meter value tuned for speech heard through a Mac microphone.
    static func normalizedLevel(db: Double) -> Float {
        let clamped = min(max((db + 55.0) / 42.0, 0), 1)
        return Float(pow(clamped, 1.15))
    }
}

/// Energy based voice activity detector that groups 16 kHz audio into utterances and tells the
/// speech analyzer where to cut finalized windows.
///
/// It listens to 10 ms frames, learns the room's noise floor during the first 250 ms, cuts an
/// utterance after ~380 ms of quiet, and forces a cut every ~10 seconds during continuous speech
/// so translation stays close to real time without chopping ordinary turns mid-sentence.
struct VoiceActivityTracker {
    struct Configuration {
        var frameSamples = 160              // 10 ms at 16 kHz
        var calibrationFrames = 25          // 250 ms noise-floor sample at session start
        var minSpeechFrames = 28            // ignore blips shorter than ~280 ms
        var silenceCutFrames = 38           // ~380 ms of quiet ends an utterance
        var maxSpeechFrames = 1000          // hard cut after ~10 s of continuous speech
        var noiseMarginDb = 7.0             // speech must rise this far above the floor
        var silenceMarginDb = 4.0           // below floor + 4 dB counts as quiet
        var absoluteSpeechFloorDb = -54.0
        var sustainedNoiseGuardFrames = 160 // 1.6 s of "speech" that never gets loud = noise shift
    }

    enum Event: Equatable {
        case speechStarted
        case speechEnded
        case cut(throughSample: Int)
    }

    let config: Configuration
    private(set) var noiseFloorDb: Double
    private(set) var inSpeech = false
    private(set) var frameIndex = 0

    private var calibrating = true
    private var calibration: [Double] = []
    private var speechStartFrame = 0
    private var lastSpeechFrame = 0
    private var segmentFrames = 0
    private var segmentSumDb = 0.0
    private var segmentPeakDb = -120.0

    init(config: Configuration = Configuration()) {
        self.config = config
        self.noiseFloorDb = -58
    }

    var speechThresholdDb: Double {
        max(noiseFloorDb + config.noiseMarginDb, config.absoluteSpeechFloorDb)
    }

    var silenceThresholdDb: Double {
        noiseFloorDb + config.silenceMarginDb
    }

    mutating func process(frameDb: Double) -> [Event] {
        let index = frameIndex
        frameIndex += 1
        let db = max(-120, min(0, frameDb))

        if calibrating {
            calibration.append(db)
            if calibration.count >= config.calibrationFrames {
                let sorted = calibration.sorted()
                let median = sorted[sorted.count / 2]
                noiseFloorDb = min(max(median, -70), -46)
                calibrating = false
            }
            return []
        }

        var events: [Event] = []

        if !inSpeech {
            let alpha = db > noiseFloorDb ? 0.12 : 0.04
            noiseFloorDb = clampFloor(noiseFloorDb + (db - noiseFloorDb) * alpha)
            if db >= speechThresholdDb {
                inSpeech = true
                speechStartFrame = index
                lastSpeechFrame = index
                segmentFrames = 1
                segmentSumDb = db
                segmentPeakDb = db
                events.append(.speechStarted)
            }
            return events
        }

        segmentFrames += 1
        segmentSumDb += db
        segmentPeakDb = max(segmentPeakDb, db)

        if db >= silenceThresholdDb {
            lastSpeechFrame = index
        }

        let speechFrames = lastSpeechFrame - speechStartFrame + 1
        let trailingSilence = index - lastSpeechFrame

        // Sustained noise guard: something has been "speaking" for a while without ever rising
        // meaningfully above the floor. The room probably got louder — re-learn the floor.
        if segmentFrames >= config.sustainedNoiseGuardFrames,
           segmentPeakDb < noiseFloorDb + config.noiseMarginDb + 4.0 {
            let average = segmentSumDb / Double(segmentFrames)
            noiseFloorDb = clampFloor(0.5 * noiseFloorDb + 0.5 * average)
            inSpeech = false
            events.append(.speechEnded)
            return events
        }

        let endOfSpeechSample = (lastSpeechFrame + 1) * config.frameSamples

        // Natural pause: cut at the end of the last speech frame so trailing silence is skipped.
        if trailingSilence >= config.silenceCutFrames {
            if speechFrames >= config.minSpeechFrames {
                events.append(.cut(throughSample: endOfSpeechSample))
            }
            inSpeech = false
            events.append(.speechEnded)
            return events
        }

        // Long continuous speech: force a cut so the translation doesn't stall behind a monologue.
        if speechFrames >= config.maxSpeechFrames {
            events.append(.cut(throughSample: endOfSpeechSample))
            if trailingSilence == 0 {
                // Still talking: roll straight into the next segment without dropping to idle.
                speechStartFrame = index + 1
                lastSpeechFrame = index
                segmentFrames = 0
                segmentSumDb = 0
                segmentPeakDb = -120
            } else {
                inSpeech = false
                events.append(.speechEnded)
            }
        }

        return events
    }

    private func clampFloor(_ value: Double) -> Double {
        min(max(value, -72), -42)
    }
}
