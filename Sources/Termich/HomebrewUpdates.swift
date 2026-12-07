import AppKit
import SwiftUI
import Sparkle

struct HomebrewInstallation: Equatable {
    static let formula = "itcontrolcz/termich/termich"
    let prefix: URL
    var executable: URL { prefix.appendingPathComponent("bin/brew") }
    var application: URL { prefix.appendingPathComponent("opt/termich/Termich.app") }
    static func detect(_ info: [String: Any]) -> HomebrewInstallation? {
        guard info["TermichDistributionChannel"] as? String == "homebrew",
              let path = info["TermichHomebrewPrefix"] as? String,
              ["/opt/homebrew", "/usr/local"].contains(path) else { return nil }
        return .init(prefix: URL(fileURLWithPath: path))
    }
}

final class HomebrewUpdates: ObservableObject {
    static let shared = HomebrewUpdates()
    enum Phase: Equatable { case idle, updating, ready, failed }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var log = ""
    @Published private(set) var installedVersion = ""
    private(set) var installedBuild: String?
    private(set) var installation: HomebrewInstallation?
    init(installation: HomebrewInstallation? = nil) { self.installation = installation }
    private var running: Process?
    private var window: NSWindow?
    func present(_ installation: HomebrewInstallation) {
        self.installation = installation
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 500), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.center()
            window.contentViewController = NSHostingController(rootView: HomebrewUpdateView(updates: self))
            self.window = window
        }
        window?.title = tr("Aktualizace přes Homebrew")
        window?.makeKeyAndOrderFront(nil)
    }
    func start() {
        guard phase != .updating, let installation else { return }
        guard FileManager.default.isExecutableFile(atPath: installation.executable.path) else {
            phase = .failed; log = tr("Homebrew není dostupný na původním místě instalace."); return
        }
        phase = .updating; log = ""; installedBuild = nil
        run(arguments: ["update"], installation: installation) { [weak self] success in
            guard let self, success else { return }
            self.run(arguments: ["upgrade", "--formula", HomebrewInstallation.formula], installation: installation) { [weak self] success in
                guard let self, success else { return }
                self.readInstalledVersion(installation)
            }
        }
    }
    private func append(_ text: String) { log = String((log + text).suffix(64_000)) }
    private func run(arguments: [String], installation: HomebrewInstallation, completion: @escaping (Bool) -> Void) {
        let process = Process(); let output = Pipe()
        process.executableURL = installation.executable; process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = installation.prefix.appendingPathComponent("bin").path + ":/usr/bin:/bin:/usr/sbin:/sbin"
        environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        environment["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"
        environment["HOMEBREW_NO_ANALYTICS"] = "1"
        environment["HOMEBREW_NO_ENV_HINTS"] = "1"
        environment["HOMEBREW_NO_COLOR"] = "1"
        environment["HOMEBREW_NO_ASK"] = "1"
        process.environment = environment
        process.standardOutput = output; process.standardError = output; process.standardInput = FileHandle.nullDevice
        append("$ brew " + arguments.joined(separator: " ") + "\n")
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            let text = String(decoding: data, as: UTF8.self)
            DispatchQueue.main.async { self?.append(text) }
        }
        process.terminationHandler = { [weak self] process in
            DispatchQueue.main.async {
                guard let self else { return }
                self.running = nil
                if process.terminationStatus != 0 {
                    self.phase = .failed
                    self.append("\n" + tr("Aktualizace selhala. Běžící spojení zůstávají otevřená.") + "\n")
                }
                completion(process.terminationStatus == 0)
            }
        }
        running = process
        do { try process.run() }
        catch { running = nil; output.fileHandleForReading.readabilityHandler = nil; phase = .failed; append(error.localizedDescription); completion(false) }
    }
    private func readInstalledVersion(_ installation: HomebrewInstallation) {
        let url = installation.application.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: url), let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == "cz.itcontrol.termich",
              info["TermichDistributionChannel"] as? String == "homebrew",
              info["TermichHomebrewPrefix"] as? String == installation.prefix.path,
              let build = info["CFBundleVersion"] as? String, let version = info["CFBundleShortVersionString"] as? String else {
            phase = .failed; append(tr("Nově sestavenou aplikaci nelze ověřit.")); return
        }
        guard SUStandardVersionComparator.default.compareVersion(build, toVersion: AppUpdates.currentBuild) == .orderedDescending else {
            phase = .idle; installedBuild = nil
            append("\n" + tr("Homebrew zatím nenabízí novější sestavení.") + "\n"); return
        }
        installedBuild = build; installedVersion = version; phase = .ready
    }
    func restart() {
        guard phase == .ready, let installedBuild else { return }
        AppUpdates.shared.beginHomebrewRestart(build: installedBuild)
        NSApp.terminate(nil)
    }
    func scheduleRelaunch() throws {
        guard let installation, phase == .ready else { throw CocoaError(.fileNoSuchFile) }
        guard let resource = Bundle.main.resourceURL?.appendingPathComponent("relaunch-homebrew.sh") else { throw CocoaError(.fileNoSuchFile) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("termich-relaunch-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let script = folder.appendingPathComponent("relaunch.sh")
        try FileManager.default.copyItem(at: resource, to: script)
        let process = Process(); process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier), installation.application.path]
        process.standardInput = FileHandle.nullDevice; process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        try process.run()
    }
}
struct HomebrewUpdateView: View {
    @ObservedObject var updates: HomebrewUpdates
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Aktualizace přes Homebrew").font(.title2.bold())
            Text("Homebrew obnoví seznam balíčků a sestaví novou verzi na tomto Macu. Spojení zůstanou otevřená do potvrzeného restartu.")
            if updates.phase == .updating { ProgressView("Probíhá sestavení a instalace…") }
            ScrollView { Text(updates.log).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            HStack {
                if updates.phase == .ready {
                    Text("Termich " + updates.installedVersion)
                    Spacer()
                    Button("Restartovat a obnovit spojení") { updates.restart() }
                } else {
                    Spacer()
                    Button("Aktualizovat přes Homebrew") { updates.start() }.disabled(updates.phase == .updating)
                }
            }
            Text("Běžící programy a neuložené úpravy se při restartu neobnoví. SSH se připojí znovu.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(minWidth: 550, minHeight: 350)
    }
}
