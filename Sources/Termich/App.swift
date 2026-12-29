import SwiftUI
import AppKit
@_spi(TermichInput) import SwiftTerm


struct Connection: Identifiable, Codable, Hashable {
    var id: String { kind + ":" + target }
    let kind: String
    let target: String
    var label: String { kind == "ssh" ? target : URL(fileURLWithPath: target).lastPathComponent }
    var detail: String { kind == "ssh" ? "SSH · \(target)" : tr("Místní shell") + " · " + target }
}

final class TerminalSurface: LocalProcessTerminalView {
    lazy var completion = TerminalCompletion(terminal: self)
    lazy var historySearch = TerminalHistorySearch(terminal: self)
    lazy var shellHistoryBridge = ShellHistoryBridge(terminal: self)
    var onPromptObserved: ((String) -> Void)?
    var onOutputSettled: (() -> Void)?
    private var promptObservationPending = false
    private func observePromptAfterOutput() {
        guard onPromptObserved != nil || onOutputSettled != nil, !promptObservationPending else { return }
        promptObservationPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self else { return }
            self.promptObservationPending = false
            self.onOutputSettled?()
            if let line = self.getTerminal().inputLineAtCursor() { self.onPromptObserved?(line) }
        }
    }
    var onFocus: (() -> Void)?
    var onCommandSubmitted: ((String) -> Void)?
    var onEndedInterrupt: (() -> Bool)?
    var onScrollRequest: ((ScrollRequest) -> Void)?
    var inputSink: ((ArraySlice<UInt8>) -> Void)?
    var comparisonDidChange: (() -> Void)?
    var highlightingPaused = false
    var outputTimingProbe: ((Int, Double) -> Void)?
    var renderTimingProbe: ((Double) -> Void)?
    override func dataReceived(slice: ArraySlice<UInt8>) {
        defer { completion.outputChanged(); observePromptAfterOutput(); selectionOutputReceived(); comparisonDidChange?() }
        guard let probe = outputTimingProbe else { super.dataReceived(slice: slice); return }
        let start = ProcessInfo.processInfo.systemUptime
        super.dataReceived(slice: slice)
        probe(slice.count, ProcessInfo.processInfo.systemUptime - start)
    }
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        comparisonDidChange?()
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let probe = renderTimingProbe else { super.draw(dirtyRect); return }
        let start = ProcessInfo.processInfo.systemUptime
        super.draw(dirtyRect)
        probe(ProcessInfo.processInfo.systemUptime - start)
    }
    private var highlighter: OutputHighlighter?
    func configureHighlighting(_ theme: TerminalTheme) {
        if let highlighter { highlighter.configure(theme) } else { highlighter = OutputHighlighter(theme: theme) }
        outputHighlights = { [weak self] text in
            guard let self, !self.highlightingPaused else { return [] }
            return self.highlighter?.spans(in: text).map { ($0.range, themeNSColor($0.color)) } ?? []
        }
        needsDisplay = true
    }
    lazy var wheelScrolling = WheelScrolling { [weak self] request in
        guard let self else { return }
        if let onScrollRequest = self.onScrollRequest { onScrollRequest(request) }
        else { self.performScroll(request) }
    }
    override func send(source: SwiftTerm.TerminalView, data: ArraySlice<UInt8>) {
        if let inputSink { inputSink(data) } else { super.send(source: source, data: data) }
    }
    override func scrollWheel(with event: NSEvent) {
        completion.dismiss()
        cancelSelectionScrolling()
        let point = convert(event.locationInWindow, from: nil)
        wheelScrolling.receive(delta: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas,
            phase: event.phase, momentum: event.momentumPhase, application: applicationHandlesScroll, pageNavigation: needsPageScrolling,
            lineHeight: max(10, font.pointSize * 1.2), rows: getTerminal().rows,
            x: min(max(Double(point.x / max(bounds.width, 1)), 0), 0.999),
            y: min(max(1 - Double(point.y / max(bounds.height, 1)), 0), 0.999))
    }
    override func resignFirstResponder() -> Bool {
        wheelScrolling.cancel()
        return super.resignFirstResponder()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        userScrollbarInteraction = { [weak self] in
            self?.wheelScrolling.cancel()
            self?.cancelSelectionScrolling()
        }
        if window == nil { wheelScrolling.cancel() }
    }
    private func clipboardShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c": copy(self)
        case "v": paste(self)
        case "a": selectAll(self)
        default: return false
        }
        return true
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self { wheelScrolling.cancel(); cancelSelectionScrolling() }
        if window?.firstResponder === self, clipboardShortcut(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
    override func copy(_ sender: Any) {
        guard let text = getSelection(), !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
    override func alternateSelectionNavigation() -> AlternateSelectionNavigation? {
        let t = getTerminal()
        guard t.isCurrentBufferAlternate, t.rows > 5,
              let footer = t.getLine(row: t.rows - 1)?.translateToString(trimRight: true),
              footer.range(of: #"1\s*Help.*10\s*Quit"#, options: .regularExpression) != nil else { return nil }
        if footer.range(of: #"3\s*Mark"#, options: .regularExpression) != nil { return .mcEditor }
        if footer.range(of: #"3\s*Quit"#, options: .regularExpression) != nil { return .mcViewer }
        return nil
    }
    override func paste(_ sender: Any) {
        completion.dismiss()
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        send(txt: getTerminal().bracketedPasteMode ? "\u{1b}[200~" + text + "\u{1b}[201~" : text)
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        wheelScrolling.cancel()
        cancelSelectionScrolling()
        onFocus?()
        window?.makeFirstResponder(self)
        let menu = NSMenu()
        for (title, action) in [(tr("Kopírovat"), #selector(copy(_:))), (tr("Vložit"), #selector(paste(_:))), (tr("Vybrat vše"), #selector(selectAll(_:)))] {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
        }
        return menu
    }
    var optionMetaMode: OptionMetaMode = .none
    override func keyDown(with event: NSEvent) {
        wheelScrolling.cancel()
        cancelSelectionScrolling()
        if clipboardShortcut(event) { return }
        if event.modifierFlags.contains(.command) { return }
        if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .control,
           event.charactersIgnoringModifiers?.lowercased() == "r" || event.characters == "\u{12}",
           historySearch.handleControlR() { return }
        if completion.handle(event) { return }
        completion.inputWillChange(event)
        if event.modifierFlags.intersection([.command, .control, .option]) == .control,
           event.charactersIgnoringModifiers?.lowercased() == "c" || event.characters == "\u{3}" {
            if onEndedInterrupt?() == true { return }
            // Submit ETX before any caret reveal, screen drawing or text services.
            send(source: self, data: [UInt8(3)][...])
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.getTerminal().isCurrentBufferAlternate else { return }
                self.scroll(toPosition: 1)
            }
            return
        }
        optionAsMetaKey = optionMetaMode.matches(event.modifierFlags)
        if event.modifierFlags.intersection([.command, .control, .option, .shift]) == .option {
            let arrow = event.charactersIgnoringModifiers?.unicodeScalars.first?.value
            if arrow == 0xF702 || (arrow == nil && event.keyCode == 123) { send(txt: "\u{1b}b"); return }
            if arrow == 0xF703 || (arrow == nil && event.keyCode == 124) { send(txt: "\u{1b}f"); return }
        }
        if let sequence = TerminalKeys.sequence(event, applicationCursor: getTerminal().applicationCursor) {
            send(txt: sequence)
            return
        }
        // Printable characters produced by the keyboard layout take precedence
        // over Control translation for combinations such as Czech Option+Control.
        if !optionAsMetaKey, event.modifierFlags.contains([.option, .control]), let text = event.characters,
           !text.isEmpty, text.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value < 0xF700 }) {
            send(txt: text)
            return
        }
        let navigationCharacter = event.charactersIgnoringModifiers?.unicodeScalars.first?.value
        let isHome = event.keyCode == 115 || navigationCharacter == 0xF729
        let isEnd = event.keyCode == 119 || navigationCharacter == 0xF72B
        if (isHome || isEnd) && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
            let request = ScrollRequest(amount: isHome ? -1 : 1, boundary: isHome ? .top : .bottom)
            if let onScrollRequest { onScrollRequest(request) } else { performScroll(request) }
            return
        }
        if (event.keyCode == 116 || event.keyCode == 121) && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
            let request = ScrollRequest(amount: event.keyCode == 116 ? -1 : 1, page: true)
            if let onScrollRequest { onScrollRequest(request) } else { performScroll(request) }
            return
        }
        if (event.keyCode == 36 || event.keyCode == 76), !applicationHandlesScroll,
           let onCommandSubmitted {
            let row = getTerminal().historyCursorRow
            let simplePrompt = getTerminal().inputLineAtCursor().flatMap { TerminalCompletion.draft($0, allowEmpty: true, allowSimplePrompt: true) } != nil
            observeSubmittedLine(row: row, attempt: 0, simplePrompt: simplePrompt, record: onCommandSubmitted)
        }
        super.keyDown(with: event)
    }
    private func observeSubmittedLine(row: Int, attempt: Int, simplePrompt: Bool, record: @escaping (String) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            if let line = self.getTerminal().submittedHistoryLine(at: row) {
                if let command = CommandHistory.command(in: line, allowSimplePrompt: simplePrompt) { record(command) }
            } else if attempt < 59 {
                self.observeSubmittedLine(row: row, attempt: attempt + 1, simplePrompt: simplePrompt, record: record)
            }
        }
    }
    override func mouseDown(with event: NSEvent) {
        completion.dismiss()
        wheelScrolling.cancel()
        onFocus?()
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }
}

