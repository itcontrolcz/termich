import Foundation
import SwiftUI

func tr(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: key, table: nil) }
func paneLabel(_ count: Int) -> String { String(format: tr(count == 1 ? "%d panel" : "%d panely"), count) }

struct GeneralSettings: View {
    @ObservedObject var store: Store
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            Text("Jazyk aplikace").font(.headline)
            Picker("Jazyk", selection: $store.languageChoice) {
                Text("Podle systému").tag("")
                Text(verbatim: "Čeština").tag("cs")
                Text(verbatim: "English").tag("en")
            }.help("Změnit jazyk rozhraní aplikace.")
            Text("Změna jazyka se projeví po restartu aplikace.").foregroundStyle(.secondary)
            Text("Popisky ovládání zobrazíš podržením ukazatele nad tlačítkem nebo polem.")
                .font(.callout).foregroundStyle(.secondary)
            SidebarSettings()
            CommandHistorySettings(history: store.commandHistory)
            UpdateSettings()
            if AppUpdates.shared.homebrew != nil { LocalSigningSettings() }
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
