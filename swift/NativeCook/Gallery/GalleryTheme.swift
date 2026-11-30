import SwiftUI
import UIKit

// The gallery's own look: monochrome, light and dark following the system, with one gradient as
// its only colour. Blocks bring their colours with them and don't read these.
enum GalleryColors {
    static let background = dynamic(light: 0xFAFAFA, dark: 0x0A0A0A)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x141414)
    static let surfacePressed = dynamic(light: 0xF2F2F2, dark: 0x1E1E1E)
    static let ink = dynamic(light: 0x0A0A0A, dark: 0xF5F5F5)
    /// Text on a solid ink fill (the selected chip).
    static let onInk = dynamic(light: 0xFAFAFA, dark: 0x0A0A0A)
    static let secondary = dynamic(light: 0x6B6B6B, dark: 0x8E8E8E)
    static let hairline = dynamic(light: (0x000000, 0.08), dark: (0xFFFFFF, 0.10))
    /// Quiet fills inside a surface: the search field, the panel's current row.
    static let fill = dynamic(light: (0x000000, 0.05), dark: (0xFFFFFF, 0.07))
    static let scrim = Color.black.opacity(0.4)

    /// Behind an open block before it paints: the old gallery's dark whatever the system says, so a
    /// block that leaves its background clear looks and records as it always did.
    static let stage = Color(red: 18 / 255, green: 18 / 255, blue: 16 / 255)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        dynamic(light: (light, 1), dark: (dark, 1))
    }

    private static func dynamic(light: (UInt32, CGFloat), dark: (UInt32, CGFloat)) -> Color {
        Color(UIColor { traits in
            let (hex, alpha) = traits.userInterfaceStyle == .dark ? dark : light
            return galleryUIColor(hex, alpha: alpha)
        })
    }
}

/// The one gradient, sunset to cyan. It appears only under the selected chip, beside the current
/// block in the panel, and as a faint glow behind a large title.
enum GalleryGradient {
    static let colors: [Color] = [0xFF6A3D, 0xFF2E93, 0x7B5CFF, 0x2FD4FF].map { Color(galleryUIColor($0)) }
    static let horizontal = LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    static let vertical = LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
}

/// A soft, blurred wash of the gradient behind a large title, kept at a very low opacity.
struct GalleryTitleGlow: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(0..<4, id: \.self) { i in
                Ellipse()
                    .fill(GalleryGradient.colors[i])
                    .frame(width: 120, height: 54)
                    .offset(x: CGFloat(i) * 70, y: i.isMultiple(of: 2) ? 6 : -6)
            }
        }
        .frame(width: 330, height: 80, alignment: .leading)
        .blur(radius: 34)
        .opacity(scheme == .dark ? 0.26 : 0.18)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum GalleryType {
    static let largeTitle = Font.system(size: 34, weight: .bold)
    static let caption = Font.system(size: 13)
    static let overline = Font.system(size: 12, weight: .semibold)
    static let sectionTitle = Font.system(size: 17, weight: .semibold)
    static let row = Font.system(size: 16, weight: .semibold)
    static let secondary = Font.system(size: 13)
}

private func galleryUIColor(_ hex: UInt32, alpha: CGFloat = 1) -> UIColor {
    UIColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}
