import SwiftUI

struct GolfColorPalette: Equatable, Sendable {
    let primary: Color
    let secondary: Color
    let tertiary: Color

    static let dark = GolfColorPalette(
        primary: .golfPurple80,
        secondary: .golfPurpleGrey80,
        tertiary: .golfPink80
    )

    static let light = GolfColorPalette(
        primary: .golfPurple40,
        secondary: .golfPurpleGrey40,
        tertiary: .golfPink40
    )
}

private struct GolfColorPaletteKey: EnvironmentKey {
    static let defaultValue: GolfColorPalette = .dark
}

extension EnvironmentValues {
    var golfColors: GolfColorPalette {
        get { self[GolfColorPaletteKey.self] }
        set { self[GolfColorPaletteKey.self] = newValue }
    }
}

struct GolfTrackerTheme<Content: View>: View {
    @Environment(\.colorScheme) private var systemColorScheme
    var darkTheme: Bool? = nil
    @ViewBuilder var content: () -> Content

    private var isDark: Bool {
        darkTheme ?? (systemColorScheme == .dark)
    }

    private var palette: GolfColorPalette {
        isDark ? .dark : .light
    }

    var body: some View {
        content()
            .environment(\.golfColors, palette)
            .font(GolfTypography.bodyLarge)
            .tint(palette.primary)
            .preferredColorScheme(darkTheme.map { $0 ? .dark : .light })
    }
}
