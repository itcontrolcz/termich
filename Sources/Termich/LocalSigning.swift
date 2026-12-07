import AppKit
import SwiftUI

final class LocalSigning: ObservableObject {
    static let shared = LocalSigning()
    @Published private(set) var configured = false
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    private var running: Process?
    init() { refresh() }
    func refresh() {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Termich/local-signing.plist")
        guard let data = try? Data(contentsOf: url),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identity = info["IdentitySHA1"] as? String else { configured = false; return }
        configured = identity.utf8.count == 40 && identity.range(of: "^[0-9A-Fa-f]{40}$", options: .regularExpression) != nil
    }
    func confirmSetup() {
        guard !busy, !configured else { return }
        let alert = NSAlert()
        alert.messageText = tr("Vytvořit stálý lokální podpis?")
        alert.informativeText = tr("V Klíčence vznikne soukromý podpisový klíč pro budoucí Homebrew sestavení Termichu. Přístup k němu získá nástroj codesign. Klíč se nikam neodesílá a systémové certifikační autority se nemění. Při prvním přechodu může macOS požádat o přístup ke složkám ještě jednou.")
        alert.addButton(withTitle: tr("Vytvořit")); alert.addButton(withTitle: tr("Zrušit"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let script = Bundle.main.resourceURL?.appendingPathComponent("setup-local-signing.command") else { return }
        busy = true; error = nil
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh"); process.arguments = [script.path]
        process.standardInput = FileHandle.nullDevice
        // The helper never logs private material; avoid retaining bootstrap diagnostics in the app.
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] process in
            DispatchQueue.main.async {
                guard let self else { return }
                self.running = nil; self.busy = false; self.refresh()
                if process.terminationStatus != 0 || !self.configured {
                    self.error = tr("Lokální podpis se nepodařilo nastavit. Zkontrolujte přístup ke Klíčence a zkuste to znovu.")
                }
            }
        }
        running = process
        do { try process.run() }
        catch { running = nil; busy = false; self.error = error.localizedDescription }
    }
}

struct LocalSigningSettings: View {
    @ObservedObject private var signing = LocalSigning.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Stálý lokální podpis").font(.headline)
            Text("Stejný certifikát při dalších Homebrew aktualizacích pomáhá zachovat oprávnění ke složkám. Nejde o notarizaci Apple.")
                .font(.caption).foregroundStyle(.secondary)
            if signing.configured {
                Label("Lokální podpis je nastavený", systemImage: "checkmark.shield")
                Text("Použije se při příští Homebrew instalaci. Běžící aplikace se nemění.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Nastavit lokální podpis…") { signing.confirmSetup() }.disabled(signing.busy)
            }
            if signing.busy { ProgressView("Nastavuji lokální podpis…").controlSize(.small) }
            if let error = signing.error { Text(error).font(.caption).foregroundStyle(.red) }
        }.onAppear { signing.refresh() }
    }
}