final class Session: NSObject, ObservableObject, Identifiable, LocalProcessTerminalViewDelegate {
    let id = UUID()
    let connection: Connection
    let terminal = TerminalSurface(frame: NSRect(x: 0, y: 0, width: 900, height: 650))
    @Published var title: String { didSet { context.updateTitle(title) } }
    @Published var context = SessionContext()
    @Published var ended = false
    @Published var exitCode: Int32? = nil
    var failed: Bool { ended && exitCode != 0 }
    var onReconnect: (() -> Void)?
    var started = false
    var workingDirectory: String?
    var promptStyle = "system"
    var onTermination: (() -> Void)?
    private(set) var foregroundSSH: SSHConnectionContext?
    private var foregroundJob: String?
    private var localContext: SessionContext?
    private var initialShellHistory = false
    var onConnectionContextChanged: ((Connection) -> Void)?
    var effectiveConnection: Connection { foregroundSSH?.connection ?? connection }
    func refreshForegroundSSH() {
        guard connection.kind == "shell", let job = ForegroundSSH.job(fd: terminal.localProcessDescriptor) else { return }
        let key = "\(job.pid):\(job.path)"
        guard foregroundJob != key else { return }
        let invocation: SSHConnectionContext?
        if URL(fileURLWithPath: job.path).lastPathComponent == "ssh" {
            guard let arguments = ForegroundSSH.arguments(pid: job.pid) else { return }
            invocation = SSHConnectionContext.parse(arguments)
        } else { invocation = nil }
        foregroundJob = key
        guard invocation != foregroundSSH else { return }
        if let invocation {
            if foregroundSSH == nil { localContext = context }
            foregroundSSH = invocation
            context.updateForegroundSSH(invocation.target)
        } else {
            foregroundSSH = nil
            if let localContext { context = localContext }
            localContext = nil
        }
        terminal.shellHistoryBridge.invalidate()
        terminal.completion.shellHistory = []
        terminal.historySearch.clearShellHistory()
        onConnectionContextChanged?(effectiveConnection)
    }
    init(_ connection: Connection, theme: TerminalTheme = ThemeCatalog.all[0]) {
        self.connection = connection
        title = connection.label
        super.init()
        terminal.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        applyTheme(theme)
        terminal.processDelegate = self
        terminal.linkActivated = { link, _ in
            guard let url = URL(string: link), url.scheme != nil else { return }
            NSWorkspace.shared.open(url)
        }
        terminal.onPromptObserved = { [weak self] line in
            guard let self else { return }
            self.context.updatePrompt(line)
            if self.initialShellHistory, TerminalCompletion.draft(line, allowEmpty: true, allowSimplePrompt: true) == "", self.terminal.historySearch.enabled() || self.terminal.completion.enabled() {
                self.initialShellHistory = false; _ = self.requestShellHistory()
            }
        }
        terminal.onOutputSettled = { [weak self] in self?.refreshForegroundSSH() }
        terminal.shellHistoryBridge.onReady = { [weak self] in
            guard let self else { return }
            self.refreshForegroundSSH()
            if let source = self.shellSource { self.terminal.shellHistoryBridge.markReady(source: source); self.initialShellHistory = true }
        }
        terminal.shellHistoryBridge.onHistory = { [weak self] commands in
            guard let self, self.terminal.shellHistoryBridge.source != nil else { return }
            self.terminal.completion.shellHistory = commands
            self.terminal.historySearch.setShellHistory(commands)
        }
        terminal.shellHistoryBridge.onFailure = { [weak self] in self?.terminal.historySearch.shellHistoryFailed() }

        terminal.optionAsMetaKey = false

    }
    private var shellSource: String? {
        guard let job = ForegroundSSH.job(fd: terminal.localProcessDescriptor) else { return nil }
        return "\(job.pid):\(job.path)"
    }
    @discardableResult func requestShellHistory() -> Bool {
        refreshForegroundSSH()
        guard let source = shellSource else { return false }
        if terminal.shellHistoryBridge.pending && terminal.shellHistoryBridge.source == source { return true }
        return terminal.shellHistoryBridge.request(source: source)
    }
    func applyTheme(_ theme: TerminalTheme) {
        terminal.textBrightness = CGFloat(theme.resolvedTextBrightness)
        terminal.configureHighlighting(theme)
        terminal.alternateScreenPalette = ThemeCatalog.applicationColors
        terminal.installColors(theme.palette)
        terminal.nativeBackgroundColor = themeNSColor(theme.background)
        terminal.layer?.backgroundColor = themeNSColor(theme.background).cgColor
        terminal.nativeForegroundColor = themeNSColor(theme.foreground)
        terminal.caretColor = themeNSColor(theme.cursor ?? theme.accent).withAlphaComponent(CGFloat(theme.resolvedTextBrightness))
        terminal.selectedTextBackgroundColor = themeNSColor(theme.selection)
        terminal.needsDisplay = true
    }
    func start() {
        guard !started else { return }; started = true
        NSLog("Termich session %@ started (%@)", id.uuidString, connection.kind)
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "COLUMNS")
        env.removeValue(forKey: "LINES")
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        let base = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = env["PATH"].map { base + ":" + $0 } ?? base
        env["HOME"] = FileManager.default.homeDirectoryForCurrentUser.path
        let remote = connection.kind == "ssh"
        do { env = try PromptIntegration.environment(for: connection, style: promptStyle, environment: env) }
        catch { terminal.feed(text: tr("Vzhled promptu nelze načíst. Použije se konfigurace shellu.") + "\r\n") }
        terminal.startProcess(executable: remote ? "/usr/bin/ssh" : connection.target,
                              args: remote ? ["--", connection.target] : ["-l"],
                              environment: env.map { "\($0.key)=\($0.value)" }, currentDirectory: remote ? FileManager.default.homeDirectoryForCurrentUser.path : (workingDirectory ?? FileManager.default.homeDirectoryForCurrentUser.path))
    }
    var text: String { String(decoding: terminal.getTerminal().getBufferAsData(), as: UTF8.self) }
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) { DispatchQueue.main.async { self.title = title } }
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        guard let directory else { return }
        DispatchQueue.main.async {
            self.context.updateDirectory(directory)
            // A remote OSC 7 path must never become the local shell's restart directory.
            let url = URL(string: directory)
            let host = url?.host ?? ""
            let localReport = directory.hasPrefix("/") ||
                (url?.scheme?.lowercased() == "file" && (host.isEmpty || SessionContext.isLocalHost(host)))
            if self.connection.kind == "shell", localReport, !self.context.reportsRemoteHost,
               let path = self.context.directory, path.hasPrefix("/") { self.workingDirectory = path }
        }
    }
    func processTerminated(source: TerminalView, exitCode: Int32?) {
        DispatchQueue.main.async {
            guard !self.ended else { return }
            self.exitCode = exitCode
            self.ended = true
            NSLog("Termich session %@ ended (status %@)", self.id.uuidString, exitCode.map(String.init) ?? "unknown")
            self.onTermination?()
        }
    }
    func stop() { if started && !ended { terminal.terminateProcess() } }
}

