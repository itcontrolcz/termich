import Foundation
import AppKit
import CoreFoundation

enum ThemeImportError: LocalizedError {
    case invalid(String)
    var errorDescription: String? {
        switch self { case .invalid(let message): return message }
    }
}

enum ITermThemeImporter {
    static func decode(_ data: Data, name: String) throws -> TerminalTheme {
        guard data.count <= 2_000_000,
              let root = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw ThemeImportError.invalid(tr("Soubor není platné barevné téma iTerm2."))
        }
        func color(_ key: String, fallback: UInt32? = nil) throws -> UInt32 {
            guard let raw = root[key] else {
                if let fallback { return fallback }
                throw ThemeImportError.invalid(String(format: tr("V tématu chybí barva %@."), key))
            }
            guard let values = raw as? [String: Any] else { throw ThemeImportError.invalid(String(format: tr("Neplatná barva %@."), key)) }
            func component(_ name: String) throws -> CGFloat {
                guard let number = values[name + " Component"] as? NSNumber,
                      CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
                      (0...1).contains(number.doubleValue) else { throw ThemeImportError.invalid(String(format: tr("Neplatná složka barvy %@."), key)) }
                return CGFloat(number.doubleValue)
            }
            let r = try component("Red"), g = try component("Green"), b = try component("Blue")
            let converted: NSColor?
            switch (values["Color Space"] as? String ?? "Calibrated").lowercased() {
            case "srgb": converted = NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
            case "calibrated": converted = NSColor(calibratedRed: r, green: g, blue: b, alpha: 1).usingColorSpace(.sRGB)
            case "p3", "display p3", "displayp3": converted = NSColor(displayP3Red: r, green: g, blue: b, alpha: 1).usingColorSpace(.sRGB)
            default: throw ThemeImportError.invalid(String(format: tr("Nepodporovaný barevný prostor u %@."), key))
            }
            guard let rgb = converted else { throw ThemeImportError.invalid(String(format: tr("Barvu %@ nelze převést do RGB."), key)) }
            func channel(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
            return channel(rgb.redComponent) << 16 | channel(rgb.greenComponent) << 8 | channel(rgb.blueComponent)
        }
        let background = try color("Background Color")
        let foreground = try color("Foreground Color")
        let palette = try (0..<16).map { try color("Ansi \($0) Color") }
        let cursor = try color("Cursor Color", fallback: foreground)
        let selection = try color("Selection Color", fallback: mix(background, foreground, amount: 0.25))
        let light = luminance(background) > 0.5
        let accent = abs(luminance(palette[4]) - luminance(background)) > 0.12 ? palette[4] : foreground
        let cleanName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        return TerminalTheme(id: "imported-" + UUID().uuidString, name: cleanName.isEmpty ? tr("Importované téma") : cleanName,
            background: background, foreground: foreground, accent: accent,
            sidebar: mix(background, light ? 0x000000 : foreground, amount: light ? 0.04 : 0.045),
            selection: selection, ansi: palette, light: light, cursor: cursor)
    }
    private static func mix(_ a: UInt32, _ b: UInt32, amount: Double) -> UInt32 {
        var result: UInt32 = 0
        for shift in [0, 8, 16] {
            let x = Double((a >> shift) & 255), y = Double((b >> shift) & 255)
            result |= UInt32((x * (1 - amount) + y * amount).rounded()) << shift
        }
        return result
    }
    private static func luminance(_ hex: UInt32) -> Double {
        0.2126 * Double((hex >> 16) & 255) / 255 + 0.7152 * Double((hex >> 8) & 255) / 255 + 0.0722 * Double(hex & 255) / 255
    }
}

extension Store {
    func importTheme(from url: URL) throws {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 2_000_000 else { throw ThemeImportError.invalid(tr("Soubor tématu je příliš velký.")) }
        let data = try Data(contentsOf: url)
        var imported = try ITermThemeImporter.decode(data, name: url.deletingPathExtension().lastPathComponent)
        let baseName = imported.name
        var suffix = 2
        while themes.contains(where: { $0.name == imported.name }) {
            imported.name = "\(baseName) (\(suffix))"
            suffix += 1
        }
        let updated = importedThemes + [imported]
        let encoded = try JSONEncoder().encode(updated)
        preferences.set(encoded, forKey: "importedThemes")
        importedThemes = updated
        themeID = imported.id
    }
    func removeImportedTheme(_ id: String) {
        guard importedThemes.contains(where: { $0.id == id }) else { return }
        if themeID == id { themeID = "homebrew" }
        if applicationThemeID == id { applicationThemeID = "" }
        importedThemes.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(importedThemes) { preferences.set(data, forKey: "importedThemes") }
    }
}
