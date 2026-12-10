import SwiftUI

struct ApplicationAppearanceSettings: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Application appearance").font(.headline)
                Picker("Application theme", selection: $store.applicationThemeID) {
                    Text("Follow terminal profile").tag("")
                    ForEach(store.themes) { theme in Text(theme.name).tag(theme.id) }
                }.help("Choose colors for the toolbar, sidebar and application controls independently of the terminal.")
                Text("For example: Nord application with a Homebrew terminal.")
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ApplicationAppearancePreview(theme: store.applicationTheme)
                .frame(width: 230, height: 90).accessibilityLabel("Application appearance preview")
        }
    }
}

struct ApplicationAppearancePreview: View {
    let theme: TerminalTheme
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "sidebar.left")
                Text("TERMICH").font(.system(size: 10, weight: .semibold)).tracking(2)
                Spacer()
                Image(systemName: "gearshape")
            }.font(.system(size: 11)).foregroundStyle(theme.accentColor).padding(10)
                .background(theme.sidebarColor)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 7) {
                    RoundedRectangle(cornerRadius: 2).fill(theme.accentColor.opacity(0.4)).frame(height: 7)
                    RoundedRectangle(cornerRadius: 2).fill(theme.foregroundColor.opacity(0.25)).frame(height: 7)
                }.padding(10).frame(width: 85).frame(maxHeight: .infinity).background(theme.sidebarColor)
                Spacer()
                Text("Preview").font(.caption).foregroundStyle(theme.foregroundColor)
                Spacer()
            }
        }.background(theme.backgroundColor).clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(theme.foregroundColor.opacity(0.15)))
    }
}
