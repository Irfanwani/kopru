import SwiftUI

struct EmptyStateView: View {
    @Bindable var model: AppModel

    private var blurb: String {
        if model.autoDetectLanguage {
            return "Köprü listens to your call, senses English, Türkçe or Bahasa Indonesia, and bridges every line both ways — live."
        }
        return "Köprü listens to your call, senses English or \(model.partnerLanguage.nativeName), and bridges every line both ways — live."
    }

    var body: some View {
        VStack(spacing: 20) {
            BridgeHeroView(partner: model.partnerLanguage, autoDetect: model.autoDetectLanguage)
                .padding(.top, 2)

            VStack(spacing: 8) {
                Text("Speak freely.")
                    .font(.kopruRounded(30, .bold))
                    .foregroundStyle(.white)
                    .kerning(-0.3)
                Text(blurb)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)

            if !model.setupReady {
                SetupStatusCard(model: model)
            }

            StepsCard()

            HStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9.5, weight: .bold))
                Text("On-device speech · Apple Translate · No account")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(Theme.textTertiary)
            .padding(.top, 2)
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 8)
    }
}

// MARK: - Hero visual

struct BridgeHeroView: View {
    let partner: CallLanguage
    let autoDetect: Bool

    private var rightGlow: Color {
        autoDetect ? Theme.indonesianAccent : partner.accent
    }

    private var rightBubbleGradient: LinearGradient {
        if autoDetect {
            return LinearGradient(
                colors: [Theme.turkishAccent, Theme.indonesianAccent],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return partner.gradient
    }

    private var rightBubbleText: String {
        autoDetect ? "TR·ID" : partner.shortCode
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.englishAccent.opacity(0.5), .clear], center: .center, startRadius: 2, endRadius: 78))
                .frame(width: 156, height: 156)
                .offset(x: -46, y: -8)
            Circle()
                .fill(RadialGradient(colors: [rightGlow.opacity(0.46), .clear], center: .center, startRadius: 2, endRadius: 78))
                .frame(width: 156, height: 156)
                .offset(x: 46, y: 14)
            Circle()
                .strokeBorder(Color.white.opacity(0.06), lineWidth: 1)
                .frame(width: 168, height: 168)

            HStack(spacing: 14) {
                BubbleGlyph(
                    symbol: "bubble.left.fill",
                    text: "EN",
                    gradient: LinearGradient(
                        colors: [Color(hex: 0x7CF2E3), Color(hex: 0x3DA9E8)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    textOffset: CGSize(width: -1, height: -4)
                )
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.75))
                }
                BubbleGlyph(
                    symbol: "bubble.right.fill",
                    text: rightBubbleText,
                    gradient: rightBubbleGradient,
                    textOffset: CGSize(width: 1, height: -4)
                )
            }
        }
        .frame(width: 240, height: 150)
        .accessibilityHidden(true)
        .animation(.easeOut(duration: 0.2), value: partner)
        .animation(.easeOut(duration: 0.2), value: autoDetect)
    }
}

struct BubbleGlyph: View {
    let symbol: String
    let text: String
    let gradient: LinearGradient
    var textOffset: CGSize

    var body: some View {
        ZStack {
            Image(systemName: symbol)
                .font(.system(size: 62, weight: .regular))
                .foregroundStyle(gradient)
                .shadow(color: .black.opacity(0.38), radius: 9, x: 0, y: 5)
            Text(text)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x06121F))
                .offset(textOffset)
        }
        .frame(width: 74, height: 64)
    }
}

// MARK: - Steps

struct StepsCard: View {
    private let steps: [(number: String, text: String, color: Color)] = [
        ("1", "Put your phone on speaker, close to this Mac.", Theme.englishAccent),
        ("2", "Press Start — Köprü keeps listening until you stop it.", Theme.englishAccent),
        ("3", "Each line is detected and translated both ways, automatically.", Theme.turkishAccent)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 11) {
                    Text(step.number)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(step.color)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(step.color.opacity(0.14)))
                        .overlay(Circle().strokeBorder(step.color.opacity(0.32), lineWidth: 1))
                    Text(step.text)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.8))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                }
                .padding(.vertical, 10)

                if index < steps.count - 1 {
                    Rectangle()
                        .fill(Color.white.opacity(0.06))
                        .frame(height: 1)
                        .padding(.leading, 33)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Setup progress

struct SetupStatusCard: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                icon
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.94))
                    Text(detail)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if isFailed {
                    Button("Try Again") {
                        model.retrySpeechPreparation()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.warning)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.warning.opacity(0.14)))
                    .overlay(Capsule().strokeBorder(Theme.warning.opacity(0.35), lineWidth: 1))
                }
            }
            if !isFailed {
                progressBar
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: 0x3A2E1C).opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.warning.opacity(0.28), lineWidth: 1)
        )
    }

    private var isFailed: Bool {
        if case .failed = model.speechPrep { return true }
        return false
    }

    private var title: String {
        switch model.speechPrep {
        case .preparing:
            return "Preparing on-device models"
        case .failed:
            return "Speech models need attention"
        case .ready:
            return "Warming up translation"
        }
    }

    private var detail: String {
        switch model.speechPrep {
        case .preparing:
            if let progress = model.speechPrepProgress {
                return "Downloading \(model.speechLanguageSummary) dictation — one time only (\(Int(progress * 100))%)."
            }
            return "Downloading \(model.speechLanguageSummary) dictation — one time only."
        case .failed(let message):
            return message
        case .ready:
            return "Getting \(model.languagePairSummary) ready. macOS may ask to download a language pack the first time."
        }
    }

    @ViewBuilder
    private var icon: some View {
        if isFailed {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.warning)
                .frame(width: 24, height: 24)
        } else {
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.75)
                .frame(width: 24, height: 24)
                .tint(Theme.warning)
        }
    }

    private var progressBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                if let progress = model.speechPrepProgress {
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.englishAccent, Theme.englishDeep], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, geometry.size.width * CGFloat(min(max(progress, 0), 1))))
                } else {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: geometry.size.width * 0.32)
                        .offset(x: indeterminateOffset(width: geometry.size.width))
                }
            }
        }
        .frame(height: 4)
        .clipShape(Capsule())
        .animation(.easeInOut(duration: 0.25), value: model.speechPrepProgress)
    }

    private func indeterminateOffset(width: CGFloat) -> CGFloat {
        // A gentle sweep driven by the view's redraw; determinate progress is used whenever available.
        let phase = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
        return CGFloat(phase) * (width * 0.7)
    }
}

// MARK: - Listening placeholder

struct ListeningPlaceholderView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Theme.englishAccent.opacity(0.08))
                    .frame(width: 96, height: 96)
                Circle()
                    .fill(Theme.englishAccent.opacity(0.14))
                    .frame(width: 64, height: 64)
                    .scaleEffect(0.92 + CGFloat(model.level) * 0.4)
                Image(systemName: "waveform")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Theme.englishAccent)
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: model.isRunning)
            }
            .animation(.easeOut(duration: 0.12), value: model.level)

            VStack(spacing: 6) {
                Text("Listening…")
                    .font(.kopruRounded(21, .bold))
                    .foregroundStyle(.white)
                Text(
                    model.testAudioMode
                    ? "Feeding test audio through the live pipeline."
                    : "Start speaking — \(model.speechLanguageSummary) are picked up automatically."
                )
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            }
            Text("The first line appears here as soon as someone finishes a sentence.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
