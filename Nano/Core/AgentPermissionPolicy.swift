import Foundation

/// Claude's `permission_suggestions`: the rules its own prompt offers with
/// "Yes, and don't ask again". Each one is rebuilt from fields checked here,
/// never passed through as received, and only the narrow kinds survive: a
/// rule with content (a bare `Bash` would allow every command), edits for
/// one session, or a folder. Mode switches past acceptEdits, deny rules,
/// rules that could match a destructive command, and rules saved anywhere
/// but this session or the project's own uncommitted settings are dropped.
enum AgentPermissionScope {
    /// `projectSettings` is left out: it is committed, so a rule there
    /// would apply to everyone who clones the project.
    private static let destinations: Set<String> = ["session", "localSettings"]
    /// Tools a rule may name. Anything else, including unknown spellings,
    /// gets no "don't ask again".
    private static let tools: Set<String> = ["Bash", "Edit", "Write", "MultiEdit", "NotebookEdit", "Read", "Glob", "Grep", "WebFetch"]
    /// Programs a rule must not start with: they run other code, or a later
    /// argument can make them destroy work.
    private static let unsafePrograms: Set<String> = AgentCommandRisk.interpreters.union([
        "env", "command", "builtin", "exec", "eval", "source", ".",
        "xargs", "parallel", "time", "nice", "nohup", "timeout", "gtimeout", "caffeinate", "sudo", "doas", "su",
        "npx", "bunx",
        "rm", "rmdir", "mv", "cp", "dd", "chmod", "chown", "chgrp", "find", "truncate", "shred", "diskutil",
        "curl", "wget", "ssh", "scp", "rsync", "kill", "killall", "pkill", "launchctl", "defaults",
    ])
    private static let unsafeGitSubcommands: Set<String> = ["push", "reset", "clean", "branch", "checkout", "restore", "rebase", "filter-branch", "gc", "reflog", "update-ref", "config"]

    static func usable(_ raw: Any?) -> [[String: Any]] {
        guard let list = raw as? [[String: Any]] else { return [] }
        return list.compactMap(rebuilt)
    }

    private static func rebuilt(_ suggestion: [String: Any]) -> [String: Any]? {
        guard let destination = suggestion["destination"] as? String, destinations.contains(destination) else {
            return nil
        }
        switch suggestion["type"] as? String {
        case "addRules":
            guard suggestion["behavior"] as? String == "allow",
                  let raw = suggestion["rules"] as? [[String: Any]], !raw.isEmpty
            else { return nil }
            var rules: [[String: String]] = []
            for rule in raw {
                guard let tool = rule["toolName"] as? String, tools.contains(tool),
                      let content = (rule["ruleContent"] as? String)?.trimmingCharacters(in: .whitespaces),
                      !content.isEmpty
                else { return nil }
                if tool == "Bash" {
                    guard safeCommandRule(content) else { return nil }
                } else {
                    guard safePathOrDomainRule(content) else { return nil }
                }
                rules.append(["toolName": tool, "ruleContent": content])
            }
            return ["type": "addRules", "behavior": "allow", "destination": destination, "rules": rules]
        case "setMode":
            guard suggestion["mode"] as? String == "acceptEdits", destination == "session" else { return nil }
            return ["type": "setMode", "mode": "acceptEdits", "destination": "session"]
        case "addDirectories":
            guard let raw = suggestion["directories"] as? [String], !raw.isEmpty else { return nil }
            var folders: [String] = []
            for folder in raw {
                guard let safe = safeFolder(folder) else { return nil }
                folders.append(safe)
            }
            return ["type": "addDirectories", "directories": folders, "destination": destination]
        default:
            return nil
        }
    }

