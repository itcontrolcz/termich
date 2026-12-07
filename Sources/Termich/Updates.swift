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
    private var controller: SPUStandardUpdaterController?
    private var notesWindow: NSWindow?
    private var availableNotes: String?

    static func validConfiguration(_ info: [String: Any]) -> Bool {
        guard let raw = info["SUFeedURL"] as? String, let url = URL(string: raw),
              url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
              let key = info["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32 else { return false }
        return true
    }
    func start() {
        guard controller == nil, Self.validConfiguration(Bundle.main.infoDictionary ?? [:]) else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).receive(on: RunLoop.main).assign(to: &$canCheck)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates).receive(on: RunLoop.main).assign(to: &$automaticChecks)
        controller.startUpdater()
        available = true
        // Show bundled/offline notes once for each newly installed build.
        let previous = UserDefaults.standard.string(forKey: "lastLaunchedBuild")
        UserDefaults.standard.set(Self.currentBuild, forKey: "lastLaunchedBuild")
        if previous != Self.currentBuild {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.showCurrentNotes() }
        }
        // Scheduled checks never steal terminal focus; their result appears in the toolbar.
        if controller.updater.automaticallyChecksForUpdates {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { controller.updater.checkForUpdatesInBackground() }
        }
    }
    func check() { controller?.checkForUpdates(nil) }
    func setAutomaticChecks(_ enabled: Bool) { controller?.updater.automaticallyChecksForUpdates = enabled }
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        newVersion = update.displayVersionString
        availableNotes = update.itemDescription
    }
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        newVersion = item.displayVersionString
        availableNotes = item.itemDescription
    }
    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) { installingBuild = item.versionString }
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        installingBuild = nil
    }
    func standardUserDriverWillFinishUpdateSession() { newVersion = nil; availableNotes = nil }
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
                    Button("Stáhnout a aktualizovat…") { updates.check() }.disabled(!updates.canCheck)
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
                Button("Stáhnout a aktualizovat…") { updates.check() }.disabled(!updates.canCheck)
                Divider()
            }
            UpdateMenuItem()
        } label: {
            if let version = updates.newVersion {
                Label(version, systemImage: "arrow.down.circle.fill").font(.system(size: 12, weight: .semibold))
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
            Toggle("Automaticky kontrolovat nové verze", isOn: Binding(get: { updates.automaticChecks }, set: updates.setAutomaticChecks))
                .disabled(!updates.available)
            Toggle("Po aktualizaci obnovit spojení a rozložení", isOn: $updates.restoreConnections)
            UpdateMenuItem()
            Text("SSH se znovu připojí; běžící programy a neuložené úpravy se neobnoví. Před restartem dokončete práci.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
