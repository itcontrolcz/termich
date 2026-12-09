import Foundation

func checkSSHConfiguration(in directory: URL, check: (Bool, String) -> Void) {
    do {
        let base = directory.appendingPathComponent("ssh-fixture")
        try FileManager.default.createDirectory(at: base.appendingPathComponent("conf.d"), withIntermediateDirectories: true)
        let root = base.appendingPathComponent("config")
        try "Host primary\nInclude \"conf.d/*.conf\" \"with space.conf\" # comment\n".write(to: root, atomically: true, encoding: .utf8)
        try "Host nested\nInclude config\n".write(to: base.appendingPathComponent("conf.d/a.conf"), atomically: true, encoding: .utf8)
        try "Host spaced\n".write(to: base.appendingPathComponent("with space.conf"), atomically: true, encoding: .utf8)
        var warnings: [String] = []
        let files = SSHConfiguration.files(root: root, warnings: &warnings)
        check(files.count == 3 && warnings.isEmpty, "SSH Include discovery handles quoted paths, directory globs and cycles relative to SSH root")
        check(SSHConfiguration.words("Include=\"with # space.conf\" # ignored") == ["Include", "with # space.conf"] && SSHConfiguration.words("Include = conf.d/*.conf") == ["Include", "conf.d/*.conf"], "SSH lexer preserves quoted comments and supports equals separators")
        let file = files.first { $0.url.lastPathComponent == "with space.conf" }!
        try SSHConfiguration.save("Host changed\n", file: file)
        check(try String(contentsOf: file.url) == "Host changed\n", "SSH editor writes the selected included file atomically")
        do { try SSHConfiguration.save("Host stale\n", file: file); check(false, "SSH editor rejects external changes") }
        catch { check(true, "SSH editor rejects external changes") }
        let newFile = SSHConfiguration.File(url: base.appendingPathComponent("new.conf"), text: "")
        try SSHConfiguration.save("Host new\n", file: newFile)
        let mode = try FileManager.default.attributesOfItem(atPath: newFile.url.path)[.posixPermissions] as? NSNumber
        check(mode?.intValue == 0o600, "New SSH configuration is private to the current user")
    } catch { check(false, "SSH configuration: \(error)") }
}