    /// `npm test` or `npm test:*`: a plain command, read the same way the
    /// destructive check reads it, whose program can't run other code or
    /// destroy work whatever follows it.
    static func safeCommandRule(_ content: String) -> Bool {
        let wildcard = content.hasSuffix(":*")
        let prefix = wildcard ? String(content.dropLast(2)) : content
        guard !prefix.isEmpty, !prefix.contains("*"), !prefix.contains("$"),
              !AgentCommandRisk.isDestructive(prefix),
              let command = AgentCommandRisk.Command(prefix), !command.wrapped,
              command.program.allSatisfy({ $0.isLetter || $0.isNumber || "-_.".contains($0) }),
              !unsafePrograms.contains(command.program.lowercased())
        else { return false }
        var subcommand = command.args.first ?? ""
        if command.program == "git" {
            // `git -C dir` and `git -c key=value` are options to git itself;
            // a rule with them is not one a person would recognise.
            guard let git = AgentCommandRisk.gitSubcommand(command.args), git.index == 0, !git.name.isEmpty,
                  !unsafeGitSubcommands.contains(git.name)
            else { return false }
            subcommand = git.name
        }
        // An exact command matches only itself. A `prefix:*` rule matches
        // whatever follows, so it needs a program and subcommand known to
        // only read or build.
        guard wildcard else { return true }
        return command.args.count <= 1 && wildcardAllowed[command.program]?.contains(subcommand) == true
    }

    /// Program → subcommands a `prefix:*` rule may cover. "" is the program
    /// on its own. Only tools with no option that runs another program or
    /// writes a file. `go test -exec`, `go vet -vettool`, `cargo --config
    /// …runner`, `rg --pre` and `git log --ext-diff` rule those out; they
    /// still get an exact-command rule.
    private static let wildcardAllowed: [String: Set<String>] = [
        "npm": ["test"],
        "pnpm": ["test"],
        "yarn": ["test"],
        "swift": ["build", "test"],
        "git": ["status"],
        "ls": [""], "pwd": [""], "wc": [""],
    ]

    /// A file pattern or a fetch domain that names something, not everything,
    /// and not the folders that hold this Mac's keys.
    static func safePathOrDomainRule(_ content: String) -> Bool {
        let broad: Set<String> = ["*", "**", "/**", "//**", "~/**", "~/*", "/*", "./**", "domain:*"]
        guard !broad.contains(content), !content.hasPrefix("//"), !content.hasPrefix("~/") || content.count > 4,
              !content.split(separator: "/").contains(".."),
              !privateFolders.contains(where: { content.hasPrefix($0) })
        else { return false }
        if content.hasPrefix("domain:") {
            let host = content.dropFirst("domain:".count)
            return !host.isEmpty && !host.contains("*")
        }
        return true
    }

    private static let systemFolders = ["/System/", "/Library/", "/usr/", "/bin/", "/sbin/", "/private/", "/etc/", "/var/", "/Applications/"]
    private static let privateFolders = ["~/.ssh", "~/.aws", "~/.gnupg", "~/.config/gh", "~/Library/Keychains"]

    /// A folder below the home folder's own level: not `/`, `~`, `/Users`,
    /// a system folder, or a folder of keys, after `..` and symlinks are
    /// resolved.
    static func safeFolder(_ path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        let resolved = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.resolvingSymlinksInPath().path
        let parts = resolved.split(separator: "/")
        guard parts.count >= 3, resolved != home, !home.hasPrefix(resolved + "/"),
              !systemFolders.contains(where: { resolved.hasPrefix($0) }),
              !privateFolders.contains(where: { resolved.hasPrefix(home + $0.dropFirst()) })
        else { return nil }
        return resolved
    }

    /// A short button label and the exact scope for its tooltip and the log.
    static func describe(_ suggestions: [[String: Any]]) -> (label: String, detail: String)? {
        guard let first = suggestions.first else { return nil }
        let details = suggestions.compactMap(detail)
        guard !details.isEmpty else { return nil }
        let label: String = switch first["type"] as? String {
        case "setMode": String(localized: "Allow all edits")
        case "addDirectories": String(localized: "Allow folder")
        default: String(localized: "Don't ask again")
        }
        return (label, details.joined(separator: "; "))
    }

    private static func detail(_ suggestion: [String: Any]) -> String? {
        let place = placement(suggestion["destination"] as? String)
        switch suggestion["type"] as? String {
        case "addRules":
            let rules = ((suggestion["rules"] as? [[String: String]]) ?? []).compactMap { rule -> String? in
                guard let tool = rule["toolName"], let content = rule["ruleContent"] else { return nil }
                return "\(tool)(\(content))"
            }
            guard !rules.isEmpty else { return nil }
            return String(localized: "Always allow \(rules.joined(separator: ", ")) \(place)")
        case "setMode":
            return String(localized: "Accept every edit \(place)")
        case "addDirectories":
            let folders = (suggestion["directories"] as? [String]) ?? []
            return String(localized: "Allow work in \(folders.joined(separator: ", ")) \(place)")
        default:
            return nil
        }
    }

