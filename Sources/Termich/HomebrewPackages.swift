import AppKit
import SwiftUI

struct HomebrewPackage: Identifiable {
    enum Kind: String { case formula, cask }
    let name: String
    let installed: String
    let available: String
    let kind: Kind
    let pinned: Bool
    var id: String { kind.rawValue + ":" + name }
    static func parse(_ data: Data) throws -> [HomebrewPackage] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formulae = json["formulae"] as? [[String: Any]], let casks = json["casks"] as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
        var seen = Set<String>(), result: [HomebrewPackage] = []
        for (kind, rows) in [(Kind.formula, formulae), (Kind.cask, casks)] {
            for row in rows {
                guard let name = ((row["full_name"] as? String) ?? (row["full_token"] as? String) ?? (row["token"] as? String) ?? (row["name"] as? String)),
                      name.range(of: #"^[A-Za-z0-9][A-Za-z0-9@+_.-]*(?:/[A-Za-z0-9][A-Za-z0-9@+_.-]*){0,2}$"#, options: .regularExpression) != nil,
                      let version = row["current_version"] as? String else { continue }
                if name.split(separator: "/").last == "termich" { continue }
                let package = HomebrewPackage(name: name, installed: (row["installed_versions"] as? [String] ?? []).joined(separator: ", "), available: version, kind: kind, pinned: row["pinned"] as? Bool ?? false)
                if seen.insert(package.id).inserted { result.append(package) }
            }
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

private final class BrewPackageOutput {
    private let lock = NSLock()
    private var bytes = Data()
    private var exceeded = false
    func append(_ data: Data) {
        lock.lock(); defer { lock.unlock() }
        if bytes.count + data.count <= 4 * 1024 * 1024 { bytes.append(data) } else { exceeded = true }
    }
    func value() -> Data? {
        lock.lock(); defer { lock.unlock() }
        return exceeded ? nil : bytes
    }
}

final class HomebrewPackages: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var packages: [HomebrewPackage] = []
    @Published var selected = Set<String>()
    @Published private(set) var log = ""
    @Published private(set) var error: String?
    var mayStart: () -> Bool = { true }
    var installation: HomebrewInstallation?
    private var running: Process?
    private var window: NSWindow?
    init(installation: HomebrewInstallation? = nil) { self.installation = installation }
    func present() {
        guard installation != nil else { return }
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 600), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.center()
            window.contentViewController = NSHostingController(rootView: HomebrewPackagesView(packages: self))
            self.window = window
        }
        window?.title = tr("Další aktualizace Homebrew")
        window?.makeKeyAndOrderFront(nil)
        if packages.isEmpty && !busy { refresh(refreshMetadata: true) }
    }
    func refresh(refreshMetadata: Bool) {
        guard !busy, mayStart(), installation != nil else { return }
        busy = true; error = nil
        if refreshMetadata {
            run(["update"]) { [weak self] success, _ in
                guard let self else { return }
                if success { self.readOutdated() } else { self.busy = false }
            }
        } else { readOutdated() }
    }
    private func readOutdated() {
        run(["outdated", "--json=v2"], json: true) { [weak self] success, data in
            guard let self else { return }
            self.busy = false
            guard success, let data else { return }
            do {
                self.packages = try HomebrewPackage.parse(data)
                self.selected.formIntersection(Set(self.packages.filter { !$0.pinned }.map(\.id)))
            } catch { self.error = tr("Seznam aktualizací nelze načíst.") }
        }
    }
    func upgradeSelected() {
        guard !busy, mayStart() else { return }
        let chosen = packages.filter { selected.contains($0.id) && !$0.pinned }
        let formulae = chosen.filter { $0.kind == .formula }.map(\.name)
        let casks = chosen.filter { $0.kind == .cask }.map(\.name)
        guard !chosen.isEmpty else { return }
        busy = true; error = nil; log = ""
        let batches = [("--formula", formulae), ("--cask", casks)].filter { !$0.1.isEmpty }
        upgrade(batches, index: 0)
    }
    private func upgrade(_ batches: [(String, [String])], index: Int) {
        guard index < batches.count else { selected = []; readOutdated(); return }
        let (kind, names) = batches[index]
        run(["upgrade", kind] + names) { [weak self] success, _ in
            guard let self else { return }
            if success { self.upgrade(batches, index: index + 1) }
            else { self.busy = false }
        }
    }
    private func append(_ text: String) { log = String((log + text).suffix(64_000)) }
    private func run(_ arguments: [String], json: Bool = false, completion: @escaping (Bool, Data?) -> Void) {
        guard let installation else { busy = false; return }
        let process = Process(), stdout = Pipe(), stderr = Pipe()
        let group = DispatchGroup(), captured = BrewPackageOutput()
        process.executableURL = installation.executable; process.arguments = arguments
        process.environment = installation.environment
        process.standardOutput = stdout; process.standardError = stderr; process.standardInput = FileHandle.nullDevice
        append("$ brew " + arguments.joined(separator: " ") + "\n")
        group.enter(); group.enter()
        process.terminationHandler = { [weak self] process in
            group.notify(queue: .main) {
                guard let self else { return }
                self.running = nil
                let success = process.terminationStatus == 0
                if !success { self.error = tr("Operace Homebrew selhala. Podrobnosti jsou v protokolu.") }
                let data = captured.value()
                if json && data == nil { self.error = tr("Seznam aktualizací je příliš velký.") }
                completion(success && (!json || data != nil), data)
            }
        }
        running = process
        do {
            try process.run()
            for (handle, isJSON) in [(stdout.fileHandleForReading, json), (stderr.fileHandleForReading, false)] {
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    defer { try? handle.close(); group.leave() }
                    while let data = try? handle.read(upToCount: 8192), !data.isEmpty {
                        if isJSON { captured.append(data) }
                        else {
                            let text = String(decoding: data, as: UTF8.self)
                            DispatchQueue.main.async { self?.append(text) }
                        }
                    }
                }
            }
        } catch { running = nil; self.error = error.localizedDescription; completion(false, nil) }
    }
}

