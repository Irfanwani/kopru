import SwiftUI

struct SettingsPopoverView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Settings")
                    .font(.kopruRounded(17, .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text("Köprü \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.textTertiary)
            }

            VStack(spacing: 0) {
                SettingsToggleRow(
                    icon: "pin.fill",
                    title: "Keep window on top",
                    subtitle: "Float above your call window"
                ) {
                    Toggle("", isOn: $model.alwaysOnTop)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(Theme.englishAccent)
                }

                settingsDivider

                SettingsToggleRow(
                    icon: "mic.fill",
                    title: "Microphone access",
                    subtitle: "Managed in System Settings"
                ) {
                    Button("Open") {
                        model.openMicrophoneSettings()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.englishAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.englishAccent.opacity(0.13)))
                    .overlay(Capsule().strokeBorder(Theme.englishAccent.opacity(0.32), lineWidth: 1))
                }

                settingsDivider

                SettingsToggleRow(
                    icon: "repeat",
                    title: "Skip repeated lines",
                    subtitle: "Ignore echoes of the last line or translation"
                ) {
                    Toggle("", isOn: $model.skipRepeatedMessages)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(Theme.englishAccent)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Translation engines")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
                    .textCase(.uppercase)
                    .kerning(0.7)
                    .padding(.leading, 2)

                ForEach(CallLanguage.allCases, id: \.self) { language in
                    TranslationStatusRow(
                        language: language,
                        state: model.translation.state(for: language),
                        retry: { model.retryTranslationDirection(language) }
                    )
                }
            }

            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    model.clearConversation()
                }
                model.showSettings = false
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("Clear conversation")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                }
                .foregroundStyle(Color.white.opacity(model.entries.isEmpty ? 0.32 : 0.78))
                .padding(.horizontal, 11)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(model.entries.isEmpty && model.livePartial == nil)

            Text("Speech runs on-device with Apple's dictation models. Translation uses Apple Translate. Audio never leaves this Mac.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 320)
    }

    private var settingsDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.07))
            .frame(height: 1)
            .padding(.leading, 38)
    }
}

private struct SettingsToggleRow<Accessory: View>: View {
    let icon: String
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.55))
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 6)
            accessory()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
    }
}

struct TranslationStatusRow: View {
    let language: CallLanguage
    let state: TranslationCoordinator.DirectionState
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            DirectionBadge(language: language)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(language.nativeName) → \(language.other.nativeName)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
                Text(statusText)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(statusColor.opacity(0.92))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            accessory
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var accessory: some View {
        switch state {
        case .preparing:
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.65)
                .frame(width: 22, height: 22)
        case .ready:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.positive)
                .frame(width: 22, height: 22)
        case .failed:
            Button("Retry", action: retry)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.warning)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.warning.opacity(0.14)))
                .overlay(Capsule().strokeBorder(Theme.warning.opacity(0.35), lineWidth: 1))
        }
    }

    private var statusText: String {
        switch state {
        case .preparing: return "Preparing…"
        case .ready: return "Ready · on-device"
        case .failed: return "Unavailable — retry"
        }
    }

    private var statusColor: Color {
        switch state {
        case .preparing: return Theme.textTertiary
        case .ready: return Theme.positive
        case .failed: return Theme.warning
        }
    }
}
