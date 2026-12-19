import SwiftUI

struct BottomDockView: View {
    @Bindable var model: AppModel

    private var statusTitle: String {
        if model.isStarting { return "Starting…" }
        if model.isRunning {
            if let partial = model.livePartial {
                return "Hearing \(partial.language.nativeName)"
            }
            return "Listening"
        }
        switch model.speechPrep {
        case .preparing:
            return "Preparing models"
        case .failed:
            return "Setup needs attention"
        case .ready:
            break
        }
        if !model.translationReady { return "Warming up translation" }
        return model.entries.isEmpty && model.elapsed < 0.5 ? "Ready" : "Session ended"
    }

    private var statusSubtitle: String {
        if model.isStarting { return "Opening the microphone" }
        if model.isRunning {
            if model.testAudioMode { return "Test audio · auto-detecting" }
            return "Auto English ⇄ Türkçe · \(model.activeDeviceName)"
        }
        switch model.speechPrep {
        case .preparing:
            return "One-time on-device model setup"
        case .failed:
            return "Open setup card above to retry"
        case .ready:
            break
        }
        if !model.translationReady { return "Getting English ⇄ Türkçe ready" }
        if model.entries.isEmpty && model.elapsed < 0.5 {
            return "English ⇄ Türkçe · audio stays on this Mac"
        }
        return "Press Start for a new call"
    }

    private var statusColor: Color {
        if model.isRunning { return Theme.live }
        if model.isStarting { return Theme.warning }
        if model.setupReady { return Theme.positive }
        return Theme.warning
    }

    private var isBusyOrWaiting: Bool {
        model.isStarting || !model.setupReady
    }

    var body: some View {
        VStack(spacing: 11) {
            HStack(spacing: 12) {
                WaveformView(levels: model.levelHistory, isActive: model.isRunning)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        PulsingDot(color: statusColor, size: 6, animated: model.isRunning || isBusyOrWaiting)
                        Text(statusTitle)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.95))
                            .lineLimit(1)
                    }
                    Text(statusSubtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: 4)

                if model.isRunning || model.elapsed > 0.5 {
                    Text(model.elapsedLabel)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(model.isRunning ? 0.92 : 0.55))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.055)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                }
            }

            HStack(spacing: 10) {
                DeviceChip(model: model)
                StartStopButton(model: model)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.085), Color.white.opacity(0.035)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: Color.black.opacity(0.35), radius: 20, x: 0, y: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.16), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .animation(.easeOut(duration: 0.2), value: model.isRunning)
        .animation(.easeOut(duration: 0.2), value: model.isStarting)
    }
}

// MARK: - Microphone chip + picker

struct DeviceChip: View {
    @Bindable var model: AppModel
    @State private var hovering = false

    private var canChange: Bool {
        !model.isRunning && !model.isStarting && !model.testAudioMode
    }

    var body: some View {
        Button {
            guard canChange else { return }
            model.refreshDevices()
            model.showDevicePicker.toggle()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: model.testAudioMode ? "waveform.badge.mic" : "mic.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(model.isRunning ? Theme.englishAccent : Color.white.opacity(0.6))
                Text(model.testAudioMode ? "Test audio input" : model.activeDeviceName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if canChange {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.38))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 46)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.white.opacity(hovering && canChange ? 0.09 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .help(model.isRunning ? "Stop the session to change microphones" : "Choose the microphone Köprü listens to")
        .popover(isPresented: $model.showDevicePicker) {
            DevicePickerView(model: model)
                .preferredColorScheme(.dark)
        }
    }
}

struct DevicePickerView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Microphone")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(Theme.textTertiary)
                .textCase(.uppercase)
                .kerning(0.7)
                .padding(.horizontal, 8)
                .padding(.top, 6)
                .padding(.bottom, 3)

            if model.devices.isEmpty {
                Text("No input devices found")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(8)
            } else {
                ForEach(model.devices) { device in
                    DeviceRow(device: device, selected: model.isSelected(device)) {
                        model.selectDevice(device)
                        model.showDevicePicker = false
                    }
                }
            }

            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 1)
                .padding(.vertical, 4)

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 10, weight: .semibold))
                Text(model.selectedDeviceUID == nil ? "Following the system default input" : "Using a fixed input device")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Theme.textTertiary)
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
        .padding(8)
        .frame(width: 286)
    }
}

struct DeviceRow: View {
    let device: AudioInputDevice
    let selected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? Theme.englishAccent : Color.white.opacity(0.25))
                VStack(alignment: .leading, spacing: 1) {
                    Text(device.name)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .lineLimit(1)
                    if device.isDefault {
                        Text("System default")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.08 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Start / Stop

struct StartStopButton: View {
    @Bindable var model: AppModel
    @State private var hovering = false

    private var isEnabled: Bool {
        model.isRunning || model.isStarting || model.canStart
    }

    private var title: String {
        if model.isRunning { return "Stop" }
        if model.isStarting { return "Starting…" }
        if !model.setupReady { return "Preparing…" }
        return "Start listening"
    }

    private var foreground: Color {
        if model.isRunning { return .white }
        if !isEnabled { return Color.white.opacity(0.55) }
        return Color(hex: 0x061322)
    }

    private var background: AnyShapeStyle {
        if model.isRunning {
            return AnyShapeStyle(Theme.stopButtonGradient)
        }
        if !isEnabled {
            return AnyShapeStyle(Color.white.opacity(0.10))
        }
        return AnyShapeStyle(Theme.startButtonGradient)
    }

    private var glow: Color {
        model.isRunning ? Theme.turkishDeep : Theme.englishDeep
    }

    var body: some View {
        Button {
            model.toggleSession()
        } label: {
            HStack(spacing: 8) {
                if model.isStarting || (!model.isRunning && !model.setupReady) {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .controlSize(.small)
                        .scaleEffect(0.62)
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: model.isRunning ? "stop.fill" : "mic.fill")
                        .font(.system(size: model.isRunning ? 11 : 13, weight: .bold))
                }
                Text(title)
                    .font(.kopruRounded(15, .bold))
            }
            .foregroundStyle(foreground)
            .frame(width: 172, height: 46)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(background)
                    .shadow(
                        color: glow.opacity(model.isRunning || isEnabled ? (hovering ? 0.55 : 0.32) : 0),
                        radius: hovering && isEnabled ? 16 : 10,
                        x: 0,
                        y: 5
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(model.isRunning || isEnabled ? 0.22 : 0.08), lineWidth: 1)
            )
            .opacity(model.isRunning || isEnabled ? 1 : 0.78)
            .scaleEffect(hovering && isEnabled ? 1.015 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.16), value: hovering)
        .animation(.easeOut(duration: 0.2), value: model.isRunning)
        .help(model.isRunning ? "Stop listening (⌘↩)" : "Start listening (⌘↩)")
    }
}
