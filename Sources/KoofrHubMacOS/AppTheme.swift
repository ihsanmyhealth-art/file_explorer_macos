import SwiftUI

struct FinderPalette {
    let isDark: Bool
    let accent: Color
    let sidebarBg: Color
    let toolbarBg: Color
    let canvasBg: Color
    let selectionSoftBg: Color
    let divider: Color
    let textPrimary: Color
    let textSecondary: Color
    let folderBlue: Color
    let dangerRed: Color

    static func resolve(colorScheme: ColorScheme, accentStyle: AccentStyle) -> FinderPalette {
        let isDark = colorScheme == .dark
        let accent: Color = {
            switch accentStyle {
            case .finderBlue: return Color(red: 0.04, green: 0.52, blue: 1.0)
            case .graphite: return Color(red: 0.45, green: 0.48, blue: 0.53)
            case .teal: return Color(red: 0.0, green: 0.54, blue: 0.48)
            case .indigo: return Color(red: 0.35, green: 0.34, blue: 0.84)
            }
        }()

        return FinderPalette(
            isDark: isDark,
            accent: accent,
            sidebarBg: isDark ? Color(white: 0.13) : Color(white: 0.95),
            toolbarBg: isDark ? Color(white: 0.16) : Color(white: 0.97),
            canvasBg: isDark ? Color(white: 0.10) : Color.white,
            selectionSoftBg: accent.opacity(isDark ? 0.22 : 0.12),
            divider: isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08),
            textPrimary: isDark ? Color.white : Color(white: 0.10),
            textSecondary: isDark ? Color(white: 0.65) : Color(white: 0.42),
            folderBlue: Color(red: 0.18, green: 0.64, blue: 0.98),
            dangerRed: Color(red: 0.92, green: 0.24, blue: 0.24)
        )
    }
}
