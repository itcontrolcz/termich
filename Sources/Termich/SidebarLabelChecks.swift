import AppKit

func runSidebarLabelChecks() -> Never {
    _ = NSApplication.shared
    var failures = 0
    func check(_ ok: Bool, _ label: String) { print("\(ok ? "PASS" : "FAIL") \(label)"); if !ok { failures += 1 } }
    let remote = Session(Connection(kind: "ssh", target: "hyperion"))
    remote.title = "mc [root@hyperion.blueboard.cz]:/usr/local/etc"
    check(remote.sidebarName == "hyperion.blueboard.cz", "Sidebar prioritizes the complete hostname without the login prefix")
    check(remote.displayName == "root@hyperion.blueboard.cz" && remote.displaySummary.contains("root@hyperion.blueboard.cz"), "Headers and tooltips retain the full user and host identity")
    check(remote.displayDetail == "/usr/local/etc · mc" && remote.connection.target == "hyperion", "Short labels do not change path details, saved SSH aliases or command history identity")
    remote.title = "xhrbek@scimitar:/usr/local/php56/etc"
    check(remote.sidebarName == "scimitar", "Non-root usernames are also omitted from sidebar labels")
    remote.title = "root@nested.example.test:~"
    check(remote.sidebarName == "nested.example.test", "Nested SSH continues showing the current reported server")
    let alias = Session(Connection(kind: "ssh", target: "zalohy"))
    check(alias.sidebarName == "zalohy", "Connections without a reported hostname keep their SSH alias")
    let explicit = Session(Connection(kind: "ssh", target: "root@server.example.test:2222"))
    check(explicit.sidebarName == "server.example.test:2222", "Explicit SSH targets retain the full host and distinguishing port")
    let ipv6 = Session(Connection(kind: "ssh", target: "root@[2001:db8::1]"))
    check(ipv6.sidebarName == "[2001:db8::1]", "IPv6 addresses remain complete when removing the username")
    let url = Session(Connection(kind: "ssh", target: "ssh://xhrbek@server.example.test:2222"))
    check(url.sidebarName == "server.example.test:2222", "SSH URLs display the host and port without protocol or user")
    let local = Session(Connection(kind: "shell", target: "/bin/zsh"))
    check(local.sidebarName == "zsh", "Local shell labels remain recognizable")
    exit(failures == 0 ? 0 : 1)
}
