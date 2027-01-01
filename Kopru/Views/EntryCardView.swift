import SwiftUI
import AppKit

struct EntryCardView: View {
    let entry: ConversationEntry
    let isPlaying: Bool
    let onRetry: () -> Void
    let onPlayTranslation: () -> Void

    @State private var copied = false

    private var direction: TranslationDirection { entry.direction }
    private var language: CallLanguage { direction.source }
    private var target: CallLanguage { direction.target }

    private var timeLabel: String {
        let seconds = Int(entry.audioEnd.rounded())
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private var copyableText: String {
        entry.translation.translatedText ?? entry.sourceText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                DirectionBadge(direction: direction)
                    .help("Spoken in \(language.nativeName), translated to \(target.nativeName)")
                Spacer(minLength: 6)
                if entry.audioEnd > 0 {
                    Text(timeLabel)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                }
                if entry.translation.translatedText != nil {
                    PlayButton(
                        isPlaying: isPlaying,
                        tint: target.accent,
                        action: onPlayTranslation
                    )
                }
                CopyButton(copied: copied, action: copy)
            }

            Text(entry.sourceText)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.62))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            translationBody
        }
        .padding(.leading, 19)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.cardElevated.opacity(0.92), Theme.card.opacity(0.88)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.black.opacity(0.30), radius: 14, x: 0, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.035)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(language.gradient)
                .frame(width: 3.5)
                .padding(.vertical, 18)
                .padding(.leading, 5)
                .shadow(color: language.accent.opacity(0.6), radius: 5, x: 0, y: 0)
        }
        .contextMenu {
            Button(copied ? "Copied" : "Copy Translation") { copy() }
            if entry.translation.translatedText != nil {
                Button(isPlaying ? "Stop Playing" : "Play Translation") { onPlayTranslation() }
                Button("Copy Original") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(entry.sourceText, forType: .string)
                }
            }
        }
    }

    @ViewBuilder
    private var translationBody: some View {
        switch entry.translation {
        case .pending:
            HStack(spacing: 8) {
                TranslatingDots(color: language.accent)
                Text("Translating to \(target.nativeName)…")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.56))
            }
            .padding(.top, 1)

        case .done(let text):
            Text(text)
                .font(.kopruRounded(19, .semibold))
                .foregroundStyle(.white)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .transition(.opacity)

        case .failed(let message):
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.warning)
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.74))
                Spacer(minLength: 4)
                Button(action: onRetry) {
                    Text("Retry")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.warning)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.warning.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(Theme.warning.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 1)
        }
    }

    private func copy() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(copyableText, forType: .string)
        copied = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            copied = false
        }
    }
}

/// Plays the translation of a card aloud. Mirrors `CopyButton` and switches to a tinted
/// "Playing" stop control while this card's translation is being spoken.
struct PlayButton: View {
    let isPlaying: Bool
    let tint: Color
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: isPlaying ? "stop.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 9.5, weight: .bold))
                if isPlaying {
                    Text("Playing")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
            }
            .foregroundStyle(isPlaying ? tint : Color.white.opacity(hovering ? 0.9 : 0.46))
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(
                Capsule().fill(isPlaying ? tint.opacity(0.16) : Color.white.opacity(hovering ? 0.09 : 0.045))
            )
            .overlay(
                Capsule().strokeBorder(
                    isPlaying ? tint.opacity(0.42) : Color.white.opacity(0.07),
                    lineWidth: 1
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.16), value: isPlaying)
        .animation(.easeOut(duration: 0.14), value: hovering)
        .help(isPlaying ? "Stop playing" : "Play translation aloud")
        .accessibilityLabel(isPlaying ? "Stop playing translation" : "Play translation")
    }
}

struct CopyButton: View {
    let copied: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9.5, weight: .bold))
                if copied {
                    Text("Copied")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                }
            }
            .foregroundStyle(copied ? Theme.positive : Color.white.opacity(hovering ? 0.9 : 0.46))
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(Capsule().fill(Color.white.opacity(hovering ? 0.09 : 0.045)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.16), value: copied)
        .animation(.easeOut(duration: 0.14), value: hovering)
        .help(copied ? "Copied" : "Copy translation")
    }
}

// MARK: - Live partial card

struct LivePartialCardView: View {
    let partial: LivePartial

    private var language: CallLanguage { partial.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PulsingDot(color: language.accent, size: 6, animated: true)
                DirectionBadge(direction: partial.direction)
                Text("Live")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .kerning(0.3)
                    .foregroundStyle(Color.white.opacity(0.55))
                Spacer(minLength: 4)
                MiniEqualizer(color: language.accent)
            }

            Text(partial.sourceText)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(language.accent.opacity(0.95))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)

            previewBody
        }
        .padding(.leading, 19)
        .padding(.trailing, 15)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [language.accent.opacity(0.14), Theme.card.opacity(0.9)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: language.accent.opacity(0.16), radius: 18, x: 0, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [language.accent.opacity(0.62), language.accent.opacity(0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
        )
    }

    @ViewBuilder
    private var previewBody: some View {
        if let translation = partial.translation {
            Text(translation)
                .font(.kopruRounded(18.5, .semibold))
                .foregroundStyle(Color.white.opacity(partial.translationIsCurrent ? 0.94 : 0.46))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .animation(.easeOut(duration: 0.2), value: partial.translationIsCurrent)
        } else {
            HStack(spacing: 8) {
                TranslatingDots(color: language.accent.opacity(0.9))
                Text("Translating live…")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            .padding(.top, 1)
        }
    }
}
