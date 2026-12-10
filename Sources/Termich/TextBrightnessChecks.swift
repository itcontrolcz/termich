import AppKit
import SwiftUI

private final class BrightnessPreviewFixture: ObservableObject {
    @Published var theme = ThemeCatalog.find("homebrew")
}
private struct BrightnessPreviewFixtureView: View {
    @ObservedObject var fixture: BrightnessPreviewFixture
    var body: some View {
        ProfileFontPreview(theme: fixture.theme, fallbackFontName: "", fallbackFontSize: 18)
    }
}

func checkTextBrightness(in directory: URL, check: (Bool, String) -> Void) {
    let fixture = BrightnessPreviewFixture()
    let host = NSHostingView(rootView: BrightnessPreviewFixtureView(fixture: fixture))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 75), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    window.orderFront(nil)
    defer { window.close() }
    func previewGreen(_ brightness: Double?) -> Int {
        fixture.theme.textBrightness = brightness
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return 0 }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        var total = 0
        for y in 0..<bitmap.pixelsHigh { for x in 0..<bitmap.pixelsWide {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
            if color.greenComponent > color.redComponent * 1.3 && color.greenComponent > color.blueComponent * 1.3 {
                total += Int(color.greenComponent * 255)
            }
        } }
        return total
    }
    let fullPreview = previewGreen(nil), dimPreview = previewGreen(0.5), resetPreview = previewGreen(nil)
    check(fullPreview > 1000 && dimPreview > fullPreview / 3 && dimPreview < fullPreview * 3 / 4 && abs(resetPreview - fullPreview) < fullPreview / 20,
          "The visible font preview reacts immediately to brightness changes and reset in the same hosting view")
    let view = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
    view.nativeBackgroundColor = .black; view.nativeForegroundColor = .green
    view.font = .monospacedSystemFont(ofSize: 22, weight: .regular)
    func peakGreen(_ prefix: String, brightness: CGFloat) -> Int {
        view.textBrightness = brightness
        view.feed(text: "\u{1b}[?25l\u{1b}[0m\u{1b}[2J\u{1b}[H" + prefix + "MMMMMMMM")
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 100, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.cgContext.textMatrix = .identity
        NSColor.black.setFill(); NSBezierPath(rect: view.bounds).fill()
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        guard let bytes = bitmap.bitmapData else { return 0 }
        var maximum = 0
        for y in 0..<bitmap.pixelsHigh { for x in 0..<bitmap.pixelsWide { maximum = max(maximum, Int(bytes[y * bitmap.bytesPerRow + x * 4 + 1])) } }
        return maximum
    }
    let modes = ["", "\u{1b}[32m", "\u{1b}[38;5;46m", "\u{1b}[38;2;0;255;0m"]
    check(modes.allSatisfy { prefix in
        let full = peakGreen(prefix, brightness: 1), dimmed = peakGreen(prefix, brightness: 0.5)
        return full > 100 && dimmed > full / 4 && dimmed < full * 4 / 5
    }, "Native rendering dims default, ANSI, indexed and truecolor text")
    let original = view.getTerminal().getCharData(col: 0, row: 0)?.attribute
    view.textBrightness = 0.7; view.selectAll()
    check(view.getSelection() == "MMMMMMMM" && view.getTerminal().getCharData(col: 0, row: 0)?.attribute == original,
          "Brightness changes preserve copied text and original terminal color attributes")
    let suite = "TermichBrightness." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let location = directory.appendingPathComponent("brightness.json")
    let store = Store(historyLocation: location, startInitial: false, preferences: preferences)
    store.applicationThemeID = "nord"
    var draft = store.makeProfileDraft(); draft.textBrightness = 0.6
    do {
        try store.saveProfile(draft)
        store.open(Connection(kind: "shell", target: "/bin/sh"))
        let reloaded = Store(historyLocation: location, startInitial: false, preferences: preferences)
        check(store.active?.terminal.textBrightness == 0.6 && reloaded.theme.textBrightness == 0.6 && reloaded.applicationThemeID == "nord",
              "Profile brightness persists and applies to new terminals independently of Nord application appearance")
        var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as! [String: Any]
        legacy.removeValue(forKey: "textBrightness")
        let restored = try JSONDecoder().decode(TerminalTheme.self, from: JSONSerialization.data(withJSONObject: legacy))
        check(restored.resolvedTextBrightness == 1, "Earlier profiles keep their original full text brightness")
    } catch { check(false, "Text brightness profile: \(error)") }
}
