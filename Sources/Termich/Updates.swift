import AppKit
import SwiftUI
import Combine
import Sparkle

final class AppUpdates: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = AppUpdates()
    static var currentBuild: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0" }
    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    @Published private(set) var canCheck = false
    @Published private(set) var automaticChecks = false
    @Published private(set) var available = false
    @Published private(set) var newVersion: String?
    @Published var restoreConnections = UserDefaults.standard.object(forKey: "restoreAfterUpdate") as? Bool ?? true {
        didSet { UserDefaults.standard.set(restoreConnections, forKey: "restoreAfterUpdate") }
    }
    private(set) var installingBuild: String?
    var prepareWorkspace: (() throws -> Void)?
    let homebrew = HomebrewInstallation.detect(Bundle.main.infoDictionary ?? [:])
    private var started = false
    private var controller: SPUStandardUpdaterController?
    private var notesWindow: NSWindow?
    private var availableNotes: String?
    private let preferences: UserDefaults
    private let installedBuild: String
    private var notice: UpdateNotice?
    private var noticeTimer: Timer?
    private var activationObserver: AnyCancellable?
    private var metadataTask: URLSessionDataTask?
    private var metadataGeneration = UUID()
    private var lastMetadataCheck = Date.distantPast
    init(preferences: UserDefaults = .standard, installedBuild: String = AppUpdates.currentBuild) {
        self.preferences = preferences; self.installedBuild = installedBuild
        super.init()
        if let data = preferences.data(forKey: "availableUpdateNotice"),
           let saved = try? JSONDecoder().decode(UpdateNotice.self, from: data), saved.isNewer(than: installedBuild) {
            notice = saved; newVersion = saved.version; availableNotes = saved.notes
        }
    }
    func remember(_ candidate: UpdateNotice) {
        guard candidate.isNewer(than: installedBuild) else { return }
        if let notice, SUStandardVersionComparator.default.compareVersion(candidate.build, toVersion: notice.build) == .orderedAscending { return }
        notice = candidate; newVersion = candidate.version; availableNotes = candidate.notes
        preferences.set(try? JSONEncoder().encode(candidate), forKey: "availableUpdateNotice")
    }
    static let noticeInterval: TimeInterval = 300
    static func noticeRequest(url: URL) -> URLRequest {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        var items = (components.queryItems ?? []).filter { $0.name != "termich-check" }
        items.append(URLQueryItem(name: "termich-check", value: UUID().uuidString))
        components.queryItems = items
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20)
        request.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
        return request
    }
    private func refreshNotice(force: Bool = false, manual: Bool = false) {
        guard automaticChecks || manual, metadataTask == nil,
              force || Date().timeIntervalSince(lastMetadataCheck) >= Self.noticeInterval else { return }
        lastMetadataCheck = Date()
        let token = UUID(); metadataGeneration = token
        if let homebrew {
            // A Homebrew upgrade can be installed on disk while this process is older.
            if let data = try? Data(contentsOf: homebrew.application.appendingPathComponent("Contents/Info.plist")),
               let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
               let version = info["CFBundleShortVersionString"] as? String {
                let local = HomebrewUpdateSource(version: version, reference: String(repeating: "0", count: 40))
                if let ready = local.notice(from: data, systemVersion: systemVersion), ready.isNewer(than: installedBuild) { remember(ready) }
            }
            refreshHomebrewNotice(token: token, manual: manual)
            return
        }
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String, let url = URL(string: raw), url.scheme == "https" else { return }
        fetchMetadata(url, token: token) { [weak self] data in
            guard let self else { return }
            #if arch(arm64)
            let arm64 = true
            #else
            let arm64 = false
            #endif
            guard let data, let latest = UpdateNoticeParser.latest(in: data, systemVersion: self.systemVersion, arm64: arm64) else {
                self.metadataFailure(manual: manual); return
            }
            self.finishMetadata(latest, manual: manual)
        }
    }
    private var systemVersion: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
    }
    private func fetchMetadata(_ url: URL, token: UUID, completion: @escaping (Data?) -> Void) {
        metadataTask = URLSession.shared.dataTask(with: Self.noticeRequest(url: url)) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self, self.metadataGeneration == token else { return }
                self.metadataTask = nil
                guard error == nil, (response as? HTTPURLResponse)?.statusCode == 200,
                      let data, data.count <= 1_000_000 else { completion(nil); return }
                completion(data)
            }
        }
        metadataTask?.resume()
    }
    private func refreshHomebrewNotice(token: UUID, manual: Bool) {
        fetchMetadata(HomebrewUpdateSource.formulaURL, token: token) { [weak self] data in
            guard let self else { return }
            guard let data, let source = HomebrewUpdateSource.parse(data) else { self.metadataFailure(manual: manual); return }
            self.fetchMetadata(source.infoURL, token: token) { [weak self] data in
                guard let self else { return }
                guard let data, let candidate = source.notice(from: data, systemVersion: self.systemVersion) else { self.metadataFailure(manual: manual); return }
                guard candidate.isNewer(than: self.installedBuild) else { self.finishMetadata(candidate, manual: manual); return }
                let language = Bundle.main.preferredLocalizations.first ?? "en"
                self.fetchMetadata(source.notesURL(language: language), token: token) { [weak self] notes in
                    guard let self else { return }
                    let text = notes.flatMap { $0.count <= 100_000 ? String(data: $0, encoding: .utf8) : nil }
                    self.finishMetadata(UpdateNotice(build: candidate.build, version: candidate.version, notes: text), manual: manual)
                }
            }
        }
    }
    private func finishMetadata(_ latest: UpdateNotice, manual: Bool) {
        if latest.isNewer(than: installedBuild) { remember(latest) }
        else if notice?.isNewer(than: installedBuild) != true {
            notice = nil; newVersion = nil; availableNotes = nil
            preferences.removeObject(forKey: "availableUpdateNotice")
        }
        if manual {
            if newVersion != nil { showAvailableNotes() }
            else { let alert = NSAlert(); alert.messageText = tr("Máte aktuální verzi Termichu."); alert.runModal() }
        }
    }
    private func metadataFailure(manual: Bool) {
        if manual {
            if newVersion != nil { showAvailableNotes() }
            else { let alert = NSAlert(); alert.messageText = tr("Kontrola aktualizace selhala."); alert.runModal() }
        }
    }


    static func validConfiguration(_ info: [String: Any]) -> Bool {
        guard let raw = info["SUFeedURL"] as? String, let url = URL(string: raw),
              url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
              let key = info["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32 else { return false }
        return true
    }
    func start() {
        guard !started, Self.validConfiguration(Bundle.main.infoDictionary ?? [:]) else { return }
        started = true
        if notice == nil { preferences.removeObject(forKey: "availableUpdateNotice") }
        if homebrew != nil {
            automaticChecks = preferences.object(forKey: "homebrewAutomaticChecks") as? Bool ?? true
            canCheck = true
        } else {
            let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
            self.controller = controller
            controller.updater.publisher(for: \.canCheckForUpdates).receive(on: RunLoop.main).assign(to: &$canCheck)
            controller.updater.publisher(for: \.automaticallyChecksForUpdates).receive(on: RunLoop.main).assign(to: &$automaticChecks)
            controller.startUpdater()
            automaticChecks = controller.updater.automaticallyChecksForUpdates
        }
        available = true
        // Show bundled/offline notes once for each newly installed build.
        let previous = UserDefaults.standard.string(forKey: "lastLaunchedBuild")
        UserDefaults.standard.set(Self.currentBuild, forKey: "lastLaunchedBuild")
        if previous != Self.currentBuild {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.showCurrentNotes() }
        }
        refreshNotice(force: true)
        noticeTimer = Timer(timeInterval: Self.noticeInterval, repeats: true) { [weak self] _ in self?.refreshNotice() }
        if let noticeTimer { RunLoop.main.add(noticeTimer, forMode: .common) }
        activationObserver = NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification).sink { [weak self] _ in self?.refreshNotice() }
        // Scheduled checks never steal terminal focus; their result appears in the toolbar.
        if let controller, controller.updater.automaticallyChecksForUpdates {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { controller.updater.checkForUpdatesInBackground() }
        }
    }
    func check() {
        if homebrew != nil {
            refreshNotice(force: true, manual: true)
        } else { refreshNotice(force: true); controller?.checkForUpdates(nil) }
    }
    func install() {
        if let homebrew { HomebrewUpdates.shared.present(homebrew) }
        else { check() }
    }
    func showHomebrewPackages() {
        guard let homebrew else { return }
        let packages = HomebrewUpdates.shared.packages
        packages.installation = homebrew
        packages.present()
    }
    func beginHomebrewRestart(build: String) { installingBuild = build }
    func cancelHomebrewRestart() { if homebrew != nil { installingBuild = nil } }
    func scheduleHomebrewRelaunch() throws {
        if homebrew != nil, installingBuild != nil { try HomebrewUpdates.shared.scheduleRelaunch() }
    }
    func setAutomaticChecks(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
        if homebrew != nil { automaticChecks = enabled; preferences.set(enabled, forKey: "homebrewAutomaticChecks") }
        if enabled { refreshNotice(force: true) }
        else { metadataGeneration = UUID(); metadataTask?.cancel(); metadataTask = nil }
    }
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        remember(.init(build: update.versionString, version: update.displayVersionString, notes: update.itemDescription))
    }
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        remember(.init(build: item.versionString, version: item.displayVersionString, notes: item.itemDescription))
    }
    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) { installingBuild = item.versionString }
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        installingBuild = nil
    }
    func standardUserDriverWillFinishUpdateSession() { /* Keep the reminder until a newer build is installed. */ }
    func standardUserDriverShowVersionHistory(for item: SUAppcastItem) {
        showNotes(version: item.displayVersionString, text: item.itemDescription ?? bundledNotes())
    }
    func showAvailableNotes() {
        guard let newVersion else { showCurrentNotes(); return }
        showNotes(version: newVersion, text: availableNotes ?? tr("Novinky se zobrazí v dialogu aktualizace."), update: true)
    }
    func showCurrentNotes() { showNotes(version: Self.currentVersion, text: bundledNotes()) }
    private func bundledNotes() -> String {
        let language = Bundle.main.preferredLocalizations.first == "cs" ? "cs" : "en"
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("ReleaseNotes/" + language + ".md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return tr("Novinky nejsou k dispozici.") }
        return text
    }
    private func showNotes(version: String, text: String, update: Bool = false) {
        let view = ReleaseNotesView(version: version, notes: text, offersUpdate: update)
        if notesWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 500), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 480, height: 320)
            window.center()
            notesWindow = window
        }
        notesWindow?.title = tr("Novinky v Termichu")
        notesWindow?.contentViewController = NSHostingController(rootView: view)
        notesWindow?.makeKeyAndOrderFront(nil)
    }
}
struct ReleaseNotesView: View {
    let version: String
    let notes: String
    let offersUpdate: Bool
    @ObservedObject private var updates = AppUpdates.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Termich " + version).font(.title2.bold())
            ScrollView {
                Text((try? AttributedString(markdown: notes, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(notes))
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                if offersUpdate {
                    Button(updates.homebrew == nil ? tr("Stáhnout a aktualizovat…") : tr("Aktualizovat přes Homebrew")) { updates.install() }.disabled(!updates.canCheck)
                } else { UpdateMenuItem() }
                Spacer()
                Link("Všechna vydání", destination: URL(string: "https://github.com/itcontrolcz/termich/releases")!)
            }
        }.padding(24).frame(minWidth: 430, minHeight: 270)
    }
}
struct UpdateMenuItem: View {
    @ObservedObject private var updates = AppUpdates.shared
    var body: some View {
        Button("Zkontrolovat aktualizace…") { updates.check() }.disabled(!updates.canCheck)
        if updates.homebrew != nil {
            Button("Další aktualizace Homebrew") { updates.showHomebrewPackages() }
        }
        Button("Novinky v Termichu") { updates.showCurrentNotes() }
    }
}
struct UpdateToolbar: View {
    @ObservedObject private var updates = AppUpdates.shared
    var body: some View {
        Menu {
            if let version = updates.newVersion {
                Text(String(format: tr("Dostupná verze %@"), version))
                Button("Zobrazit novinky nové verze") { updates.showAvailableNotes() }
                Button(updates.homebrew == nil ? tr("Stáhnout a aktualizovat…") : tr("Aktualizovat přes Homebrew")) { updates.install() }.disabled(!updates.canCheck)
                Divider()
            }
            UpdateMenuItem()
        } label: {
            if let version = updates.newVersion {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.orange)
                        .overlay(alignment: .topTrailing) { Circle().fill(Color.red).frame(width: 6, height: 6).offset(x: 2, y: -2) }
                    Text(version).foregroundStyle(Color.primary)
                }.font(.system(size: 12, weight: .bold)).padding(.horizontal, 9).padding(.vertical, 6)
                    .background(Color.orange.opacity(0.18), in: Capsule())
                    .overlay(Capsule().stroke(Color.orange.opacity(0.65), lineWidth: 1))
            } else { Image(systemName: "arrow.down.circle") }
        }.help("Aktualizace aplikace a přehled novinek")
            .accessibilityLabel(Text("Aktualizace"))
    }
}
struct UpdateSettings: View {
    @ObservedObject private var updates = AppUpdates.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            Text("Aktualizace").font(.headline)
            Text(updates.homebrew == nil ? tr("Instalace ze ZIPu · bez notarizace Apple") : tr("Instalace a aktualizace přes Homebrew"))
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Automaticky kontrolovat nové verze", isOn: Binding(get: { updates.automaticChecks }, set: updates.setAutomaticChecks))
                .disabled(!updates.available)
            Text("Nové verze se kontrolují při spuštění, při návratu do aplikace a každých pět minut.").font(.caption).foregroundStyle(.secondary)
            Toggle("Po aktualizaci obnovit spojení a rozložení", isOn: $updates.restoreConnections)
            UpdateMenuItem()
            if updates.homebrew != nil {
                Button("Další aktualizace Homebrew") { updates.showHomebrewPackages() }
            }
            Text("SSH se znovu připojí; běžící programy a neuložené úpravy se neobnoví. Před restartem dokončete práci.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
