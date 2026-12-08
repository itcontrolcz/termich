import AppKit
import SwiftUI

private final class UpdateLogFixture: ObservableObject {
    @Published var text = (1...200).map { "BUILD_LINE_\($0)" }.joined(separator: "\n")
    @Published var follow = true
}
private struct UpdateLogFixtureView: View {
    @ObservedObject var fixture: UpdateLogFixture
    var body: some View { UpdateLogView(text: fixture.text, follow: $fixture.follow) }
}
func checkUpdateLog(check: (Bool, String) -> Void) {
    let fixture = UpdateLogFixture()
    let host = NSHostingView(rootView: UpdateLogFixtureView(fixture: fixture))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 300), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { window.contentView = nil; window.close() }
    func pump() { host.layoutSubtreeIfNeeded(); RunLoop.current.run(until: Date().addingTimeInterval(0.06)); host.layoutSubtreeIfNeeded() }
    func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let result = view as? T { return result }
        return view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }
    pump()
    guard let editor = find(NSTextView.self, in: host), let scroll = editor.enclosingScrollView else {
        check(false, "Update output installs a native selectable log view"); return
    }
    check(editor.isSelectable && !editor.isEditable && editor.string.contains("BUILD_LINE_200") && scroll.bounds.height >= 250,
          "Update output uses a large selectable viewport with native scrolling")
    check(UpdateLogView.atEnd(scroll), "Update output initially follows the newest log line")
    fixture.follow = false
    editor.scrollRangeToVisible(NSRange(location: 0, length: 0))
    editor.setSelectedRange(NSRange(location: 0, length: 12))
    pump()
    let before = scroll.contentView.bounds.origin
    fixture.text += "\nNEW_BUILD_OUTPUT"
    pump()
    check(editor.selectedRange() == NSRange(location: 0, length: 12) && scroll.contentView.bounds.origin == before && editor.string.hasSuffix("NEW_BUILD_OUTPUT"),
          "Appending update output preserves a user's text selection and position while reading earlier lines")
    editor.setSelectedRange(NSRange(location: 0, length: 0))
    editor.scrollRangeToVisible((editor.string as NSString).range(of: "BUILD_LINE_100"))
    pump()
    let readingPosition = scroll.contentView.bounds.origin
    fixture.text += "\nSTILL_BUILDING"
    pump()
    check(scroll.contentView.bounds.origin == readingPosition, "New output does not move a user reading the middle of the build log")
    fixture.follow = true
    pump()
    check(UpdateLogView.atEnd(scroll), "Re-enabling log following jumps to the end even without new output")
    fixture.text = "short output"
    pump()
    check(editor.string == "short output" && editor.selectedRange().location <= editor.string.utf16.count,
          "A fresh update replaces old output without leaving invalid selections")
    let samples: [(String, HomebrewUpdateActivity)] = [
        ("==> Fetching downloads for: termich", .downloading),
        ("==> swift build --configuration release", .building),
        ("Building for production...", .building),
        ("==> codesign --force", .installing)]
    check(samples.allSatisfy { HomebrewUpdateActivity.reported(by: $0.0) == $0.1 } && HomebrewUpdateActivity.reported(by: "Warning: unrelated tap") == nil,
          "Update status reflects actual Homebrew output and ignores unrelated warnings")
    check(updateDuration(from: Date(timeIntervalSince1970: 0), to: Date(timeIntervalSince1970: 3661)) == "1:01:01",
          "Update duration remains readable during long builds")
}