final class Store: ObservableObject {
    @Published var sessions: [Session] = []
    let comparison = PanelComparison()
    @Published var selected: UUID? { didSet { comparison.invalidate() } }
    @Published var secondary: UUID? { didSet { comparison.invalidate() } }
    @Published var focusedRight = false
    @Published var additionalPanes: [UUID] = [] { didSet { comparison.invalidate() } }
    @Published var extraFocus: UUID?
    @Published var linkedScrollIDs: Set<UUID> = [] { didSet { lastLinkedPageTimes.removeAll() } }
    var lastLinkedPageTimes: [UUID: TimeInterval] = [:]
    var visibleIDs: [UUID] { [selected, secondary].compactMap { $0 } + additionalPanes }
    var visibleSessions: [Session] { visibleIDs.compactMap { id in sessions.first { $0.id == id } } }
    @Published var showNew = false { didSet { if !showNew { replacementSessionID = nil } } }
    var replacementSessionID: UUID?
    @Published var showConnectionMemory = false
    @Published var showSettings = false
    @Published var showSSH = false
    @Published var showCommandHistory = false { didSet { comparison.invalidate() } }
    @Published var historyTabOpen = false
    @Published var historyQuery = ""
    @Published var historyFindRequest = 0
    @Published var historyAllConnections = true
    let commandHistory: CommandHistory
    let historyResults: HistoryResults
    func openCommandHistory() {
        historyTabOpen = true
        showCommandHistory = true
    }
    func closeCommandHistory() {
        showCommandHistory = false
        historyTabOpen = false
        focusTerminal()
    }
    @Published var highlightingPaused = false {
        didSet { sessions.forEach { $0.terminal.highlightingPaused = highlightingPaused; $0.terminal.needsDisplay = true } }
    }
    @Published var historySearchMode: String {
        didSet {
            preferences.set(historySearchMode, forKey: "historySearchMode")
            sessions.forEach { if $0.terminal.historySearch.shown { $0.terminal.historySearch.dismiss() } }
        }
    }
    @Published var completionMode: String {
        didSet {
            preferences.set(completionMode, forKey: "completionMode")
            sessions.forEach { $0.terminal.completion.dismiss() }
        }
    }
    @Published var optionMetaMode: OptionMetaMode {
        didSet {
            preferences.set(optionMetaMode.rawValue, forKey: "optionMetaMode")
            sessions.forEach { $0.terminal.optionMetaMode = optionMetaMode }
        }
    }
    @Published var languageChoice: String {
        didSet {
            preferences.set(languageChoice, forKey: "appLanguage")
            if languageChoice.isEmpty { preferences.removeObject(forKey: "AppleLanguages") }
            else { preferences.set([languageChoice], forKey: "AppleLanguages") }
        }
    }
    @Published var promptStyle: String { didSet { preferences.set(promptStyle, forKey: "promptStyle") } }
    @Published var preferredShell: String {
        didSet { preferences.set(preferredShell, forKey: "defaultShell") }
    }
    @Published var applicationThemeID: String {
        didSet { preferences.set(applicationThemeID, forKey: "applicationThemeID") }
    }
    var applicationTheme: TerminalTheme {
        applicationThemeID.isEmpty ? theme : (themes.first { $0.id == applicationThemeID } ?? theme)
    }
    @Published var themeID: String {
        didSet {
            preferences.set(themeID, forKey: "themeID")
            sessions.forEach { $0.applyTheme(theme) }
            applyFonts()
        }
    }
    @Published var fontName: String { didSet { preferences.set(fontName, forKey: "fontName"); applyFonts() } }
    @Published var fontSize: Double { didSet { preferences.set(fontSize, forKey: "fontSize"); applyFonts() } }
    @Published var importedThemes: [TerminalTheme]
    var themes: [TerminalTheme] { ThemeCatalog.all + importedThemes }
    var theme: TerminalTheme { themes.first { $0.id == themeID } ?? ThemeCatalog.all[0] }
    let preferences: UserDefaults
    var defaultShell: String {
        !preferredShell.isEmpty && FileManager.default.isExecutableFile(atPath: preferredShell) ? preferredShell : ShellCatalog.systemDefault
    }
    func openDefaultShell() { open(Connection(kind: "shell", target: defaultShell)) }
    @Published var findShown = false
    @Published var pendingClose: Session?
    @Published var query = ""
    @Published var outputQuery = ""
    @Published var history: [Connection] = []
    let historyURL: URL
    init(historyLocation: URL? = nil, startInitial: Bool = true, preferences: UserDefaults = .standard, commandHistory: CommandHistory = .shared) {
        self.preferences = preferences
        self.commandHistory = commandHistory
        self.historyResults = HistoryResults(history: commandHistory)
        self.historySearchMode = preferences.string(forKey: "historySearchMode") == "shell" ? "shell" : "termich"
        self.completionMode = preferences.string(forKey: "completionMode") == "termich" ? "termich" : "shell"
        self.optionMetaMode = OptionMetaMode(rawValue: preferences.string(forKey: "optionMetaMode") ?? "none") ?? .none
        self.languageChoice = preferences.string(forKey: "appLanguage") ?? ""
        self.fontName = preferences.string(forKey: "fontName") ?? ""
        let storedSize = preferences.double(forKey: "fontSize")
        self.fontSize = storedSize >= 8 && storedSize <= 40 ? storedSize : 14
        self.promptStyle = preferences.string(forKey: "promptStyle") ?? "system"
        self.preferredShell = preferences.string(forKey: "defaultShell") ?? ""
        self.applicationThemeID = preferences.string(forKey: "applicationThemeID") ?? ""
        self.themeID = preferences.string(forKey: "themeID") ?? "homebrew"
        self.importedThemes = (preferences.data(forKey: "importedThemes").flatMap { try? JSONDecoder().decode([TerminalTheme].self, from: $0) } ?? []).filter { $0.ansi.count == 16 && $0.id.hasPrefix("imported-") }
        // Store connection history in the application support directory.
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Termich")
        historyURL = historyLocation ?? dir.appendingPathComponent("connections.json")
        if let data = try? Data(contentsOf: historyURL), let saved = try? JSONDecoder().decode([Connection].self, from: data) { history = saved }
        if !applicationThemeID.isEmpty && !themes.contains(where: { $0.id == applicationThemeID }) { applicationThemeID = "" }
        self.comparison.store = self
        if startInitial, !restoreUpdateWorkspace(build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") { openDefaultShell() }
    }
    var matchingSessions: [Session] {
        sessions.filter { query.isEmpty || $0.displayName.localizedCaseInsensitiveContains(query) || $0.connection.label.localizedCaseInsensitiveContains(query) }
    }
    var outputSearch: (lines: [String], total: Int) {
        active?.terminal.getTerminal().searchBufferLines(containing: outputQuery) ?? ([], 0)
    }
    var matchingOutputLines: [String] { outputSearch.lines }
    var activeID: UUID? { extraFocus ?? (focusedRight ? secondary : selected) }
    var active: Session? { sessions.first { $0.id == activeID } }
    var primarySession: Session? { sessions.first { $0.id == selected } }
    var secondarySession: Session? { sessions.first { $0.id == secondary } }
    private func dismissOtherHistory(_ id: UUID) {
        for session in sessions where session.id != id && session.terminal.historySearch.shown { session.terminal.historySearch.dismiss(restoreFocus: false) }
    }
    func focus(_ id: UUID) {
        guard visibleIDs.contains(id) else { return }
        dismissOtherHistory(id)
        extraFocus = additionalPanes.contains(id) ? id : nil
        focusedRight = id == secondary
    }
    func select(_ id: UUID) {
        guard sessions.contains(where: { $0.id == id }) else { return }
        dismissOtherHistory(id)
        showCommandHistory = false
        if visibleIDs.contains(id) { focus(id) }
        else if let extraFocus, let index = additionalPanes.firstIndex(of: extraFocus) {
            additionalPanes[index] = id; self.extraFocus = id
        } else if focusedRight && secondary != nil { secondary = id }
        else { selected = id; focusedRight = false; extraFocus = nil }
        focusTerminal()
    }
    func focusTerminal() {
        guard !showCommandHistory, let terminal = active?.terminal else { return }
        DispatchQueue.main.async { terminal.window?.makeFirstResponder(terminal) }
    }
    private func assignPanes(_ ids: [UUID]) {
        selected = ids.first
        secondary = ids.count > 1 ? ids[1] : nil
        additionalPanes = Array(ids.dropFirst(2))
        extraFocus = nil; focusedRight = false
    }
    func setPaneCount(_ count: Int) {
        showCommandHistory = false
        let count = min(max(count, 1), 4)
        var ids = Array(visibleIDs.prefix(count))
        if ids.isEmpty && sessions.isEmpty { openDefaultShell(); ids = visibleIDs }
        for session in sessions where ids.count < count && !ids.contains(session.id) { ids.append(session.id) }
        while ids.count < count {
            openDefaultShell()
            if let id = activeID { ids.append(id) }
        }
        assignPanes(ids)
        if let last = ids.last { focus(last) }
        focusTerminal()
    }
    func toggleSplit() { setPaneCount(visibleIDs.count > 1 ? 1 : 2) }
    func open(_ c: Connection) {
        let replacement = replacementSessionID.flatMap { id in sessions.first { $0.id == id && $0.ended } }
        showCommandHistory = false
        let s = Session(c, theme: theme)
        s.terminal.completion.enabled = { [weak self] in self?.completionMode == "termich" }
        s.terminal.completion.isLocal = { [weak s] in s?.connection.kind == "shell" && s?.context.reportsRemoteHost == false }
        s.terminal.comparisonDidChange = { [weak self] in self?.comparison.invalidate() }
        s.terminal.completion.history = commandHistory
        s.terminal.completion.target = c.id
        s.terminal.historySearch.history = commandHistory
        s.terminal.historySearch.target = c.id
        s.terminal.historySearch.enabled = { [weak self, weak s] in self?.historySearchMode == "termich" && s?.ended == false }
        s.terminal.historySearch.synchronizeContext = { [weak s] in s?.refreshForegroundSSH() }
        s.terminal.historySearch.requestShellHistory = { [weak s] in s?.requestShellHistory() ?? false }
        s.promptStyle = promptStyle
        s.terminal.optionMetaMode = optionMetaMode
        s.terminal.highlightingPaused = highlightingPaused
        s.terminal.font = TerminalFonts.resolve(theme.fontName ?? fontName, theme.fontSize ?? fontSize)
        s.onTermination = { [weak self, weak s] in
            guard let self, let s else { return }
            if !s.failed { self.close(s) }
            else { self.objectWillChange.send() }
        }
        s.onReconnect = { [weak self, weak s] in
            guard let self, let s else { return }
            let connection = s.connection
            self.close(s)
            self.open(connection)
        }
        s.terminal.onCommandSubmitted = { [weak self, weak s] command in
            guard let self, let s else { return }
            self.commandHistory.record(command, connection: s.connection)
        }
        s.onConnectionContextChanged = { [weak self, weak s] connection in
            guard let self, let s else { return }
            if s.terminal.historySearch.shown { s.terminal.historySearch.dismiss() }
            s.terminal.historySearch.target = connection.id
            s.terminal.completion.target = connection.id
            // Capture this identity now; a submitted `ssh host` belongs to the
            // old shell even if its delayed echoed-line callback arrives later.
            s.terminal.onCommandSubmitted = { [weak self] command in self?.commandHistory.record(command, connection: connection) }
        }
        s.terminal.onEndedInterrupt = { [weak self, weak s] in
            guard let self, let s, s.ended, s.connection.kind == "ssh" else { return false }
            self.focus(s.id)
            self.replacementSessionID = s.id
            self.showNew = true
            return true
        }
        s.terminal.onFocus = { [weak self, weak s] in
            guard let self, let s else { return }
            s.refreshForegroundSSH()
            self.focus(s.id)
        }
        s.terminal.onScrollRequest = { [weak self, weak s] request in
            guard let self, let s else { return }; self.handleScroll(from: s, request: request)
        }
        s.terminal.userScrollbarScrolled = { [weak self, weak s] delta in
            guard let self, let s else { return }; self.handleScrollbar(from: s, delta: delta); self.comparison.invalidate()
        }
        sessions.append(s)
        if let extraFocus, let index = additionalPanes.firstIndex(of: extraFocus) {
            additionalPanes[index] = s.id; self.extraFocus = s.id
        } else if focusedRight && secondary != nil { secondary = s.id } else { selected = s.id }
        showNew = false
        if let replacement { close(replacement) }
        history.removeAll { $0 == c }; history.insert(c, at: 0); history = Array(history.prefix(100))
        do {
            try FileManager.default.createDirectory(at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(history).write(to: historyURL, options: .atomic)
        } catch { NSLog("Cannot save connection history: %@", error.localizedDescription) }
    }
    func close(_ s: Session) {
        let previousFocus = activeID
        var ids = visibleIDs
        s.stop(); sessions.removeAll { $0.id == s.id }
        linkedScrollIDs.remove(s.id)
        if let index = ids.firstIndex(of: s.id) {
            if let replacement = sessions.last(where: { !ids.contains($0.id) }) { ids[index] = replacement.id }
            else { ids.remove(at: index) }
        }
        assignPanes(ids)
        if let previousFocus, ids.contains(previousFocus) { focus(previousFocus) }
        else if let first = ids.first { focus(first) }
        if pendingClose?.id == s.id { pendingClose = nil }
    }
    var endedSessionCount: Int { sessions.filter(\.ended).count }
    func closeEndedSessions() {
        let ended = Set(sessions.filter(\.ended).map(\.id))
        guard !ended.isEmpty else { return }
        let previousFocus = activeID
        let previousPanes = visibleIDs
        // Completed processes need no stop signal. Batch the list change so a
        // large cleanup doesn't repeatedly rebuild the pane layout.
        sessions.removeAll { ended.contains($0.id) }
        linkedScrollIDs.subtract(ended)
        var replacements = sessions.filter { !previousPanes.contains($0.id) }.map(\.id)
        let panes = previousPanes.compactMap { id -> UUID? in
            ended.contains(id) ? replacements.popLast() : id
        }
        assignPanes(panes)
        if let previousFocus, panes.contains(previousFocus) { focus(previousFocus) }
        else if let first = panes.first { focus(first) }
        if let pendingClose, ended.contains(pendingClose.id) { self.pendingClose = nil }
        focusTerminal()
    }
    func candidates(configURL: URL? = nil) -> [Connection] {
        var result = [Connection(kind: "shell", target: defaultShell)] + history
        for shell in [defaultShell] + ShellCatalog.choices.filter(\.available).map(\.path) {
            result.append(Connection(kind: "shell", target: shell))
        }
        let root = configURL ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh/config")
        var warnings: [String] = []
        for file in SSHConfiguration.files(root: root, warnings: &warnings) {
            for line in file.text.components(separatedBy: .newlines) {
                let parts = SSHConfiguration.words(line)
                if parts.first?.lowercased() == "host" {
                    for host in parts.dropFirst() where !host.contains("*") && !host.contains("?") && !host.hasPrefix("!") {
                        result.append(Connection(kind: "ssh", target: host))
                    }
                }
            }
        }
        var seen = Set<String>()
        return result.filter { seen.insert($0.id).inserted }
    }
}

final class TerminalMount: NSView {
    private func fitTerminal() {
        guard bounds.width > 0, bounds.height > 0, let terminal = subviews.first else { return }
        if terminal.frame != bounds { terminal.frame = bounds }
    }
    override func layout() { super.layout(); fitTerminal() }
    override func resizeSubviews(withOldSize oldSize: NSSize) { super.resizeSubviews(withOldSize: oldSize); fitTerminal() }
    func install(_ terminal: LocalProcessTerminalView) {
        guard terminal.superview !== self else { return }
        subviews.forEach { $0.removeFromSuperview() }
        terminal.removeFromSuperview()
        terminal.autoresizingMask = []
        addSubview(terminal)
        fitTerminal()
    }
}

struct TerminalHost: NSViewRepresentable {
    let session: Session
    let initiallyFocused: Bool
    func makeNSView(context: Context) -> TerminalMount {
        let mount = TerminalMount(frame: .zero)
        mount.install(session.terminal)
        DispatchQueue.main.async { [weak mount] in
            guard let mount, session.terminal.superview === mount else { return }
            session.start()
            if initiallyFocused { mount.window?.makeFirstResponder(session.terminal) }
        }
        return mount
    }
    func updateNSView(_ nsView: TerminalMount, context: Context) { nsView.install(session.terminal) }
}

struct TerminalPane: View {
    @Environment(\.terminalTheme) private var terminalContentTheme
    @Environment(\.applicationTheme) private var theme
    private var green: SwiftUI.Color { theme.accentColor }
    private var ink: SwiftUI.Color { theme.sidebarColor }
    @ObservedObject var session: Session
    let focused: Bool
    let focus: () -> Void
    var linked = false
    var toggleLink: () -> Void = {}
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
              Button(action: focus) {
                HStack {
                    Circle().fill(focused ? green : green.opacity(0.25)).frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(session.displayName).font(.system(size: 11, weight: .medium, design: .monospaced)).lineLimit(1)
                        Text(session.displayDetail).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }.layoutPriority(1)
                    Spacer()
                    Text(session.ended ? tr("Ukončeno") : (focused ? tr("AKTIVNÍ") : "")).font(.system(size: 9)).foregroundStyle(green.opacity(0.6))
                }.padding(.horizontal, 14).frame(height: 44).contentShape(Rectangle())
              }.buttonStyle(.plain).help(tr("Aktivovat tento terminál pro psaní.") + "\n" + session.displaySummary)
              Button(action: toggleLink) {
                  Image(systemName: linked ? "link.circle.fill" : "link")
                      .foregroundStyle(linked ? green : theme.foregroundColor.opacity(0.35))
                      .frame(width: 34, height: 34).contentShape(Rectangle())
              }.buttonStyle(.plain).help(linked ? tr("Odpojit posouvání tohoto panelu") : tr("Připojit panel ke společnému posouvání"))
            }.background(theme.backgroundColor)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(theme.foregroundColor.opacity(0.08)).frame(height: 1).allowsHitTesting(false)
                }
            if session.failed {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                    Text(session.exitCode.map { String(format: tr("Connection ended with error %d. The output remains below."), $0) } ?? tr("The connection could not be started. The output remains below."))
                    Spacer()
                    Button("Reconnect") { session.onReconnect?() }
                }.font(.caption).padding(10).background(theme.foregroundColor.opacity(0.06))
            }
            TerminalHost(session: session, initiallyFocused: focused).id(session.id)
                .overlay(alignment: .bottomLeading) { CompletionPopup(model: session.terminal.completion) }
                .overlay { TerminalHistorySearchPopup(model: session.terminal.historySearch) }
                .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 10)
                .background(terminalContentTheme.backgroundColor)
        }.frame(minWidth: 200, maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.backgroundColor)
    }
}

