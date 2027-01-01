import SwiftUI

struct SettingsPopoverView: View {
    @Bindable var model: AppModel

    private var languageControlsLocked: Bool {
        model.isRunning || model.isStarting
    }

    private var autoDetectSubtitle: String {
        if languageControlsLocked { return "Stop the session to change languages" }
        if model.autoDetectLanguage { return "Türkçe & Bahasa Indonesia, detected live" }
        return "Auto-switch Türkçe & Bahasa Indonesia"
    }

    private var partnerSubtitle: String {
        if languageControlsLocked { return "Stop the session to change languages" }
        if model.autoDetectLanguage { return "English fallback until another language is heard" }
        return "Bridge English with \(model.partnerLanguage.nativeName)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
            .settingsCard()

            VStack(spacing: 0) {
                SettingsToggleRow(
                    icon: "wand.and.stars",
                    title: "Auto-detect language",
                    subtitle: autoDetectSubtitle
                ) {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.autoDetectLanguage },
                            set: { model.setAutoDetectLanguage($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Theme.englishAccent)
                    .disabled(languageControlsLocked)
                }

                settingsDivider

                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        Image(systemName: "character.bubble")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.55))
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Partner language")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.92))
                            Text(partnerSubtitle)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 6)
                    }

                    PartnerLanguagePicker(
                        selection: model.partnerLanguage,
                        disabled: languageControlsLocked || model.autoDetectLanguage,
                        onSelect: { model.choosePartnerLanguage($0) }
                    )
                    .padding(.leading, 28)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
            }
            .settingsCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Translation engines")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
                    .textCase(.uppercase)
                    .kerning(0.7)
                    .padding(.leading, 2)

                ForEach(model.activeDirections, id: \.self) { direction in
                    TranslationStatusRow(
                        direction: direction,
                        state: model.translation.state(for: direction),
                        retry: { model.retryTranslationDirection(direction) }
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

            Text("Speech runs on-device with Apple's dictation models for English, Turkish and Indonesian. Translation uses Apple Translate. Audio never leaves this Mac.")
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

private extension View {
    func settingsCard() -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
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
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            accessory()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
    }
}

/// Segmented two-option control for the manual partner language. Each side carries its language
/// accent so the choice matches the badges used elsewhere in the app.
struct PartnerLanguagePicker: View {
    let selection: CallLanguage
    let disabled: Bool
    let onSelect: (CallLanguage) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(CallLanguage.partnerLanguages, id: \.self) { language in
                let selected = language == selection
                Button {
                    onSelect(language)
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(language.accent)
                            .frame(width: 6, height: 6)
                        Text(language.nativeName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(selected ? Color.white.opacity(0.95) : Color.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(selected ? language.accent.opacity(0.20) : Color.white.opacity(0.035))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                selected ? language.accent.opacity(0.55) : Color.white.opacity(0.06),
                                lineWidth: 1
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityLabel("\(language.nativeName) partner language")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .opacity(disabled ? 0.45 : 1)
        .animation(.easeOut(duration: 0.16), value: selection)
        .animation(.easeOut(duration: 0.16), value: disabled)
    }
}

struct TranslationStatusRow: View {
    let direction: TranslationDirection
    let state: TranslationCoordinator.DirectionState
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            DirectionBadge(direction: direction)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(direction.source.nativeName) → \(direction.target.nativeName)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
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
