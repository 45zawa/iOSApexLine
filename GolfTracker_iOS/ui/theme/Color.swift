import SwiftUI

// APEX LINE theme colors: deep green + light green only (no gold).
// Keep these in sync with Android (ui/theme/Color.kt) and Web (app/globals.css).
extension Color {
    // Light scheme
    static let apexPrimary = Color(red: 0x0E / 255.0, green: 0x3B / 255.0, blue: 0x2C / 255.0) // #0E3B2C
    static let apexOnPrimary = Color.white
    static let apexPrimaryContainer = Color(red: 0xDC / 255.0, green: 0xE9 / 255.0, blue: 0xDF / 255.0) // #DCE9DF
    static let apexSecondary = Color(red: 0x1D / 255.0, green: 0x5C / 255.0, blue: 0x43 / 255.0) // #1D5C43 medium green
    static let apexSecondaryContainer = Color(red: 0xEA / 255.0, green: 0xF2 / 255.0, blue: 0xEC / 255.0) // #EAF2EC
    static let apexTertiary = Color(red: 0x4C / 255.0, green: 0x84 / 255.0, blue: 0x68 / 255.0) // #4C8468 lighter green
    static let apexBackground = Color(red: 0xF7 / 255.0, green: 0xF8 / 255.0, blue: 0xF5 / 255.0) // #F7F8F5
    static let apexSurface = Color.white
    static let apexOnSurface = Color(red: 0x1A / 255.0, green: 0x1F / 255.0, blue: 0x1C / 255.0) // #1A1F1C
    static let apexSurfaceVariant = Color(red: 0xE7 / 255.0, green: 0xEC / 255.0, blue: 0xE8 / 255.0) // #E7ECE8
    static let apexOnSurfaceVariant = Color(red: 0x45 / 255.0, green: 0x4D / 255.0, blue: 0x47 / 255.0) // #454D47
    static let apexOutline = Color(red: 0xC8 / 255.0, green: 0xCF / 255.0, blue: 0xC9 / 255.0) // #C8CFC9
    static let apexOutlineVariant = Color(red: 0xDD / 255.0, green: 0xE3 / 255.0, blue: 0xDE / 255.0) // #DDE3DE

    // Dark scheme (deep-green based)
    static let apexPrimaryDark = Color(red: 0x8F / 255.0, green: 0xC7 / 255.0, blue: 0xA8 / 255.0) // #8FC7A8
    static let apexPrimaryContainerDark = Color(red: 0x1D / 255.0, green: 0x3A / 255.0, blue: 0x2C / 255.0) // #1D3A2C
    static let apexSecondaryDark = Color(red: 0x6F / 255.0, green: 0xA9 / 255.0, blue: 0x8A / 255.0) // #6FA98A
    static let apexTertiaryDark = Color(red: 0xA8 / 255.0, green: 0xCD / 255.0, blue: 0xB5 / 255.0) // #A8CDB5
    static let apexBackgroundDark = Color(red: 0x0C / 255.0, green: 0x15 / 255.0, blue: 0x11 / 255.0) // #0C1511
    static let apexSurfaceDark = Color(red: 0x12 / 255.0, green: 0x1E / 255.0, blue: 0x17 / 255.0) // #121E17
    static let apexOnSurfaceDark = Color(red: 0xE7 / 255.0, green: 0xEC / 255.0, blue: 0xE8 / 255.0) // #E7ECE8
}
