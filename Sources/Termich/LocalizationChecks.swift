import Foundation

func checkLocalization(in directory: URL, check: (Bool, String) -> Void) {
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let roots = [Bundle.main.resourceURL, cwd.appendingPathComponent("Resources"), cwd.appendingPathComponent("outputs/Termich/Resources")].compactMap { $0 }
    guard let root = roots.first(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent("en.lproj/Localizable.strings").path) }) else {
        check(false, "Localization resources exist"); return
    }
    do {
        func catalogue(_ code: String) throws -> [String: String] {
            let url = root.appendingPathComponent(code + ".lproj/Localizable.strings")
            return try PropertyListSerialization.propertyList(from: Data(contentsOf: url), options: [], format: nil) as? [String: String] ?? [:]
        }
        let cs = try catalogue("cs"), en = try catalogue("en")
        check(cs.count >= 100 && Set(cs.keys) == Set(en.keys) && en.values.allSatisfy { !$0.isEmpty }, "Czech and English catalogues have matching complete entries")
        let pattern = "%[0-9$]*[@dif]"
        func placeholders(_ text: String) -> [String] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
            return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
        }
        check(cs.allSatisfy { key, value in placeholders(value) == placeholders(en[key] ?? "") }, "Localized format placeholders match")
        let english = Bundle(url: root.appendingPathComponent("en.lproj"))!
        let czech = Bundle(url: root.appendingPathComponent("cs.lproj"))!
        check(english.localizedString(forKey: "Nastavení", value: nil, table: nil) == "Settings" && czech.localizedString(forKey: "Nastavení", value: nil, table: nil) == "Nastavení", "Both bundled localization tables resolve correctly")
        let suite = "GreenTermLanguageChecks." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = Store(historyLocation: directory.appendingPathComponent("language-history.json"), startInitial: false, preferences: preferences)
        store.languageChoice = "en"
        check(preferences.stringArray(forKey: "AppleLanguages") == ["en"] && preferences.string(forKey: "appLanguage") == "en", "Language choice persists for the next launch")
        store.languageChoice = ""
        check(preferences.persistentDomain(forName: suite)?["AppleLanguages"] == nil, "System language selection removes application override")
    } catch { check(false, "Localization check: \(error)") }
}

func runLocalizationSmokeCheck() -> Never {
    let args = CommandLine.arguments
    guard let index = args.firstIndex(of: "--localization-check"), index + 1 < args.count else { exit(2) }
    let language = args[index + 1]
    let expected = language == "en" ? "Settings" : "Nastavení"
    let success = Bundle.main.preferredLocalizations.first == language && tr("Nastavení") == expected
    print("\(success ? "PASS" : "FAIL") packaged language \(language): \(Bundle.main.preferredLocalizations), \(tr("Nastavení"))")
    exit(success ? 0 : 1)
}
