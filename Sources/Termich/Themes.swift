import SwiftUI
import AppKit
import SwiftTerm

func themeNSColor(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func themeColor(_ hex: UInt32) -> SwiftUI.Color { SwiftUI.Color(nsColor: themeNSColor(hex)) }

struct TerminalTheme: Identifiable, Equatable, Codable {
    let id: String
    var name: String
    var background: UInt32
    var foreground: UInt32
    var accent: UInt32
    var sidebar: UInt32
    var selection: UInt32
    var ansi: [UInt32]
    var highlighting: HighlightSettings? = nil
    var light = false
    var cursor: UInt32? = nil
    var fontName: String? = nil
    var fontSize: Double? = nil
    var textBrightness: Double? = nil
    var resolvedTextBrightness: Double {
        guard let value = textBrightness, value.isFinite else { return 1 }
        return min(max(value, 0.4), 1)
    }
    var accentColor: SwiftUI.Color { themeColor(accent) }
    var sidebarColor: SwiftUI.Color { themeColor(sidebar) }
    var backgroundColor: SwiftUI.Color { themeColor(background) }
    var foregroundColor: SwiftUI.Color { themeColor(foreground) }
    var palette: [SwiftTerm.Color] {
        ansi.map { hex in SwiftTerm.Color(red: UInt16((hex >> 16) & 255) * 257, green: UInt16((hex >> 8) & 255) * 257, blue: UInt16(hex & 255) * 257) }
    }
}

enum ThemeCatalog {
    // Terminal.app's classic ANSI colors for applications such as MC. Shell output
    // continues to use the chosen profile's palette.
    static let applicationPalette: [UInt32] = [
        0x000000, 0x990000, 0x00A600, 0x999900, 0x0000B2, 0xB200B2, 0x00A6B2, 0xBFBFBF,
        0x666666, 0xE60000, 0x00D900, 0xE6E600, 0x0000FF, 0xE600E6, 0x00E6E6, 0xFFFFFF
    ]
    static var applicationColors: [SwiftTerm.Color] {
        applicationPalette.map { SwiftTerm.Color(red: UInt16(($0 >> 16) & 255) * 257, green: UInt16(($0 >> 8) & 255) * 257, blue: UInt16($0 & 255) * 257) }
    }

    static let all: [TerminalTheme] = [
        TerminalTheme(id: "homebrew", name: "Homebrew", background: 0x000000, foreground: 0x40FF5C, accent: 0x40FF5C, sidebar: 0x06100A, selection: 0x214D30,
            ansi: [0x202020,0xFF5F56,0x40D96B,0xE5C76B,0x5C9DFF,0xC678DD,0x56B6C2,0xDADADA,0x707070,0xFF8080,0x64FF83,0xFFF08A,0x8AB9FF,0xE59AFF,0x80DFEB,0xFFFFFF]),
        TerminalTheme(id: "homebrew-soft", name: "Homebrew Soft", background: 0x080C09, foreground: 0x9CC7A0, accent: 0x87B58D, sidebar: 0x0C1510, selection: 0x253E2D,
            ansi: [0x1B241E,0xC98282,0x88AD8C,0xC2B27C,0x829FBE,0xAE94B8,0x86B5B4,0xC5CDC7,0x637368,0xDFA0A0,0xB1D7B5,0xDBCC9C,0xA6BFDB,0xCBB1D5,0xA7D1CF,0xE2E9E3]),
        TerminalTheme(id: "homebrew-blue", name: "Homebrew Blue", background: 0x070B10, foreground: 0x9ABBD6, accent: 0x83AED4, sidebar: 0x0D151F, selection: 0x23384E,
            ansi: [0x19232F,0xC9828A,0x88AD98,0xC2B48A,0x7FA3CA,0xAD96C2,0x80B6C7,0xC7D0DA,0x60758B,0xDEA1A8,0xAED0BC,0xDCD0A7,0xADCBE8,0xCBB5DD,0xA4D0DC,0xE3EBF3]),
        TerminalTheme(id: "dracula", name: "Dracula", background: 0x282A36, foreground: 0xF8F8F2, accent: 0xBD93F9, sidebar: 0x21222C, selection: 0x44475A,
            ansi: [0x21222C,0xFF5555,0x50FA7B,0xF1FA8C,0xBD93F9,0xFF79C6,0x8BE9FD,0xF8F8F2,0x6272A4,0xFF6E6E,0x69FF94,0xFFFFA5,0xD6ACFF,0xFF92DF,0xA4FFFF,0xFFFFFF]),
        TerminalTheme(id: "nord", name: "Nord", background: 0x2E3440, foreground: 0xD8DEE9, accent: 0x88C0D0, sidebar: 0x272D38, selection: 0x434C5E,
            ansi: [0x3B4252,0xBF616A,0xA3BE8C,0xEBCB8B,0x81A1C1,0xB48EAD,0x88C0D0,0xE5E9F0,0x4C566A,0xBF616A,0xA3BE8C,0xEBCB8B,0x81A1C1,0xB48EAD,0x8FBCBB,0xECEFF4]),
        TerminalTheme(id: "solarized-dark", name: "Solarized Dark", background: 0x002B36, foreground: 0x839496, accent: 0x2AA198, sidebar: 0x00252E, selection: 0x073642,
            ansi: [0x073642,0xDC322F,0x859900,0xB58900,0x268BD2,0xD33682,0x2AA198,0xEEE8D5,0x002B36,0xCB4B16,0x586E75,0x657B83,0x839496,0x6C71C4,0x93A1A1,0xFDF6E3]),
        TerminalTheme(id: "solarized-light", name: "Solarized Light", background: 0xFDF6E3, foreground: 0x657B83, accent: 0x268BD2, sidebar: 0xEEE8D5, selection: 0xDDD6C1,
            ansi: [0x073642,0xDC322F,0x859900,0xB58900,0x268BD2,0xD33682,0x2AA198,0xEEE8D5,0x002B36,0xCB4B16,0x586E75,0x657B83,0x839496,0x6C71C4,0x93A1A1,0xFDF6E3], light: true),
        TerminalTheme(id: "one-dark", name: "One Dark", background: 0x282C34, foreground: 0xABB2BF, accent: 0x61AFEF, sidebar: 0x21252B, selection: 0x3E4451,
            ansi: [0x282C34,0xE06C75,0x98C379,0xE5C07B,0x61AFEF,0xC678DD,0x56B6C2,0xABB2BF,0x5C6370,0xE06C75,0x98C379,0xE5C07B,0x61AFEF,0xC678DD,0x56B6C2,0xFFFFFF])
    ]
    static func find(_ id: String) -> TerminalTheme { all.first { $0.id == id } ?? all[0] }
}
private struct ApplicationThemeKey: EnvironmentKey { static let defaultValue = ThemeCatalog.all[0] }
private struct TerminalThemeKey: EnvironmentKey { static let defaultValue = ThemeCatalog.all[0] }
extension EnvironmentValues {
    var applicationTheme: TerminalTheme {
        get { self[ApplicationThemeKey.self] }
        set { self[ApplicationThemeKey.self] = newValue }
    }
    var terminalTheme: TerminalTheme {
        get { self[TerminalThemeKey.self] }
        set { self[TerminalThemeKey.self] = newValue }
    }
}

struct ThemePreview: View {
    let theme: TerminalTheme
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(theme.name).font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("NÁHLED").font(.system(size: 9, weight: .medium)).tracking(1)
            }.foregroundStyle(theme.accentColor).padding(12).background(theme.sidebarColor)
            VStack(alignment: .leading, spacing: 7) {
                HighlightPreview(theme: theme, compact: true).frame(height: 62)
                HStack(spacing: 3) {
                    ForEach(0..<16, id: \.self) { i in RoundedRectangle(cornerRadius: 2).fill(themeColor(theme.ansi[i]).opacity(theme.resolvedTextBrightness)).frame(height: 13) }
                }.padding(.top, 8)
                Text("Náhled používá skutečné zvýrazňování terminálu. Skupiny, barvy a vlastní pravidla upravíte v editoru profilu.")
                    .font(.system(size: 11)).foregroundStyle(theme.foregroundColor.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            }.font(.custom(TerminalFonts.resolve(theme.fontName ?? "", 12).fontName, size: 12)).padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }.background(theme.backgroundColor).clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.accentColor.opacity(0.25), lineWidth: 1))
    }
}
