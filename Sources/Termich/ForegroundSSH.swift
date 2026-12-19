import Foundation
import Darwin

struct SSHConnectionContext: Equatable {
    var target: String
    var options: [String] = []
    var connection: Connection {
        var identity = target
        func option(_ flag: String) -> String? {
            guard let index = options.lastIndex(of: flag), index + 1 < options.count else { return nil }
            return options[index + 1]
        }
        if let user = option("-l"), !identity.contains("@"), !identity.hasPrefix("ssh://") { identity = user + "@" + identity }
        if let port = option("-p") { identity += ":" + port }
        return Connection(kind: "ssh", target: identity)
    }
    static func parse(_ args: [String]) -> SSHConnectionContext? {
        guard args.count > 1, URL(fileURLWithPath: args[0]).lastPathComponent == "ssh" else { return nil }
        let withArgument = Set("BbcDEeFIiJLlmOoPpQRSWw"), preserved = Set("lp")
        var options: [String] = [], index = 1
        while index < args.count {
            let arg = args[index]
            if arg == "--" { index += 1; break }
            if !arg.hasPrefix("-") { break }
            guard arg != "-" else { return nil }
            let flags = Array(arg.dropFirst())
            for (position, flag) in flags.enumerated() where withArgument.contains(flag) {
                let attached = String(flags.dropFirst(position + 1))
                let value: String
                if attached.isEmpty { index += 1; guard index < args.count else { return nil }; value = args[index] }
                else { value = attached }
                if preserved.contains(flag) { options += ["-" + String(flag), value] }
                break
            }
            index += 1
        }
        guard index < args.count else { return nil }
        let target = args[index]
        guard !target.isEmpty, !target.hasPrefix("-"), target.utf8.count < 1024,
              !target.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return .init(target: target, options: options)
    }
}

/// Kernel metadata of this terminal's foreground job, never a scan of all
/// processes or remote output. Called only after input/output or focus events.
enum ForegroundSSH {
    struct Job { var pid: pid_t; var path: String }
    static func job(fd: Int32) -> Job? {
        guard fd >= 0 else { return nil }
        let pid = tcgetpgrp(fd)
        guard pid > 0 else { return nil }
        var path = [CChar](repeating: 0, count: 4096)
        let count = proc_pidpath(pid, &path, UInt32(path.count))
        guard count > 0 else { return nil }
        return Job(pid: pid, path: String(cString: path))
    }
    static func arguments(pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var bytes = [UInt8](repeating: 0, count: 262144), size = 262144
        let result = bytes.withUnsafeMutableBytes { raw in sysctl(&mib, UInt32(mib.count), raw.baseAddress, &size, nil, 0) }
        guard result == 0, size > 4 else { return nil }
        let argc = Int(bytes[0]) | Int(bytes[1]) << 8 | Int(bytes[2]) << 16 | Int(bytes[3]) << 24
        guard argc > 0, argc <= 4096 else { return nil }
        var i = 4
        while i < size && bytes[i] != 0 { i += 1 }
        while i < size && bytes[i] == 0 { i += 1 }
        var args: [String] = []
        for _ in 0..<argc {
            let start = i
            while i < size && bytes[i] != 0 { i += 1 }
            guard i < size, let value = String(bytes: bytes[start..<i], encoding: .utf8) else { return nil }
            args.append(value); i += 1
        }
        return args // Environment bytes following argv are deliberately ignored.
    }
}