struct SessionRow: View {
    @Environment(\.applicationTheme) private var theme
    private var green: SwiftUI.Color { theme.accentColor }
    private var ink: SwiftUI.Color { theme.sidebarColor }
    @ObservedObject var session: Session
    let selected: Bool
    let select: () -> Void
    let close: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Button(action: select) {
                HStack(spacing: 10) {
                    Circle().fill(session.ended ? Color.gray : green).frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.sidebarName).lineLimit(1).truncationMode(.middle).font(.system(size: 13, weight: .medium, design: .monospaced))
                        Text(session.ended ? tr("Ukončeno") : session.displayDetail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14).padding(.trailing, 4)
                .frame(maxWidth: .infinity).frame(height: 44)
                .contentShape(Rectangle())
            }.buttonStyle(.plain).help(String(format: tr("Přepnout na %@"), session.displaySummary))
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 10))
                    .frame(width: 36, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Zavřít spojení")
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? green.opacity(0.10) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? green.opacity(0.20) : Color.clear, lineWidth: 1).allowsHitTesting(false))
        .overlay(alignment: .leading) {
            if selected { Capsule().fill(green).frame(width: 3, height: 18).padding(.leading, 4).allowsHitTesting(false) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 8)
    }
}

struct NewConnection: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) var dismiss
    @ViewState private var query = ""
    @ViewState private var selection: String?
    @ViewState private var candidates: [Connection] = []
    var matches: [Connection] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var list = candidates.filter { q.isEmpty || $0.label.localizedCaseInsensitiveContains(q) || $0.detail.localizedCaseInsensitiveContains(q) }
        if !q.isEmpty && !q.hasPrefix("-") && !q.contains(where: { $0.isWhitespace }) && !list.contains(where: { $0.kind == "ssh" && $0.target == q }) {
            list.append(Connection(kind: "ssh", target: q))
        }
        return list
    }
    func connect() { if let c = matches.first(where: { $0.id == selection }) ?? matches.first { store.open(c) } }
    func moveSelection(_ offset: Int) {
        let list = matches
        guard !list.isEmpty else { return }
        guard let index = list.firstIndex(where: { $0.id == selection }) else {
            selection = list.first?.id
            return
        }
        selection = list[min(max(index + offset, 0), list.count - 1)].id
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Nové spojení").font(.title2.bold()); Spacer(); Button("Zrušit") { dismiss() }.keyboardShortcut(.cancelAction) }
            Button { store.openDefaultShell() } label: {
                Label(tr("Nový místní terminál") + " — " + URL(fileURLWithPath: store.defaultShell).lastPathComponent, systemImage: "terminal")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10).contentShape(Rectangle())
            }.buttonStyle(.bordered)
            ConnectionPickerSearch(text: $query, onMove: moveSelection, onSubmit: connect, onCancel: { dismiss() })
                .frame(height: 22)
            Text("Historie a ~/.ssh/config · ↑ ↓ pro výběr · Enter pro otevření").font(.caption).foregroundStyle(.secondary)
            ConnectionPickerList(connections: matches, selection: $selection) { connection in
                store.open(connection)
            }
            HStack { Spacer(); Button("Otevřít spojení") { connect() }.keyboardShortcut(.defaultAction).disabled(matches.isEmpty) }
        }.padding(24).frame(width: 590, height: 460).onAppear {
            candidates = store.candidates()
            if let id = store.replacementSessionID, let session = store.sessions.first(where: { $0.id == id }) {
                query = session.connection.target
            }
            selection = matches.first?.id
        }
            .onChange(of: query) { _ in selection = matches.first?.id }
            .onMoveCommand { direction in
                if direction == .down { moveSelection(1) }
                if direction == .up { moveSelection(-1) }
            }
    }
}

