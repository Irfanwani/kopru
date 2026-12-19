import Foundation
import AVFoundation
import AudioToolbox

/// Captures live microphone audio, converts it to the 16 kHz mono Int16 format that
/// `SpeechAnalyzer` expects, and reports a smoothed input level for the UI meter.
final class AudioCapture: @unchecked Sendable {
    struct CaptureError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private let engine = AVAudioEngine()
    private let outputFormat: AVAudioFormat
    private let onBuffer: (AVAudioPCMBuffer) -> Void
    private let onLevel: (Float) -> Void

    private var converter: AVAudioConverter?
    private var isRunning = false
    private var tapInstalled = false
    private var lastLevelEmit = Date.distantPast

    init(
        onBuffer: @escaping (AVAudioPCMBuffer) -> Void,
        onLevel: @escaping (Float) -> Void
    ) {
        self.onBuffer = onBuffer
        self.onLevel = onLevel
        self.outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16000,
            channels: 1,
            interleaved: true
        )!
    }

    func start(deviceID: AudioDeviceID?) throws {
        let input = engine.inputNode
        if let deviceID, let unit = input.audioUnit {
            var device = deviceID
            let status = AudioUnitSetProperty(
                unit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &device,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            DebugLog.write("requested input device \(deviceID) status=\(status)")
        }

        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw CaptureError(message: "No usable microphone input was found.")
        }
        guard let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            throw CaptureError(message: "This microphone's audio format isn't supported.")
        }
        self.converter = converter
        DebugLog.write("audio input: \(inputFormat.sampleRate) Hz, \(inputFormat.channelCount) ch, interleaved=\(inputFormat.isInterleaved)")

        input.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            self?.handleTap(buffer)
        }
        tapInstalled = true

        engine.prepare()
        do {
            try engine.start()
        } catch {
            if tapInstalled {
                input.removeTap(onBus: 0)
                tapInstalled = false
            }
            throw CaptureError(message: "The microphone couldn't start: \(error.localizedDescription)")
        }
        isRunning = true
        DebugLog.write("audio capture started")
    }

    private func handleTap(_ buffer: AVAudioPCMBuffer) {
        guard isRunning, buffer.frameLength > 0 else { return }

        if let channels = buffer.floatChannelData {
            let samples = UnsafeBufferPointer(start: channels[0], count: Int(buffer.frameLength))
            let db = AudioMath.dbFs(float: samples)
            let now = Date()
            if now.timeIntervalSince(lastLevelEmit) >= 0.045 {
                lastLevelEmit = now
                let level = AudioMath.normalizedLevel(db: db)
                DispatchQueue.main.async { [onLevel] in
                    onLevel(level)
                }
            }
        }

        guard let converter else { return }
        let ratio = 16000.0 / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }

        var supplied = false
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, outStatus in
            if !supplied {
                supplied = true
                outStatus.pointee = .haveData
                return buffer
            }
            outStatus.pointee = .noDataNow
            return nil
        }
        if status == .error {
            DebugLog.write("audio conversion error: \(String(describing: conversionError))")
            return
        }
        if output.frameLength > 0 {
            onBuffer(output)
        }
    }

    func stop() {
        guard isRunning || tapInstalled else { return }
        isRunning = false
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.isRunning {
            engine.stop()
        }
        engine.reset()
        DebugLog.write("audio capture stopped")
        DispatchQueue.main.async { [onLevel] in
            onLevel(0)
        }
    }
}
