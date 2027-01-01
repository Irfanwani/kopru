import SwiftUI
import AppKit

enum Theme {
    // Canvas
    static let ink = Color(hex: 0x08111E)
    static let inkDeep = Color(hex: 0x060D17)
    static let inkLift = Color(hex: 0x101D31)
    static let card = Color(hex: 0x132036)
    static let cardElevated = Color(hex: 0x182842)

    // Type
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.64)
    static let textTertiary = Color.white.opacity(0.42)

    // Language accents
    static let englishAccent = Color(hex: 0x59E3D3)
    static let englishDeep = Color(hex: 0x2CA9D8)
    static let turkishAccent = Color(hex: 0xFF8474)
    static let turkishDeep = Color(hex: 0xF2555D)
    static let indonesianAccent = Color(hex: 0xC7A6FF)
    static let indonesianDeep = Color(hex: 0x8E6BF2)

    // Feedback
    static let positive = Color(hex: 0x6FE3A1)
    static let warning = Color(hex: 0xFFC66B)
    static let danger = Color(hex: 0xFF6B6B)
    static let live = Color(hex: 0xFF5A5F)

    static let windowBackground = NSColor(red: 0.031, green: 0.067, blue: 0.118, alpha: 1)

    static let brandGradient = LinearGradient(
        colors: [Color(hex: 0x59E3D3), Color(hex: 0x53B8FF), Color(hex: 0xFF8474)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let startButtonGradient = LinearGradient(
        colors: [Color(hex: 0x63EADB), Color(hex: 0x57BDFF)],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let stopButtonGradient = LinearGradient(
        colors: [Color(hex: 0xFF8A78), Color(hex: 0xF2555D)],
        startPoint: .leading,
        endPoint: .trailing
    )
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

extension Font {
    static func kopruRounded(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