    private static func placement(_ destination: String?) -> String {
        switch destination {
        case "session": String(localized: "for this session")
        default: String(localized: "in this project")
        }
    }
}

/// Commands that destroy work or reach past the project: these take a held
/// press to allow, and are never offered "don't ask again". Wrappers are
/// unwrapped and checked inside; anything that runs code it can't see
/// (eval, a substitution, a shell reading its input, inline interpreter
/// code) counts as destructive.
enum AgentCommandRisk {
    static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "ksh"]
    /// Programs that run code given to them. Inline code (`python3 -c`,
    /// `node -e`) can't be read here.
    static let interpreters: Set<String> = shells.union([
        "python", "python3", "node", "ruby", "perl", "php", "osascript", "deno", "bun",
    ])
    private static let inlineCodeFlags: Set<String> = ["-c", "-e", "-E", "--eval", "-p", "--print", "-r"]

    /// One segment of a command line, read the way a shell would: quotes
    /// removed, leading assignments and wrappers (`env`, `timeout 10`, …)
    /// stepped over. Nil when it can't be read: an unclosed quote, or a
    /// wrapper option this file doesn't know.
    struct Command {
        let program: String
        let args: [String]
        /// A wrapper or assignment stood in front of the program.
        let wrapped: Bool

        /// Nil for more than one segment (`;`, `&&`, `|`) too.
        init?(_ text: String) {
            let segments = AgentCommandRisk.segments(text)
            guard segments.count == 1, let command = AgentCommandRisk.read(segments[0]) else { return nil }
            self = command
        }

        fileprivate init(program: String, args: [String], wrapped: Bool) {
            self.program = program
            self.args = args
            self.wrapped = wrapped
        }
    }

    static func isDestructive(_ command: String) -> Bool {
        isDestructive(command, depth: 0)
    }

    private static func isDestructive(_ command: String, depth: Int) -> Bool {
        guard depth < 4 else { return true }
        // Code that runs before the command is known.
        if command.contains("$(") || command.contains("`") || command.contains("<(") { return true }
        return segments(command).contains { segmentIsDestructive($0, depth: depth) }
    }

    private static func segments(_ command: String) -> [String] {
        var text = command
        for separator in ["&&", "||", "|&"] { text = text.replacingOccurrences(of: separator, with: "\n") }
        return text.split(whereSeparator: { ";|&\n".contains($0) })
            .map(String.init)
            .filter { !$0.allSatisfy(\.isWhitespace) }
    }

    /// Words of a segment with quotes removed: `"rm" -rf` is still `rm`.
    /// A quote that never closes makes the whole segment unreadable.
    private static func words(_ segment: String) -> [String]? {
        var words: [String] = []
        var current = ""
        var quote: Character?
        var started = false
        for character in segment {
            if let open = quote {
                if character == open { quote = nil } else { current.append(character) }
            } else if character == "\"" || character == "'" {
                quote = character
                started = true
            } else if character.isWhitespace {
                if started || !current.isEmpty { words.append(current) }
                current = ""
                started = false
            } else if character == "\\" {
                continue
            } else {
                current.append(character)
                started = true
            }
        }
        guard quote == nil else { return nil }
        if started || !current.isEmpty { words.append(current) }
        return words
    }

    private struct WrapperOptions {
        var flags: Set<String> = []
        var valued: Set<String> = []
        var takesDuration = false
    }

    /// The options each wrapper takes before the command it runs. `env -S`
    /// is absent on purpose: it splits a string into a command.
    private static let wrapperOptions: [String: WrapperOptions] = [
        "env": .init(flags: ["-i", "-0", "-v", "--ignore-environment", "--null"], valued: ["-u", "-P", "-C", "--unset", "--chdir"]),
        "command": .init(flags: ["-p"]),
        "builtin": .init(),
        "exec": .init(flags: ["-c", "-l"], valued: ["-a"]),
        "time": .init(flags: ["-p", "-l", "-h", "-a"], valued: ["-o"]),
        "nice": .init(valued: ["-n", "--adjustment"]),
        "nohup": .init(),
        "caffeinate": .init(flags: ["-d", "-i", "-m", "-s", "-u"], valued: ["-t", "-w"]),
        "timeout": .init(flags: ["-f", "-p", "-v", "--foreground", "--preserve-status", "--verbose"],
                         valued: ["-s", "-k", "--signal", "--kill-after"], takesDuration: true),
        "gtimeout": .init(flags: ["--foreground", "--preserve-status", "--verbose", "-v"],
                          valued: ["-s", "-k", "--signal", "--kill-after"], takesDuration: true),
    ]

    /// The program a segment runs and its arguments. Each wrapper's options
    /// are read by its own rules; an option it doesn't know makes the
    /// segment unreadable.
    private static func read(_ segment: String) -> Command? {
        guard var words = words(segment) else { return nil }
        var wrapped = false
        while let first = words.first {
            if first.contains("=") && !first.hasPrefix("-") {
                words.removeFirst()
                wrapped = true
                continue
            }
            guard let options = wrapperOptions[URL(fileURLWithPath: first).lastPathComponent] else { break }
            words.removeFirst()
            wrapped = true
            while let next = words.first, next.hasPrefix("-") {
                words.removeFirst()
                if next == "--" { break }
                if options.flags.contains(next) { continue }
                if options.valued.contains(next) {
                    guard !words.isEmpty else { return nil }
                    words.removeFirst()
                    continue
                }
                return nil
            }
            // `timeout 10 cmd`: the duration before the command.
            if options.takesDuration {
                guard let duration = words.first,
                      Double(duration.trimmingCharacters(in: CharacterSet(charactersIn: "smhd"))) != nil
                else { return nil }
                words.removeFirst()
            }
        }
        guard let first = words.first else {
            return Command(program: "", args: [], wrapped: wrapped)
        }
        return Command(
            program: URL(fileURLWithPath: first).lastPathComponent,
            args: Array(words.dropFirst()),
            wrapped: wrapped
        )
    }

    /// Git's subcommand after git's own options (`-C dir`, `-c key=value`,
    /// `--no-pager`), and where it sits in the arguments: "" when there is
    /// none (`git --version`). Nil when an option isn't known.
    static func gitSubcommand(_ args: [String]) -> (name: String, index: Int)? {
        let valued: Set<String> = ["-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path", "--config-env"]
        let flags: Set<String> = ["--no-pager", "-P", "--paginate", "-p", "--no-replace-objects", "--bare",
                                  "--literal-pathspecs", "--no-optional-locks", "--no-advice",
                                  "--version", "--help", "-h", "--html-path", "--man-path", "--info-path"]
        var index = 0
        while index < args.count {
            let arg = args[index]
            if !arg.hasPrefix("-") { return (arg, index) }
            if valued.contains(arg) {
                index += 2
            } else if flags.contains(arg) || valued.contains(where: { arg.hasPrefix($0 + "=") }) {
                index += 1
            } else {
                return nil
            }
        }
        return ("", args.count)
    }

    private static func segmentIsDestructive(_ segment: String, depth: Int) -> Bool {
        guard let command = read(segment) else { return true }
        let program = command.program
        guard !program.isEmpty else { return false }
        // `$CMD`, `${…}`: the program isn't known until the shell runs it.
        guard !program.contains("$") else { return true }
        let args = command.args
        let flags = args.filter { $0.hasPrefix("-") }
        func shortFlag(_ letter: Character) -> Bool {
            flags.contains { !$0.hasPrefix("--") && $0.dropFirst().contains(letter) }
        }
        if shells.contains(program) {
            // `bash -c "…"` runs the string: check it. A shell reading its
            // input (`curl … | sh`) or a script file can't be read here.
            guard let index = args.firstIndex(where: { $0.hasPrefix("-") && !$0.hasPrefix("--") && $0.contains("c") }),
                  index + 1 < args.count
            else { return true }
            return isDestructive(args[index + 1], depth: depth + 1)
        }
        if interpreters.contains(program) {
            return args.isEmpty || args.contains(where: inlineCodeFlags.contains)
        }
        switch program {
        case "eval", "source", ".": return true
        case "xargs", "parallel":
            // Options with values (`-I {}`, `-n 1`) make the inner command
            // unreadable here; only a plain `xargs <command>` is checked.
            guard args.first.map({ !$0.hasPrefix("-") }) == true else { return true }
            return isDestructive(args.joined(separator: " "), depth: depth + 1)
        case "sudo", "doas", "su", "dd", "shred", "diskutil", "truncate", "srm": return true
        case "rm":
            return shortFlag("r") || shortFlag("R") || flags.contains("--recursive")
        case "chmod", "chown", "chgrp":
            return shortFlag("R") || flags.contains("--recursive")
        case "find":
            return args.contains("-delete") || args.contains("-exec") || args.contains("-execdir")
        case "git":
            guard let git = gitSubcommand(args) else { return true }
            let rest = Array(args.dropFirst(git.index + 1))
            let subFlags = rest.filter { $0.hasPrefix("-") }
            func subShort(_ letter: Character) -> Bool {
                subFlags.contains { !$0.hasPrefix("--") && $0.dropFirst().contains(letter) }
            }
            switch git.name {
            case "push":
                return subFlags.contains { $0 == "-f" || $0 == "--force" || $0.hasPrefix("--force-with-lease") || $0 == "--mirror" || $0 == "--delete" || $0 == "-d" }
                    || rest.contains { $0.hasPrefix(":") || $0.hasPrefix("+") }
            case "reset": return subFlags.contains("--hard")
            case "clean": return subShort("f") || subFlags.contains("--force")
            case "branch": return subShort("D")
            case "checkout", "restore": return rest.contains(".") || rest.contains("--")
            default: return false
            }
        default:
            if program.hasPrefix("mkfs") { return true }
        }
        let upper = segment.uppercased()
        return upper.contains("DROP TABLE") || upper.contains("DROP DATABASE")
            || upper.contains("DROP SCHEMA") || upper.contains("TRUNCATE TABLE")
    }
}

