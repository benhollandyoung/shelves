import SwiftUI
import AppKit

// Design system. One accent, one signature (the shelf of spines), and Liquid Glass only on
// floating controls. Content never sits on glass. See DESIGN.md for the reasoning.

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }

    /// A colour that follows the system appearance: `light` in Light, `dark` in Dark.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

enum Theme {
    static var accent: Color {
        Color(light: Palette.accentLight, dark: Palette.accentDark)
    }

    /// Titles are set in a serif, like a book. Controls and body stay in the system face.
    static func titleFont(_ size: CGFloat = 34) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

extension FolderColor {
    var swatch: Color { Color(hex: hex) }
    var ink: Color { Color(hex: Palette.readableText(on: hex)) }
}

/// Soft colour wash behind the window.
struct AmbientBackground: View {
    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(
                colors: [Theme.accent.opacity(0.14), .clear],
                center: .topLeading,
                startRadius: 40,
                endRadius: 720
            )
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Floating glass chip for controls. Use sparingly, and never behind body text.
    func glassChip() -> some View {
        self
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .glassEffect(.regular, in: .capsule)
    }
}
