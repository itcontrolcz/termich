import AppKit
import SwiftUI
import Sparkle

struct HomebrewInstallation: Equatable {
    static let formula = "itcontrolcz/termich/termich"
    let prefix: URL
    var executable: URL { prefix.appendingPathComponent("bin/brew") }
    var application: URL { prefix.appendingPathComponent("opt/termich/Termich.app") }
    var environment: [String: String] {
        var result = ProcessInfo.processInfo.environment
        result["PATH"] = prefix.appendingPathComponent("bin").path + ":/usr/bin:/bin:/usr/sbin:/sbin"
        for name in ["HOMEBREW_NO_AUTO_UPDATE", "HOMEBREW_NO_INSTALL_CLEANUP", "HOMEBREW_NO_ANALYTICS", "HOMEBREW_NO_ENV_HINTS", "HOMEBREW_NO_COLOR", "HOMEBREW_NO_ASK"] { result[name] = "1" }
        return result
    }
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
    @Published private(set) var phase: Phase = .idle {
        didSet { if phase != .updating, startedAt != nil { finishedAt = Date() } }
    }
    @Published private(set) var stage: HomebrewUpdateStage = .metadata
    @Published private(set) var activity: HomebrewUpdateActivity = .metadata
    @Published private(set) var command = ""
    @Published private(set) var startedAt: Date?
    @Published private(set) var finishedAt: Date?
    @Published private(set) var lastOutputAt: Date?
    private var partialOutput = ""
    @Published private(set) var log = ""
    @Published private(set) var installedVersion = ""
    private(set) var installedBuild: String?
    private(set) var installation: HomebrewInstallation?
    let packages: HomebrewPackages
    var isBusy: Bool { phase == .updating || packages.busy }
    init(installation: HomebrewInstallation? = nil) {
        self.installation = installation
        packages = HomebrewPackages(installation: installation)
        packages.mayStart = { [weak self] in self?.phase != .updating }
    }
    private var running: Process?
    private var window: NSWindow?
    func present(_ installation: HomebrewInstallation) {
        self.installation = installation
        packages.installation = installation
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 840, height: 680), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.minSize = NSSize(width: 640, height: 560); window.center()
            window.contentViewController = NSHostingController(rootView: HomebrewUpdateView(updates: self))
            self.window = window
        }
        window?.title = tr("Aktualizace přes Homebrew")
        window?.makeKeyAndOrderFront(nil)
    }
    func start() {
        guard !isBusy, let installation else { return }
        startedAt = Date(); finishedAt = nil; lastOutputAt = nil
        stage = .metadata; activity = .metadata; command = ""; partialOutput = ""
        guard FileManager.default.isExecutableFile(atPath: installation.executable.path) else {
            phase = .failed; log = tr("Homebrew není dostupný na původním místě instalace."); return
        }
        phase = .updating; log = ""; installedBuild = nil
        run(arguments: ["update"], installation: installation) { [weak self] success in
            guard let self, success else { return }
            self.stage = .upgrade; self.activity = .preparing
            self.run(arguments: ["upgrade", "--formula", HomebrewInstallation.formula], installation: installation) { [weak self] success in
                guard let self, success else { return }
                self.stage = .verify; self.activity = .verifying
                self.readInstalledVersion(installation)
            }
        }
    }
    private func append(_ text: String) {
        log = String((log + text).suffix(64_000))
        lastOutputAt = Date()
        guard phase == .updating, stage == .upgrade else { return }
        let lines = (partialOutput + text).components(separatedBy: .newlines)
        partialOutput = String((lines.last ?? "").suffix(8192))
        for line in lines.dropLast() { if let reported = HomebrewUpdateActivity.reported(by: line) { activity = reported } }
    }
    private func run(arguments: [String], installation: HomebrewInstallation, completion: @escaping (Bool) -> Void) {
        let process = Process(); let output = Pipe(); let drained = DispatchGroup()
        drained.enter()
        partialOutput = ""
        command = "brew " + arguments.joined(separator: " ")
        process.executableURL = installation.executable; process.arguments = arguments
        process.environment = installation.environment
        process.standardOutput = output; process.standardError = output; process.standardInput = FileHandle.nullDevice
        append("$ brew " + arguments.joined(separator: " ") + "\n")
        process.terminationHandler = { [weak self] process in
            // Completion follows every queued output append, including the final
            // line. Do not lose the useful error tail when a build exits quickly.
            drained.notify(queue: .main) {
                guard let self else { return }
                self.running = nil
                if let reported = HomebrewUpdateActivity.reported(by: self.partialOutput) { self.activity = reported }
                self.partialOutput = ""
                if process.terminationStatus != 0 {
                    self.phase = .failed
                    self.append("\n" + tr("Aktualizace selhala. Běžící spojení zůstávají otevřená.") + "\n")
                }
                completion(process.terminationStatus == 0)
            }
        }
        running = process
        do {
            try process.run()
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let handle = output.fileHandleForReading
                defer { try? handle.close(); drained.leave() }
                try? readProcessOutput(handle) { data in
                    let text = String(decoding: data, as: UTF8.self)
                    DispatchQueue.main.async { self?.append(text) }
                }
            }
        } catch { drained.leave(); running = nil; phase = .failed; append(error.localizedDescription); completion(false) }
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
            append("\n" + tr("Homebrew zatím nenabízí novější sestavení.") + "\n")
            packages.refresh(refreshMetadata: false)
            return
        }
        installedBuild = build; installedVersion = version; phase = .ready
        packages.refresh(refreshMetadata: false)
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
    @ObservedObject private var packages: HomebrewPackages
    @ViewState private var follow = true
    init(updates: HomebrewUpdates) { self.updates = updates; self.packages = updates.packages }
    private var status: String {
        switch updates.phase {
        case .updating: return updates.activity.title
        case .ready: return String(format: tr("Termich %@ je připravený"), updates.installedVersion)
        case .failed: return tr("Aktualizace selhala")
        case .idle: return tr(updates.startedAt == nil ? "Připraveno k aktualizaci" : "Kontrola dokončena")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Aktualizace přes Homebrew").font(.title3.bold())
            Text("Homebrew obnoví seznam balíčků a sestaví novou verzi na tomto Macu. Spojení zůstanou otevřená do potvrzeného restartu.")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                ForEach(HomebrewUpdateStage.allCases, id: \.rawValue) { stage in
                    let done = updates.phase == .ready || (updates.startedAt != nil && updates.phase == .idle) || stage.rawValue < updates.stage.rawValue
                    Label(stage.title, systemImage: done ? "checkmark.circle.fill" : "\(stage.rawValue + 1).circle")
                        .foregroundStyle(done ? Color.green : (stage == updates.stage ? Color.accentColor : Color.secondary))
                    if stage != .verify { Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
                }
            }.font(.caption)
            HStack(alignment: .top, spacing: 10) {
                Group {
                    if updates.phase == .updating { ProgressView().progressViewStyle(.circular).controlSize(.small) }
                    else { Image(systemName: updates.phase == .failed ? "exclamationmark.circle.fill" : (updates.phase == .ready ? "checkmark.circle.fill" : "arrow.down.circle"))
                        .foregroundStyle(updates.phase == .failed ? Color.red : Color.accentColor) }
                }.frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status).font(.headline)
                    if !updates.command.isEmpty { Text(updates.command).font(.system(.caption, design: .monospaced)).textSelection(.enabled).foregroundStyle(.secondary) }
                    if updates.phase == .updating { Text("Sestavování může chvíli probíhat bez nového výstupu.").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
                if let start = updates.startedAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(updateDuration(from: start, to: updates.finishedAt ?? context.date)).monospacedDigit()
                            if updates.phase == .updating, let output = updates.lastOutputAt {
                                Text(String(format: tr("Bez nového výstupu: %@"), updateDuration(from: output, to: context.date)))
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }.font(.caption)
                }
            }.padding(12).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            VStack(spacing: 6) {
                HStack {
                    Text("Výpis aktualizace").font(.caption.bold())
                    Spacer()
                    Toggle("Sledovat nový výstup", isOn: $follow).toggleStyle(.checkbox)
                        .help("Při čtení staršího výpisu se sledování pozastaví. Zaškrtnutím přejdete na konec.")
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(updates.log, forType: .string) } label: {
                        Label("Kopírovat výpis", systemImage: "doc.on.doc")
                    }.disabled(updates.log.isEmpty)
                }.font(.caption).controlSize(.small)
                UpdateLogView(text: updates.log, follow: $follow)
                    .frame(minHeight: 240, maxHeight: .infinity)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }.frame(maxHeight: .infinity)
            HStack {
                HomebrewPackageOffer(packages: packages).disabled(updates.phase == .updating)
                Spacer()
                if updates.phase == .ready {
                    Button("Restartovat a obnovit spojení") { updates.restart() }.disabled(updates.isBusy).buttonStyle(.borderedProminent)
                } else {
                    Button("Aktualizovat přes Homebrew") { follow = true; updates.start() }.disabled(updates.isBusy).buttonStyle(.borderedProminent)
                }
            }.controlSize(.small)
            Text("Běžící programy a neuložené úpravy se při restartu neobnoví. SSH se připojí znovu.").font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(minWidth: 640, minHeight: 560)
    }
}