/// Every answer Nano gives a permission card, one JSON line each, kept on
/// this Mac only and readable by this account alone. Tokens are blanked
/// before writing, and the file is started over once it passes 1 MB.
/// Off with `agents.decisionLog` set to false.
enum AgentDecisionLog {
    static let defaultsKey = "agents.decisionLog"
    static let maxBytes = 1_000_000

    static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nano/decisions.jsonl")
    }

    static func record(provider: String, tool: String, target: String, decision: String, scope: String?,
                       at date: Date = Date(), to url: URL = file, defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: defaultsKey) as? Bool ?? true else { return }
        // The test host shares this Mac's Application Support; its answers
        // are not the user's.
        if url == file, NSClassFromString("XCTestCase") != nil { return }
        var entry: [String: Any] = [
            "at": ISO8601DateFormatter().string(from: date),
            "agent": provider,
            "tool": tool,
            "target": String(redacted(target).prefix(200)),
            "decision": decision,
        ]
        if let scope { entry["scope"] = scope }
        guard var line = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys]) else { return }
        line.append(0x0A)
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let size = (try? manager.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size + line.count > maxBytes { try? manager.removeItem(at: url) }
        if !manager.fileExists(atPath: url.path) {
            manager.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: line)
    }

    /// Blanks what looks like a credential: `Authorization:` and `Bearer`
    /// values, `--token x` and `KEY=value` where the name says secret, and
    /// well-known token shapes.
    static func redacted(_ text: String) -> String {
        var result = text
        for pattern in redactions {
            result = pattern.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "$1•••"
            )
        }
        return result
    }

    private static let redactions: [NSRegularExpression] = [
        #"(?i)((?:authorization|x-api-key|api-key|cookie)\s*[:=]\s*(?:bearer\s+|basic\s+|token\s+)?)[^\s"']+"#,
        #"(?i)(bearer\s+)[^\s"']+"#,
        #"(?i)(\b[\w-]*(?:token|secret|password|passwd|pwd|api[_-]?key|access[_-]?key|private[_-]?key)[\w-]*\s*[=:]\s*["']?)[^\s"']+"#,
        #"(?i)(--?(?:token|password|secret|api-key|key)[ =]["']?)[^\s"']+"#,
        #"()\b(?:sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,})"#,
    ].map { try! NSRegularExpression(pattern: $0) }
}
