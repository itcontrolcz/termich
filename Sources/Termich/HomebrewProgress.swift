import Foundation

enum HomebrewUpdateStage: Int, CaseIterable {
    case metadata, upgrade, verify
    var title: String {
        switch self {
        case .metadata: return tr("Seznam balíčků")
        case .upgrade: return tr("Sestavení a instalace")
        case .verify: return tr("Ověření aplikace")
        }
    }
}

enum HomebrewUpdateActivity: Equatable {
    case metadata, preparing, downloading, building, installing, verifying
    var title: String {
        switch self {
        case .metadata: return tr("Obnovuji seznam balíčků…")
        case .preparing: return tr("Připravuji aktualizaci Termichu…")
        case .downloading: return tr("Stahuji aplikaci a závislosti…")
        case .building: return tr("Sestavuji aplikaci a závislosti…")
        case .installing: return tr("Instaluji a podepisuji aplikaci…")
        case .verifying: return tr("Ověřuji novou aplikaci…")
        }
    }
    static func reported(by line: String) -> Self? {
        let value = line.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if value.contains("swift build") || value.hasPrefix("building for ") || value.hasPrefix("==> make") || value.hasPrefix("==> cmake") || value.hasPrefix("==> cargo build") { return .building }
        if value.contains("codesign") || value.contains("post_install") || value.hasPrefix("==> installing") || value.hasPrefix("==> pouring") || value.hasPrefix("==> linking") || value.hasPrefix("==> summary") { return .installing }
        if value.hasPrefix("==> fetching") || value.hasPrefix("==> downloading") || value.hasPrefix("downloading ") { return .downloading }
        return nil
    }
}

func updateDuration(from start: Date, to end: Date) -> String {
    let seconds = Int(max(0, end.timeIntervalSince(start)))
    if seconds >= 3600 { return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}