struct ContentView: View {
    @Environment(\.applicationTheme) private var theme
    private var green: SwiftUI.Color { theme.accentColor }
    private var ink: SwiftUI.Color { theme.sidebarColor }
    @ObservedObject var store: Store
    @StateObject private var sidebarDrag = SidebarSessionDrag()
    @AppStorage("sidebarMode") var mode = "Trvale"
    @ViewState private var expanded = true
    @FocusState private var searchFocused: Bool
    @ViewState private var revision = 0
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    var visible: Bool { mode == "Trvale" || expanded }
    var filtered: [Session] {
        let _ = revision
        return store.matchingSessions
    }
    var body: some View {
        let results = store.findShown && !store.showCommandHistory ? store.outputSearch : (lines: [String](), total: 0)
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                SidebarControl(mode: $mode, tint: themeNSColor(theme.accent), toggle: { expanded.toggle() }, openSettings: { store.showSettings = true })
                    .frame(width: 30, height: 30)
                Text("TERMICH").font(.system(size: 11, weight: .bold, design: .monospaced)).tracking(3)
                Spacer()
                Button { store.openCommandHistory() } label: { Image(systemName: "clock.arrow.circlepath") }
                    .help("Historie příkazů (⌘⇧R)")
                Button { store.highlightingPaused.toggle() } label: {
                    Image(systemName: "highlighter").opacity(store.highlightingPaused ? 0.4 : 1)
                }.help("Pozastavit nebo obnovit automatické zvýrazňování (⌘⇧H).")
                LinkedScrollMenu(store: store)
                PanelDiffButton(store: store, model: store.comparison)
                Menu {
                    ForEach(1...4, id: \.self) { count in
                        Button(paneLabel(count) + (count == 4 ? " · 2×2" : "")) { store.setPaneCount(count) }
                    }
                } label: { Image(systemName: "rectangle.split.2x1") }
                    .help("Rozložení 1–4 panelů · ⌘D přepíná jeden a dva")
                    .disabled(store.sessions.isEmpty)
                HStack(spacing: 8) {
                    Button { if !store.showCommandHistory { store.findShown.toggle() }; searchFocused = true } label: { Image(systemName: "magnifyingglass") }
                        .help(store.showCommandHistory ? tr("Hledat v historii příkazů (⌘F)") : tr("Hledat v aktivním terminálu (⌘F)"))
                    TextField(store.showCommandHistory ? tr("Hledat v historii příkazů…") : tr("Hledat v aktivním terminálu…"), text: store.showCommandHistory ? $store.historyQuery : $store.outputQuery)
                        .textFieldStyle(.plain).focused($searchFocused).frame(minWidth: 140, idealWidth: 230, maxWidth: 280)
                    if !(store.showCommandHistory ? store.historyQuery : store.outputQuery).isEmpty {
                        Button { if store.showCommandHistory { store.historyQuery = "" } else { store.outputQuery = ""; store.findShown = false } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(green.opacity(0.5)) }
                            .help("Vymazat hledání")
                    }
                }.padding(.horizontal, 10).frame(height: 30).background(Color.white.opacity(0.06)).clipShape(RoundedRectangle(cornerRadius: 6))
                HStack(spacing: 16) {
                    Button { store.showConnectionMemory = true } label: { Image(systemName: "memorychip") }
                        .help(tr("Connection memory usage"))
                    UpdateToolbar()
                }
                Rectangle().fill(theme.foregroundColor.opacity(0.15)).frame(width: 1, height: 20)
                Button { store.showSSH = true } label: {
                    Label("SSH", systemImage: "doc.text").font(.system(size: 12))
                        .padding(.horizontal, 6).frame(minHeight: 30)
                        .contentShape(Rectangle())
                }.help("SSH konfigurace").accessibilityLabel("SSH konfigurace")
                Button { store.showSettings = true } label: { Image(systemName: "gearshape") }.help("Nastavení shellu a vzhledu (⌘,)")
                Button { store.showNew = true } label: { Image(systemName: "plus") }.help("Otevřít nové spojení (⌘T)").keyboardShortcut("t", modifiers: .command)
            }.buttonStyle(.plain).padding(.horizontal, 18).frame(height: 48).background(ink)
            Rectangle().fill(theme.foregroundColor.opacity(0.10)).frame(height: 1)
            HStack(spacing: 0) {
                if visible {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("OTEVŘENÁ SPOJENÍ").font(.system(size: 10, weight: .semibold)).tracking(1); Spacer(); Text("\(store.sessions.count)").font(.caption) }.foregroundStyle(green.opacity(0.65)).padding(.horizontal, 14).padding(.top, 12)
                        TextField("Hledat otevřená spojení…", text: $store.query)
                            .textFieldStyle(.roundedBorder).padding(.horizontal, 12)
                            .help("Hledat v názvech otevřených spojení")
                        EndedConnectionsButton(store: store)
                        ScrollViewReader { proxy in
                          ScrollView {
                            LazyVStack(spacing: 1) {
                                ForEach(filtered) { s in
                                    SessionRow(session: s, selected: !store.showCommandHistory && s.id == store.activeID, select: { store.select(s.id) }, close: { if s.ended { store.close(s) } else { store.pendingClose = s } })
                                        .overlay(alignment: sidebarDrag.after ? .bottom : .top) {
                                            if sidebarDrag.target == s.id {
                                                Rectangle().fill(green).frame(height: 2).padding(.horizontal, 12).allowsHitTesting(false)
                                            }
                                        }
                                        .onDrag { sidebarDrag.begin(s.id) }
                                        .onDrop(of: [SidebarSessionDrag.type], delegate: SidebarSessionDrop(store: store, row: s.id, drag: sidebarDrag))
                                        .id(s.id)
                                }
                                if store.historyTabOpen { CommandHistoryTab(store: store) }
                            }
                          }
                          .onAppear { if let id = store.activeID { proxy.scrollTo(id) } }
                          .onChange(of: store.activeID) { id in
                              if let id { proxy.scrollTo(id) }
                          }
                          .onChange(of: store.query) { _ in
                              if let id = store.activeID { proxy.scrollTo(id) }
                          }
                        }
                        Button { store.showNew = true } label: {
                            HStack { Label("Nové spojení", systemImage: "plus"); Spacer(minLength: 0) }
                                .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 50)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).help("Otevřít výběr místního shellu nebo SSH spojení.")
                    }.frame(width: 255).background(ink)
                        .overlay(alignment: .trailing) {
                            Rectangle().fill(theme.foregroundColor.opacity(0.12)).frame(width: 1).allowsHitTesting(false)
                        }.onHover { over in if mode == "Automaticky" { expanded = over } }
                } else {
                    Rectangle().fill(ink).frame(width: 7).onHover { over in if over && mode == "Automaticky" { expanded = true } }
                }
                VStack(spacing: 0) {
                    if store.showCommandHistory {
                        CommandHistoryView(store: store)
                    } else if store.primarySession != nil {
                        TerminalSplit(store: store)
                    } else {
                        VStack(spacing: 20) { Text(">_").font(.system(size: 48, design: .monospaced)); Text("Otevři nové spojení"); Button("Nové spojení ⌘T") { store.showNew = true } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if store.findShown && !store.showCommandHistory {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { Text("VÝSLEDKY V AKTIVNÍM TERMINÁLU").font(.system(size: 10, weight: .semibold)); Spacer(); Text(String(format: tr("%d řádků"), results.total)).font(.caption); Button { store.findShown = false } label: { Image(systemName: "xmark") }.buttonStyle(.plain).help("Zavřít výsledky hledání.") }
                            ScrollView { VStack(alignment: .leading, spacing: 4) { ForEach(Array(results.lines.enumerated()), id: \.offset) { _, line in Text(line).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) } } }.frame(height: 140)
                        }.padding(12).background(ink)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.foregroundStyle(theme.foregroundColor).background(theme.backgroundColor).preferredColorScheme(theme.light ? .light : .dark).frame(minWidth: store.visibleIDs.count == 3 ? 1000 : 800, minHeight: 480)
            .sheet(isPresented: $store.showNew) { NewConnection(store: store) }
            .sheet(isPresented: $store.showConnectionMemory, onDismiss: { store.focusTerminal() }) { ConnectionMemoryView(store: store) }
            .sheet(isPresented: $store.showSettings, onDismiss: { store.focusTerminal() }) { ShellSettings(store: store) }
            .sheet(isPresented: $store.showSSH, onDismiss: { store.focusTerminal() }) { SSHConfigEditor() }
            .alert("Zavřít běžící spojení?", isPresented: Binding(get: { store.pendingClose != nil }, set: { if !$0 { store.pendingClose = nil } })) {
                Button("Zavřít", role: .destructive) { if let s = store.pendingClose { store.close(s) } }
                Button("Zrušit", role: .cancel) { store.pendingClose = nil }
            } message: { Text("Procesy v této relaci budou ukončeny.") }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("TermichStop"))) { _ in store.sessions.forEach { $0.stop() } }
            .onChange(of: store.historyFindRequest) { _ in searchFocused = true }
            .onChange(of: store.showCommandHistory) { shown in if shown { searchFocused = true } }
            .onChange(of: store.activeID) { _ in store.focusTerminal() }
            .onChange(of: store.findShown) { shown in if shown { searchFocused = true } }
            .onChange(of: store.outputQuery) { query in if !query.isEmpty { store.findShown = true } }
            .onChange(of: mode) { _ in expanded = mode == "Trvale" }
            .onReceive(ticker) { _ in if !store.query.isEmpty || store.findShown { revision += 1 } }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        sender.unhide(nil)
        sender.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
        sender.activate(ignoringOtherApps: true)
        return true
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppUpdates.shared.start()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let updates = AppUpdates.shared
        if HomebrewUpdates.shared.isBusy {
            let alert = NSAlert(); alert.messageText = tr("Nejprve dokončete aktualizaci Homebrew.")
            alert.informativeText = tr("Sestavení právě běží. Spojení zůstávají otevřená."); alert.runModal()
            return .terminateCancel
        }
        let alert = NSAlert()
        alert.messageText = tr(updates.installingBuild == nil ? "Ukončit Termich?" : "Restartovat a aktualizovat Termich?")
        alert.informativeText = tr(updates.installingBuild == nil ? "Otevřené terminálové relace budou ukončeny." : "Běžící programy a neuložené úpravy budou ukončeny. Při zapnuté obnově se po aktualizaci znovu otevřou spojení a rozložení panelů. SSH může vyžadovat přihlášení.")
        alert.addButton(withTitle: tr(updates.installingBuild == nil ? "Ukončit" : "Restartovat a aktualizovat"))
        alert.addButton(withTitle: tr("Zrušit"))
        guard alert.runModal() == .alertFirstButtonReturn else { updates.cancelHomebrewRestart(); return .terminateCancel }
        do {
            try updates.prepareWorkspace?()
            try updates.scheduleHomebrewRelaunch()
        }
        catch {
            let failure = NSAlert(); failure.messageText = tr("Obnovu spojení nelze uložit.")
            failure.informativeText = error.localizedDescription; failure.runModal()
            return .terminateCancel
        }
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) { NotificationCenter.default.post(name: Notification.Name("TermichStop"), object: nil) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main struct TermichApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store()
    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--instance-lock-probe"), CommandLine.arguments.count > index + 1 {
            guard let fd = SingleInstance.acquire(CommandLine.arguments[index + 1]) else { exit(2) }
            print("locked"); fflush(stdout)
            Thread.sleep(forTimeInterval: 0.6)
            close(fd); exit(0)
        }
        if CommandLine.arguments.contains("--close-ended-check") { runEndedConnectionsChecks() }
        if CommandLine.arguments.contains("--connection-memory-check") { runConnectionMemoryChecks() }
        if CommandLine.arguments.contains("--sidebar-label-check") { runSidebarLabelChecks() }
        if CommandLine.arguments.contains("--sidebar-order-check") { runSidebarReorderingChecks() }
        if CommandLine.arguments.contains("--launcher-check") {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("termich-launcher-" + UUID().uuidString)
            try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var failures = 0
            checkSingleInstance(in: directory) { ok, label in print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
            try? FileManager.default.removeItem(at: directory)
            exit(failures == 0 ? 0 : 1)
        }
        if CommandLine.arguments.contains("--repair-launcher") { LauncherLinks.repair(pinIfMissing: CommandLine.arguments.contains("--pin-dock")); exit(0) }
        // App-local AppKit setting, in milliseconds; keep native accessible help tags.
        UserDefaults.standard.set(200, forKey: "NSInitialToolTipDelay")
        if let index = CommandLine.arguments.firstIndex(of: "--export-screenshots"), CommandLine.arguments.count > index + 1 { exportScreenshots(to: CommandLine.arguments[index + 1]) }
        if CommandLine.arguments.contains("--localization-check") { runLocalizationSmokeCheck() }
        if let index = CommandLine.arguments.firstIndex(of: "--ssh-diagnostic"), CommandLine.arguments.count > index + 1 { runSSHLaunchDiagnostic(target: CommandLine.arguments[index + 1]) }
        if CommandLine.arguments.contains("--interrupt-check") { runInterruptChecks() }
        if CommandLine.arguments.contains("--mc-input-check") { runMCInputChecks() }
        if CommandLine.arguments.contains("--mc-selection-check") { runMCSelectionChecks() }
        if CommandLine.arguments.contains("--application-color-check") { runApplicationColorChecks() }
        if CommandLine.arguments.contains("--insert-lines-check") { runInsertLineChecks() }
        if CommandLine.arguments.contains("--history-search-check") { runTerminalHistorySearchChecks() }
        if CommandLine.arguments.contains("--links-scroll-check") { runLinksAndScrollChecks() }
        if CommandLine.arguments.contains("--comparison-check") { runPanelComparisonChecks() }
        if CommandLine.arguments.contains("--self-test") { runChecks() }
        SingleInstance.enforce()
    }
    var body: some Scene {
        Window("Termich", id: "main") { ContentView(store: store).onAppear {
            AppUpdates.shared.prepareWorkspace = { [weak store] in
                guard let store else { return }
                if let target = AppUpdates.shared.installingBuild, AppUpdates.shared.restoreConnections {
                    try store.saveUpdateWorkspace(source: AppUpdates.currentBuild, target: target)
                } else { store.discardUpdateWorkspace() }
            }
        }.environment(\.terminalTheme, store.theme).environment(\.applicationTheme, store.applicationTheme).environment(\.locale, Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")) }.defaultSize(width: 1150, height: 740)
            .commands {
                CommandGroup(after: .appInfo) { UpdateMenuItem() }
                CommandGroup(replacing: .appSettings) {
                    Button("Nastavení…") { store.showSettings = true }.keyboardShortcut(",", modifiers: .command)
                }
                CommandGroup(replacing: .newItem) {
                    Button("Nový místní terminál") { store.openDefaultShell() }.keyboardShortcut("n", modifiers: .command)
                    Button("Nové spojení") { store.showNew = true }.keyboardShortcut("t", modifiers: .command)
                }
                CommandGroup(after: .toolbar) {
                    Button(tr("Connection memory usage…")) { store.showConnectionMemory = true }

                    Toggle("Pozastavit automatické zvýrazňování", isOn: $store.highlightingPaused)
                        .keyboardShortcut("h", modifiers: [.command, .shift])

                    ForEach(1...4, id: \.self) { count in
                        Button(paneLabel(count)) { store.setPaneCount(count) }
                    }
                    Button(store.secondary == nil ? tr("Dvě spojení vedle sebe") : tr("Zrušit rozdělení")) { store.toggleSplit() }
                        .keyboardShortcut("d", modifiers: .command).disabled(store.sessions.isEmpty)
                }
                CommandMenu("Klávesnice") {
                    Picker("Používat Option jako Meta", selection: $store.optionMetaMode) {
                        ForEach(OptionMetaMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
                    }
                }
                CommandGroup(after: .textEditing) {
                    Button("Historie příkazů") { store.openCommandHistory() }.keyboardShortcut("r", modifiers: [.command, .shift])
                }
                CommandMenu("Klávesnice") {
                    Picker("Používat Option jako Meta", selection: $store.optionMetaMode) {
                        ForEach(OptionMetaMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
                    }
                }
                CommandGroup(after: .textEditing) { Button("Hledat ve výstupu") { if store.showCommandHistory { store.historyFindRequest += 1 } else { store.findShown.toggle() } }.keyboardShortcut("f", modifiers: .command) }
                CommandGroup(after: .newItem) { Button("Zavřít spojení") { if let s = store.active { if s.ended { store.close(s) } else { store.pendingClose = s } } }.keyboardShortcut("w", modifiers: .command) }
            }
    }
}
