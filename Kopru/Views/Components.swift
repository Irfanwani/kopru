import SwiftUI
import Combine

// MARK: - Buttons & badges

struct IconButton: View {
    let systemName: String
    var active: Bool = false
    var help: String = ""
    var size: CGFloat = 30
    var tint: Color? = nil
    let action: () -> Void

    @State private var hovering = false

    private var accent: Color { tint ?? Theme.englishAccent }
    private var foreground: Color {
        if active { return accent }
        return Color.white.opacity(hovering ? 0.95 : 0.62)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
                .background(
                    Circle().fill(active ? accent.opacity(0.16) : Color.white.opacity(hovering ? 0.10 : 0.045))
                )
                .overlay(
                    Circle().strokeBorder(
                        active ? accent.opacity(0.42) : Color.white.opacity(hovering ? 0.16 : 0.07),
                        lineWidth: 1
                    )
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .animation(.easeOut(duration: 0.18), value: active)
        .help(help)
        .accessibilityLabel(help)
    }
}

struct DirectionBadge: View {
    let direction: TranslationDirection

    private var accent: Color { direction.source.accent }

    var body: some View {
        Text(direction.directionLabel)
            .font(.system(size: 10.5, weight: .heavy, design: .rounded))
            .kerning(0.3)
            .foregroundStyle(accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(accent.opacity(0.14)))
            .overlay(Capsule().strokeBorder(accent.opacity(0.36), lineWidth: 1))
    }
}

struct BrandMark: View {
    var size: CGFloat = 36

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(hex: 0x63EADB), Color(hex: 0x4FB7FF), Color(hex: 0xFF8B7C)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: size * 0.4, weight: .heavy))
                    .foregroundStyle(Color(hex: 0x061322))
            )
            .shadow(color: Color(hex: 0x53B8FF).opacity(0.35), radius: 10, x: 0, y: 4)
            .accessibilityHidden(true)
    }
}

// MARK: - Motion & status glyphs

struct PulsingDot: View {
    let color: Color
    var size: CGFloat = 7
    var animated: Bool = true

    @State private var animate = false

    var body: some View {
        ZStack {
            if animated {
                Circle()
                    .fill(color.opacity(0.42))
                    .frame(width: size * 2.3, height: size * 2.3)
                    .scaleEffect(animate ? 1.0 : 0.4)
                    .opacity(animate ? 0.0 : 0.9)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.7), radius: 4, x: 0, y: 0)
        }
        .frame(width: size * 2.3, height: size * 2.3)
        .onAppear {
            if animated { startPulse() }
        }
        .onChange(of: animated) { _, isAnimated in
            if isAnimated {
                animate = false
                startPulse()
            } else {
                animate = false
            }
        }
    }

    private func startPulse() {
        withAnimation(.easeOut(duration: 1.25).repeatForever(autoreverses: false)) {
            animate = true
        }
    }
}

struct TranslatingDots: View {
    let color: Color
    @State private var phase = 0

    private let timer = Timer.publish(every: 0.28, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(color)
                    .frame(width: 5, height: 5)
                    .opacity(phase == index ? 1.0 : 0.28)
                    .scaleEffect(phase == index ? 1.15 : 0.9)
            }
        }
        .onReceive(timer) { _ in
            withAnimation(.easeInOut(duration: 0.22)) {
                phase = (phase + 1) % 3
            }
        }
        .accessibilityHidden(true)
    }
}

struct MiniEqualizer: View {
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<4, id: \.self) { index in
                    let phase = time * (3.4 + Double(index) * 0.9) + Double(index) * 1.3
                    let barHeight = 5 + (sin(phase) * 0.5 + 0.5) * 9
                    Capsule()
                        .fill(color.opacity(0.85))
                        .frame(width: 2.5, height: CGFloat(barHeight))
                }
            }
            .frame(height: 16)
        }
        .accessibilityHidden(true)
    }
}

struct WaveformView: View {
    let levels: [Float]
    let isActive: Bool
    var barCount: Int = 20

    var body: some View {
        let values = Array(levels.suffix(barCount))
        HStack(alignment: .center, spacing: 2.2) {
            ForEach(0..<barCount, id: \.self) { index in
                let value: Float = index < values.count ? values[index] : 0
                Capsule()
                    .fill(fill)
                    .frame(width: 3, height: height(for: value))
            }
        }
        .frame(height: 26, alignment: .center)
        .animation(.easeOut(duration: 0.07), value: levels)
        .accessibilityHidden(true)
    }

    private func height(for value: Float) -> CGFloat {
        guard isActive else { return 3 }
        let clamped = CGFloat(min(max(value, 0), 1))
        return 3 + clamped * 23
    }

    private var fill: LinearGradient {
        if isActive {
            return LinearGradient(
                colors: [Color(hex: 0x63EADB), Color(hex: 0x53B8FF)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [Color.white.opacity(0.16), Color.white.opacity(0.16)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

struct ShimmerBar: View {
    var width: CGFloat? = nil
    var height: CGFloat = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.5) / 1.5
            RoundedRectangle(cornerRadius: height / 2, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .frame(width: width, height: height)
                .overlay(
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.18), .clear],
                        startPoint: UnitPoint(x: t * 1.8 - 0.5, y: 0.5),
                        endPoint: UnitPoint(x: t * 1.8 - 0.1, y: 0.5)
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: height / 2, style: .continuous))
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}
