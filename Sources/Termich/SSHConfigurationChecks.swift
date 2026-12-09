import Foundation

func checkSSHConfiguration(in directory: URL, check: (Bool, String) -> Void) {
    do {
        let sample = "# 🔑\nHost Žluťoučký\nHost žLUŤOUČKÝ\n"
        let matches = SSHSearch.ranges(in: sample, query: "žluťoučký")
        check(matches.count == 2 && matches.allSatisfy { (sample as NSString).substring(with: $0).lowercased() == "žluťoučký" }, "SSH search uses correct UTF-16 ranges with Unicode and case-insensitive matches")
        check(SSHSearch.ranges(in: "Include *.conf", query: "*.conf").count == 1 && SSHSearch.ranges(in: sample, query: "").isEmpty, "SSH search treats punctuation literally and handles an empty query")
        let base = directory.appendingPathComponent("ssh-fixture")
        try FileManager.default.createDirectory(at: base.appendingPathComponent("conf.d"), withIntermediateDirectories: true)
        let root = base.appendingPathComponent("config")
        try "Host primary\nInclude \"conf.d/*.conf\" \"with space.conf\" # comment\n".write(to: root, atomically: true, encoding: .utf8)
        try "Host nested\nInclude config\n".write(to: base.appendingPathComponent("conf.d/a.conf"), atomically: true, encoding: .utf8)
        try "Host spaced\n".write(to: base.appendingPathComponent("with space.conf"), atomically: true, encoding: .utf8)
        var warnings: [String] = []
        let files = SSHConfiguration.files(root: root, warnings: &warnings)
        check(files.count == 3 && warnings.isEmpty, "SSH Include discovery handles quoted paths, directory globs and cycles relative to SSH root")
        let contentHits = SSHSearch.hits(in: files, query: "SPACED")
        check(contentHits.count == 1 && contentHits[0].fileID.hasSuffix("with space.conf") && contentHits[0].line == 1 && contentHits[0].preview == "Host spaced", "SSH search finds contents in an included file and returns its exact row")
        check(SSHSearch.hits(in: [SSHConfiguration.File(url: directory.appendingPathComponent("filename-only-match.conf"), text: "Host alpha\n")], query: "filename-only-match").isEmpty, "SSH search never matches a file name or path")
        let edited = contentHits[0].fileID
        check(SSHSearch.hits(in: files, query: "spaced", editedFile: edited, editedText: "Host changed\n").isEmpty && SSHSearch.hits(in: files, query: "changed", editedFile: edited, editedText: "Host changed\n").count == 1, "SSH search uses unsaved editor text instead of stale file contents")
        let testFile = SSHConfiguration.File(url: directory.appendingPathComponent("multi.conf"), text: "# 🔑\nHost server-one\n  HostName server-two\n")
        let multiple = SSHSearch.hits(in: [testFile], query: "SERVER")
        check(multiple.map(\.line) == [2,3] && multiple.allSatisfy { (testFile.text as NSString).substring(with: $0.range).lowercased() == "server" }, "Cross-file search hits preserve Unicode offsets and line numbers")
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
