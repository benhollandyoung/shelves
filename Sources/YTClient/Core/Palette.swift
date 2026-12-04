import Foundation

/// Design tokens as hex values, so the contrast rules can be tested without SwiftUI.
enum Palette {
    // The one accent, light and dark appearance.
    static let accentLight: UInt32 = 0x3B4CCA   // deep indigo
    static let accentDark: UInt32 = 0x9AA8FF

    // Reference surfaces the accents must read against.
    static let surfaceLight: UInt32 = 0xFFFFFF
    static let surfaceDark: UInt32 = 0x1C1C1E

    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ v: UInt32) -> Double {
            let c = Double(v) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let r = channel((hex >> 16) & 0xFF)
        let g = channel((hex >> 8) & 0xFF)
        let b = channel(hex & 0xFF)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// WCAG contrast ratio, 1...21.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Black or white, whichever reads better on the background.
    static func readableText(on background: UInt32) -> UInt32 {
        contrast(0x000000, background) >= contrast(0xFFFFFF, background) ? 0x000000 : 0xFFFFFF
    }
}
