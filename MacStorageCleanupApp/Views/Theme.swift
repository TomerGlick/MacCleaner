import SwiftUI
import AppKit

/// Colours, spacing and type shared by every screen.
///
/// Each colour carries a light and a dark value and follows the window's appearance.
/// Blue is reserved for space that can be cleared, selection and primary actions.
enum Theme {
    static let background = adaptive(0xFFFFFF, 0x1B1E25)
    static let sidebar = adaptive(0xF1F3F7, 0x242832)
    static let panel = adaptive(0xF7F8FA, 0x22262F)
    static let line = adaptive(0xE0E4EB, 0x363C49)
    static let ink = adaptive(0x171C26, 0xF1F3F7)
    static let mute = adaptive(0x586275, 0xA9B2C1)

    /// Disk space in use that cannot be cleared here.
    static let used = adaptive(0x4A5468, 0x7F8BA1)
    /// Space that can be cleared.
    static let found = adaptive(0xB4C7F9, 0x40589F)
    static let free = adaptive(0xE3E7EE, 0x343A47)

    /// Fill for selection and primary actions.
    static let accent = adaptive(0x2456E6, 0x3D69F0)
    /// Blue text, lighter in dark mode so it stays readable.
    static let accentText = adaptive(0x2456E6, 0x9DB8FF)
    static let soft = adaptive(0xEAF0FE, 0x27324F)

    static let safe = adaptive(0x1B7F5C, 0x5CC79F)
    static let regenerates = adaptive(0x946000, 0xE3B04B)
    static let review = adaptive(0xBF3B27, 0xF28B78)

    enum Spacing {
        /// Left and right edge of a screen's content.
        static let page: CGFloat = 28
        static let headerTop: CGFloat = 14
        static let heroTop: CGFloat = 26
        static let heroBottom: CGFloat = 22
    }

    enum Typeface {
        static let screenTitle = Font.system(size: 15, weight: .semibold)
        static let headline = Font.system(size: 30, weight: .semibold)
        static let subheadline = Font.system(size: 14)
        static let body = Font.system(size: 13)
        static let group = Font.system(size: 14, weight: .semibold)
        static let caption = Font.system(size: 12)
    }

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let value = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
                green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

/// How risky removing something is, always as a shape and, unless a label is already
/// beside it, as text. Colour alone never carries the meaning.
struct RiskMarker: View {
    let level: CleanupCandidateData.RiskLevel
    var showsText = true

    var body: some View {
        HStack(spacing: 7) {
            shape
                .frame(width: 12, height: 12)
            if showsText {
                Text(level.label)
            }
        }
        .help("\(level.label): \(level.explanation)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(level.label)
    }

    @ViewBuilder
    private var shape: some View {
        switch level {
        case .safe:
            Circle().fill(level.color).padding(2)
        case .moderate:
            Circle().strokeBorder(level.color, lineWidth: 1.6).padding(1.5)
        case .risky:
            Triangle().fill(level.color).padding(1)
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
