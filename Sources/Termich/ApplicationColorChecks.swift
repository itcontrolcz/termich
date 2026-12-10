import AppKit
import Foundation

func checkApplicationColors(in directory: URL, check: (Bool, String) -> Void) {
    func pixels(_ view: TerminalSurface) -> Data {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 650, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return Data() }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.cgContext.textMatrix = .identity
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        guard let bytes = bitmap.bitmapData else { return Data() }
        return Data(bytes: bytes, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
    }
    let session = Session(Connection(kind: "shell", target: "/bin/sh"))
    let view = session.terminal
    func whiteTextIntensity(_ style: String) -> Int {
        view.feed(text: "\u{1b}[?1049h\u{1b}[?25l\u{1b}[0m\u{1b}[2J\u{1b}[H\u{1b}[" + style + ";44m████████")
        let data = pixels(view)
        return stride(from: 0, to: max(0, data.count - 3), by: 4).map { Int(data[$0]) }.max() ?? 0
    }
    let normalWhite = whiteTextIntensity("0;37"), boldWhite = whiteTextIntensity("1;37"), explicitBrightWhite = whiteTextIntensity("0;97")
    check(normalWhite > 100 && boldWhite == normalWhite && explicitBrightWhite > boldWhite + 20,
          "MC bold white retains the normal Terminal.app shade while explicitly requested bright white remains brighter")
    view.feed(text: "\u{1b}[?1049h\u{1b}[37;44m MC blue panel \u{1b}[1;33m Name \u{1b}[0;30;46m selected \u{1b}[0m default\r\n\u{1b}[38;2;25;50;75mtruecolor\u{1b}[38;5;202m indexed202 \u{1b}[0m")
    let baseline = pixels(view)
    check(!baseline.isEmpty && ThemeCatalog.all.allSatisfy { theme in session.applyTheme(theme); return pixels(view) == baseline },
          "Alternate-screen application colors stay pixel-identical across every terminal profile")
    view.feed(text: "\u{1b}[?1049l\u{1b}[0m\u{1b}[2J\u{1b}[H\u{1b}[34mBLUE\u{1b}[0m ERROR shell")
    session.applyTheme(ThemeCatalog.all[0])
    let shellBaseline = pixels(view)
    session.applyTheme(ThemeCatalog.find("solarized-dark"))
    check(pixels(view) != shellBaseline, "Leaving an application restores the selected shell palette and highlighting")
    session.applyTheme(ThemeCatalog.all[0])
    check(pixels(view) == shellBaseline, "Application palette caches do not leak into restored shell colors")

    // FreeBSD make config / bsddialog may remain in the normal screen buffer.
    view.feed(text: "\u{1b}[0;37;44m\u{1b}[2J\u{1b}[H" +
              "\u{1b}[8;8H\u{1b}[30;47m make config \u{1b}[34m node options \u{1b}[31m JIT " +
              "\u{1b}[9;8H\u{1b}[30;47m [X] DOCS \u{1b}[1;33;44m OK \u{1b}[0;37;44m")
    func interior(_ bytes: Data) -> Data {
        guard bytes.count >= 900 * 650 * 4 else { return Data() }
        var result = Data()
        for row in 12..<638 { result.append(bytes.subdata(in: (row * 3600 + 40)..<(row * 3600 + 3560))) }
        return result
    }
    let dialogBaseline = interior(pixels(view))
    check(!view.getTerminal().isCurrentBufferAlternate && !dialogBaseline.isEmpty && ThemeCatalog.all.allSatisfy { theme in
        session.applyTheme(theme)
        return interior(pixels(view)) == dialogBaseline
    }, "Normal-screen make config color pairs remain pixel-identical across every profile")
    view.feed(text: "\u{1b}[0m\u{1b}[2J\u{1b}[H\u{1b}[34mBLUE\u{1b}[0m normal shell")
    session.applyTheme(ThemeCatalog.all[0])
    let restored = pixels(view)
    session.applyTheme(ThemeCatalog.find("homebrew-blue"))
    check(pixels(view) != restored, "Foreground-only shell output still follows its profile after a normal-screen dialog")

    guard let mc = ["/opt/homebrew/bin/mc", "/usr/local/bin/mc", "/usr/bin/mc"].first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        print("SKIP Actual MC is not installed"); return
    }
    let home = directory.appendingPathComponent("mc-color-fixture")
    do {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try "example".write(to: home.appendingPathComponent("file.txt"), atomically: true, encoding: .utf8)
    } catch { check(false, "MC color fixture: \(error)"); return }
    let live = Session(Connection(kind: "shell", target: "/bin/sh"))
    var env = ProcessInfo.processInfo.environment
    for key in ["COLUMNS", "LINES"] { env.removeValue(forKey: key) }
    env["HOME"] = home.path
    env["XDG_CONFIG_HOME"] = home.appendingPathComponent("config").path
    env["XDG_CACHE_HOME"] = home.appendingPathComponent("cache").path
    env["XDG_DATA_HOME"] = home.appendingPathComponent("data").path
    env["TERM"] = "xterm-256color"; env["MC_SKIN"] = "default"
    live.terminal.startProcess(executable: mc, args: ["--nosubshell", home.path, home.path], environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: home.path)
    defer { live.terminal.terminateProcess() }
    RunLoop.current.run(until: Date().addingTimeInterval(1.5))
    let emulator = live.terminal.getTerminal()
    let screen = (0..<emulator.rows).map { emulator.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }.joined(separator: "\n")
    check(emulator.isCurrentBufferAlternate && screen.contains("file.txt"), "Actual MC starts in alternate screen with isolated fixture files")
    let mcBaseline = pixels(live.terminal)
    var macBlue = 0, macCyan = 0
    for pixel in stride(from: 0, to: mcBaseline.count - 3, by: 4) {
        if mcBaseline[pixel] == 0 && mcBaseline[pixel + 1] == 0 && mcBaseline[pixel + 2] == 178 { macBlue += 1 }
        if mcBaseline[pixel] == 0 && mcBaseline[pixel + 1] == 166 && mcBaseline[pixel + 2] == 178 { macCyan += 1 }
    }
    check(macBlue > 10_000 && macCyan > 500, "Actual MC draws classic Terminal.app blue panels and cyan controls")
    check(ThemeCatalog.all.allSatisfy { theme in live.applyTheme(theme); return pixels(live.terminal) == mcBaseline },
          "Actual Midnight Commander remains pixel-identical when switching all terminal themes")
    live.terminal.send(txt: "\u{1b}0") // MC F10
    RunLoop.current.run(until: Date().addingTimeInterval(0.25))
}

func runApplicationColorChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("TermichApplicationColors-" + UUID().uuidString)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    checkApplicationColors(in: directory) { passed, label in print("\(passed ? "PASS" : "FAIL") \(label)"); if !passed { failures += 1 } }
    try? FileManager.default.removeItem(at: directory)
    exit(failures == 0 ? 0 : 1)
}