struct HomebrewPackageOffer: View {
    @ObservedObject var packages: HomebrewPackages
    var body: some View {
        Button {
            packages.present()
        } label: {
            HStack {
                Text("Další aktualizace Homebrew")
                if !packages.packages.isEmpty { Text("(\(packages.packages.count))") }
            }
        }.disabled(packages.busy)
    }
}

struct HomebrewPackagesView: View {
    @ObservedObject var packages: HomebrewPackages
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Další aktualizace Homebrew").font(.title2.bold())
            Text("Vyberte balíčky k aktualizaci. Homebrew může aktualizovat i jejich závislosti; některé aplikace mohou vyžadovat potvrzení správce.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Vybrat vše") { packages.selected = Set(packages.packages.filter { !$0.pinned }.map(\.id)) }
                Button("Zrušit výběr") { packages.selected = [] }
                Spacer()
                Button("Obnovit seznam") { packages.refresh(refreshMetadata: true) }
            }.disabled(packages.busy)
            List(packages.packages) { package in
                Toggle(isOn: Binding(get: { packages.selected.contains(package.id) }, set: { if $0 { packages.selected.insert(package.id) } else { packages.selected.remove(package.id) } })) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(package.name).font(.system(.body, design: .monospaced))
                            Text(package.installed + " → " + package.available).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if package.pinned { Text("Připnuto").font(.caption) }
                    }
                }.disabled(package.pinned || packages.busy)
            }
            if packages.busy { ProgressView("Probíhá operace Homebrew…") }
            if let error = packages.error { Text(error).foregroundStyle(.red) }
            ScrollView { Text(packages.log).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 110)
            HStack {
                Text(String(format: tr("%d balíčků"), packages.packages.count)).font(.caption)
                Spacer()
                Button("Aktualizovat vybrané") { packages.upgradeSelected() }.disabled(packages.busy || packages.selected.isEmpty)
            }
        }.padding(24).frame(minWidth: 650, minHeight: 450)
    }
}
