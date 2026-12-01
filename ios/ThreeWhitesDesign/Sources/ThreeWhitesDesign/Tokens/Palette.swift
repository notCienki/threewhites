import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

public struct RGB: Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double

    public init(hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }
}

public enum TWTheme: Sendable, CaseIterable {
    case light, dark
}

public enum TWColorToken: CaseIterable, Sendable {
    case background, surface, text, textSecondary, line, lightOff, lightOn
    case zoneFast, zoneHeavy, zoneNearFailure, plateGreen
    /// Joint angles only: hues kept clear of the speed zones and the IPF plate colors.
    case bodyKnee, bodyHip, bodyTorso
}

public enum TWPalette {
    public static func rgb(_ token: TWColorToken, _ theme: TWTheme) -> RGB {
        let pair = hexPair(token)
        return RGB(hex: theme == .light ? pair.light : pair.dark)
    }

    static func highContrastSubstitute(_ token: TWColorToken) -> TWColorToken {
        switch token {
        case .textSecondary: .text
        case .line: .textSecondary
        default: token
        }
    }

    private static func hexPair(_ token: TWColorToken) -> (light: UInt32, dark: UInt32) {
        switch token {
        case .background: (0xF7F4EE, 0x12100C)
        case .surface: (0xEFEAE1, 0x1D1A15)
        case .text: (0x17150F, 0xF3EFE7)
        case .textSecondary: (0x6B6357, 0x9C9384)
        case .line: (0xE6DFD2, 0x2A261F)
        case .lightOff: (0xE6E0D5, 0x2C2821)
        case .lightOn: (0xFFFFFF, 0xFFFFFF)
        // Data colors keep the spec hues; lightness adjusted to reach 3:1 on background and surface.
        case .zoneFast: (0x3A62A8, 0x3C65AD)
        case .zoneHeavy: (0xA98118, 0xE3B53B)
        case .zoneNearFailure: (0xC8323F, 0xC8323F)
        case .plateGreen: (0x3C7F55, 0x3C7F55)
        case .bodyKnee: (0xB8338F, 0xFF7AD1)
        case .bodyHip: (0x8A4FD0, 0xB39BFF)
        case .bodyTorso: (0x0F8C8C, 0x4FD8E0)
        }
    }

    /// Over video the bright variant reads best, whatever the app's theme.
    public static func videoRGB(_ token: TWColorToken) -> RGB {
        rgb(token, .dark)
    }
}

public extension Color {
    static func tw(_ token: TWColorToken) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let theme: TWTheme = traits.userInterfaceStyle == .dark ? .dark : .light
            let highContrast = traits.accessibilityContrast == .high
            return UIColor(resolved(token, theme, highContrast: highContrast))
        })
        #else
        Color(nsColor: NSColor(name: nil) { appearance in
            let dark: [NSAppearance.Name] = [.darkAqua, .accessibilityHighContrastDarkAqua]
            let highContrast: [NSAppearance.Name] = [.accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua]
            let match = appearance.bestMatch(from: [.aqua] + dark + highContrast) ?? .aqua
            let theme: TWTheme = dark.contains(match) ? .dark : .light
            return NSColor(resolved(token, theme, highContrast: highContrast.contains(match)))
        })
        #endif
    }

    init(hex: UInt32) {
        let rgb = RGB(hex: hex)
        self.init(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    private static func resolved(_ token: TWColorToken, _ theme: TWTheme, highContrast: Bool) -> RGB {
        TWPalette.rgb(highContrast ? TWPalette.highContrastSubstitute(token) : token, theme)
    }
}

#if canImport(UIKit)
private extension UIColor {
    convenience init(_ rgb: RGB) {
        self.init(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
    }
}
#else
private extension NSColor {
    convenience init(_ rgb: RGB) {
        self.init(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
    }
}
#endif
