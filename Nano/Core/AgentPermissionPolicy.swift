import Foundation

/// Claude's `permission_suggestions`: the rules its own prompt offers with
/// "Yes, and don't ask again". Each one is rebuilt from fields checked here,
/// never passed through as received, and only the narrow kinds survive: a
/// rule for a known tool, edits for one session, or a folder. Mode switches
/// past acceptEdits, deny rules, rules that could match a destructive
/// command, and rules saved anywhere but this session or the project's own
/// uncommitted settings are dropped.
enum AgentPermissionScope {
    /// `projectSettings` is left out: it is committed, so a rule there
    /// would apply to everyone who clones the project.
    private static let destinations: Set<String> = ["session", "localSettings"]
    private static let tools: Set<String> = ["Bash", "Edit", "Write", "MultiEdit", "NotebookEdit", "Read", "Glob", "Grep", "WebFetch"]

    /// Only tools that read. Build and test runners are left out: they run
    /// whatever the project's scripts say, and a later commit can change
    /// that under a rule saved today.
    private static let ruleablePrograms: Set<String> = [
        "git", "ls", "pwd", "wc", "cat", "head", "tail", "rg", "grep", "echo", "which",
    ]
    private static let readOnlyGit: Set<String> = [
        "status", "log", "diff", "show", "blame", "describe", "rev-parse", "ls-files", "shortlog", "fetch",
    ]

    /// `localSettingsIgnored` says whether git ignores the project's
    /// `.claude/settings.local.json`. When it doesn't, or can't say, a rule
    /// meant for that file is kept for this session only.
    static func usable(_ raw: Any?, localSettingsIgnored: Bool = false) -> [[String: Any]] {
        guard let list = raw as? [[String: Any]] else { return [] }
        return list.compactMap { rebuilt($0, localSettingsIgnored: localSettingsIgnored) }
    }

    /// True when the folder is a git repository that ignores the local
    /// settings file, or not a repository at all, so the file can't be
    /// committed.
    static func gitIgnoresLocalSettings(in folder: String?) -> Bool {
        guard let folder, FileManager.default.fileExists(atPath: folder) else { return false }
        // Claude writes the file at the repository's root, so ask there.
        // A linked worktree's settings belong to another checkout: not
        // verified here, so session only.
        // One question per call: a folder name can hold a newline.
        func answer(_ option: String) -> String? {
            guard let output = git(["-C", folder, "rev-parse", "--path-format=absolute", option]),
                  output.hasSuffix("\n")
            else { return nil }
            let value = String(output.dropLast())
            return value.isEmpty ? nil : value
        }
        guard let root = answer("--show-toplevel"),
              let gitDir = answer("--git-dir"), gitDir == answer("--git-common-dir")
        else { return false }
        // Exit 0 only: ignored and not tracked.
        return git(["-C", root, "check-ignore", "-q", ".claude/settings.local.json"]) != nil
    }

    /// Standard output of a git command that exited 0, or nil.
    private static func git(_ arguments: [String]) -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private static func rebuilt(_ suggestion: [String: Any], localSettingsIgnored: Bool) -> [String: Any]? {
        guard var destination = suggestion["destination"] as? String, destinations.contains(destination) else {
            return nil
        }
        if destination == "localSettings", !localSettingsIgnored { destination = "session" }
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

    static func safeCommandRule(_ content: String) -> Bool {
        let wildcard = content.hasSuffix(":*")
        let prefix = wildcard ? String(content.dropLast(2)) : content
        guard !prefix.isEmpty, !prefix.contains("*"), !prefix.contains("$"),
              !prefix.contains(where: { ">|<;&`\\\n\r".contains($0) }),
              !AgentCommandRisk.isDestructive(prefix),
              let command = AgentCommandRisk.Command(prefix), !command.wrapped,
              // `./git` would match a program the project ships, not git.
              command.program == prefix.split(separator: " ").first.map(String.init),
              ruleablePrograms.contains(command.program),
              // Options that write a file or run another program.
              !command.args.contains(where: { arg in
                  ["--output", "--pre", "--ext-diff", "--textconv", "--exec", "--upload-pack"].contains { arg == $0 || arg.hasPrefix($0 + "=") }
              })
        else { return false }
        var subcommand = command.args.first ?? ""
        if command.program == "git" {
            guard let git = AgentCommandRisk.gitSubcommand(command.args), git.index == 0,
                  readOnlyGit.contains(git.name)
            else { return false }
            subcommand = git.name
        }
        // An exact command matches only itself. A `prefix:*` rule matches
        // whatever follows, so it needs a program and subcommand with no
        // option that runs another program or writes a file.
        guard wildcard else { return true }
        return command.args.count <= 1 && wildcardAllowed[command.program]?.contains(subcommand) == true
    }

    /// Program → subcommands a `prefix:*` rule may cover. "" is the program
    /// on its own. `go test -exec`, `cargo --config …runner`, `rg --pre` and
    /// `git log --ext-diff` are why the list is this short; they still get
    /// an exact-command rule where the program allows one.
    private static let wildcardAllowed: [String: Set<String>] = [
        "git": ["status"],
        "ls": [""], "pwd": [""], "wc": [""],
    ]

    static func safePathOrDomainRule(_ content: String) -> Bool {
        if content.hasPrefix("domain:") {
            let host = content.dropFirst("domain:".count).lowercased()
            return isPublicHostName(host)
        }
        let path = normalized(content)
        guard !path.isEmpty, !content.hasPrefix("//") else { return false }
        let segments = path.split(separator: "/").map(String.init)
        guard let first = segments.first(where: { $0 != "~" && $0 != "." }), !first.contains("*"),
              !segments.contains(".."),
              !isPrivate(path)
        else { return false }
        // `/src/**` is anchored at the project, so only `~/` reaches out.
        if path.hasPrefix("~/") {
            let named = path.split(separator: "/").map(String.init).prefix { !$0.contains("*") }
            return belowTopLevel(homePath + "/" + named.dropFirst().joined(separator: "/"))
        }
        return true
    }

    private static var homePath: String {
        FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// A folder inside one of home's own folders (`~/Documents/app`, not
    /// `~/Documents`), or at least three levels deep elsewhere
    /// (`/Volumes/Drive/app`, not the whole drive).
    private static func belowTopLevel(_ absolute: String) -> Bool {
        let home = homePath
        if absolute.lowercased().hasPrefix(home.lowercased() + "/") {
            return absolute.dropFirst(home.count + 1).split(separator: "/").count >= 2
        }
        return absolute.split(separator: "/").count >= 3
    }

    /// A named public host: no address literal in any spelling (decimal,
    /// hex, IPv6), no local or internal name, no stray whitespace.
    private static func isPublicHostName(_ host: String) -> Bool {
        let host = host.lowercased()
        guard !host.isEmpty, host.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "." || $0 == "-" })
        else { return false }
        // `127.1`, `2130706433` and `0x7f.1` are all loopback to curl.
        let labels = host.split(separator: ".")
        if labels.allSatisfy({ $0.allSatisfy(\.isNumber) || $0.hasPrefix("0x") }) { return false }
        let local = ["localhost", "local", "internal", "lan", "home", "arpa"]
        return !local.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func normalized(_ path: String) -> String {
        var text = path
        while text.contains("//") { text = text.replacingOccurrences(of: "//", with: "/") }
        while text.contains("/./") { text = text.replacingOccurrences(of: "/./", with: "/") }
        return text
    }

    /// Folders under home that hold keys, or files that run code at login or
    /// configure the agent itself. Matched without case: the disk ignores it.
    private static let privateHomePaths = [
        ".ssh", ".aws", ".gnupg", ".config", ".kube", ".docker", ".claude", ".codex", ".gemini",
        ".netrc", ".npmrc", ".pypirc", ".gitconfig", ".git-credentials",
        ".zshrc", ".zprofile", ".zshenv", ".zlogin", ".bashrc", ".bash_profile", ".profile",
        "library",
    ]
    private static let privateFragments = ["id_rsa", "id_ed25519", "id_ecdsa", ".git/hooks", ".claude/", ".env"]

    private static func isPrivate(_ path: String) -> Bool {
        let lower = path.lowercased()
        if privateFragments.contains(where: { lower.contains($0) }) { return true }
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.resolvingSymlinksInPath().path.lowercased()
        let underHome: Substring? = lower.hasPrefix("~/") ? lower.dropFirst(2)
            : lower.hasPrefix(home + "/") ? lower.dropFirst(home.count + 1) : nil
        guard let rest = underHome else { return false }
        return privateHomePaths.contains { rest == $0 || rest.hasPrefix($0 + "/") }
    }

    private static let systemFolders = ["/system/", "/library/", "/usr/", "/bin/", "/sbin/", "/private/", "/etc/", "/var/", "/applications/"]

    static func safeFolder(_ path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        let resolved = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.resolvingSymlinksInPath().path
        let lower = resolved.lowercased() + "/"
        guard belowTopLevel(resolved), resolved != home, !home.hasPrefix(resolved + "/"),
              !systemFolders.contains(where: { lower.hasPrefix($0) }),
              !isPrivate(resolved)
        else { return nil }
        return resolved
    }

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
/// press to allow, and are never offered "don't ask again".
///
/// It fails closed. A command counts as destructive unless every part of it
/// can be read as a plain program and its words: shell grammar (`( )`,
/// `{ }`, `if`, `for`), a program name with a glob or odd case, a launcher
/// it doesn't know, inline interpreter code, a substitution, or a write
/// outside the project all take the hold. Within readable commands it
/// knows which git, find, rm and SQL forms destroy work.
enum AgentCommandRisk {
    static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "ksh", "tcsh", "csh", "pwsh", "powershell"]
    static let interpreters: Set<String> = shells.union([
        "python", "python3", "node", "ruby", "perl", "php", "osascript", "deno", "bun", "lua", "rscript", "swift", "irb",
    ])
    private static let launchers: Set<String> = [
        "stdbuf", "arch", "xcrun", "setsid", "ionice", "taskpolicy", "busybox", "watch", "chroot", "unbuffer",
        "script", "sandbox-exec", "open", "launchctl", "nsenter", "flock", "parallel", "ssh",
    ]
    private static let shellWords: Set<String> = [
        "if", "then", "else", "elif", "fi", "for", "while", "until", "do", "done", "case", "esac",
        "function", "select", "!", "{", "}", "(", ")", "((", "))", "[[", "]]", "noglob", "nocorrect",
    ]
    private static let maxLength = 64_000

    struct Command {
        /// Lowercased: the disk and the shell's lookup ignore case.
        let program: String
        let args: [String]
        let wrapped: Bool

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
        guard depth < 4, command.count <= maxLength else { return true }
        for marker in ["$(", "`", "<(", ">("] where command.contains(marker) { return true }
        let parts = segments(command)
        guard parts.count <= 200 else { return true }
        return parts.contains { segmentIsDestructive($0, depth: depth) }
    }

    /// Splits on the shell's separators, by unicode scalar so `\r\n` is two
    /// breaks and not one character the split never sees. `2>&1` and `>&2`
    /// are redirections, not background jobs.
    private static func segments(_ command: String) -> [String] {
        var text = command
        for redirect in [">&", "<&", ">|"] { text = text.replacingOccurrences(of: redirect, with: redirect.dropLast() + "") }
        let breaks = Set(";|&\n\r".unicodeScalars)
        var parts: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            if breaks.contains(scalar) {
                parts.append(String(current))
                current = String.UnicodeScalarView()
            } else {
                current.append(scalar)
            }
        }
        parts.append(String(current))
        return parts.filter { !$0.allSatisfy(\.isWhitespace) }
    }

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
            } else if (character == ">" || character == "<"), !current.isEmpty,
                      !current.allSatisfy({ $0.isNumber || $0 == "&" || $0 == ">" || $0 == "<" }) {
                // `x>~/.zshrc` is the word `x` and a redirection.
                words.append(current)
                current = String(character)
                started = true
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

    private static func redirection(_ word: String) -> (operator: String, target: String?)? {
        let digits = word.drop { $0.isNumber || $0 == "&" }
        guard let first = digits.first, first == ">" || first == "<" else { return nil }
        let op = digits.prefix { $0 == ">" || $0 == "<" }
        let target = digits.dropFirst(op.count)
        return (String(op), target.isEmpty ? nil : String(target))
    }

    private static func read(_ segment: String) -> Command? {
        read(segment, writes: nil)
    }

    private static func read(_ segment: String, writes: UnsafeMutablePointer<[String]>?) -> Command? {
        guard var raw = words(segment) else { return nil }
        var words: [String] = []
        var index = 0
        while index < raw.count {
            if let redirect = redirection(raw[index]) {
                var target = redirect.target
                if target == nil, index + 1 < raw.count {
                    target = raw[index + 1]
                    index += 1
                }
                if redirect.operator.hasPrefix(">"), let target { writes?.pointee.append(target) }
                if redirect.operator.hasPrefix("<<") { writes?.pointee.append("<<") }
                index += 1
                continue
            }
            words.append(raw[index])
            index += 1
        }
        raw = words
        var wrapped = false
        while let first = raw.first {
            if shellWords.contains(first) || first.hasPrefix("(") || first.hasPrefix("{") { return nil }
            if first.range(of: #"^[A-Za-z_][A-Za-z0-9_]*=.*$"#, options: .regularExpression) != nil {
                raw.removeFirst()
                wrapped = true
                continue
            }
            guard let options = wrapperOptions[URL(fileURLWithPath: first).lastPathComponent.lowercased()] else { break }
            raw.removeFirst()
            wrapped = true
            while let next = raw.first, next.hasPrefix("-") {
                raw.removeFirst()
                if next == "--" { break }
                if options.flags.contains(next) { continue }
                if options.valued.contains(next) {
                    guard !raw.isEmpty else { return nil }
                    raw.removeFirst()
                    continue
                }
                return nil
            }
            if options.takesDuration {
                guard let duration = raw.first,
                      Double(duration.trimmingCharacters(in: CharacterSet(charactersIn: "smhd"))) != nil
                else { return nil }
                raw.removeFirst()
            }
        }
        guard let first = raw.first else {
            return Command(program: "", args: [], wrapped: wrapped)
        }
        // A glob, brace or `=cmd` in the program name hides which program runs.
        guard !first.contains(where: { "[]?*{}=$~".contains($0) }) else { return nil }
        return Command(
            // `URL` would read `.` as the current folder's name.
            program: first == "." ? "." : URL(fileURLWithPath: first).lastPathComponent.lowercased(),
            args: Array(raw.dropFirst()),
            wrapped: wrapped
        )
    }

    /// Git's subcommand after git's own options (`-C dir`, `--no-pager`), and
    /// where it sits in the arguments: "" when there is none
    /// (`git --version`). Nil when an option isn't known. `-c` is left out
    /// on purpose: `-c alias.x='!cmd'` and `-c core.fsmonitor=cmd` run code.
    static func gitSubcommand(_ args: [String]) -> (name: String, index: Int)? {
        let valued: Set<String> = ["-C", "--git-dir", "--work-tree", "--namespace"]
        let flags: Set<String> = ["--no-pager", "-P", "--paginate", "-p", "--no-replace-objects", "--bare",
                                  "--literal-pathspecs", "--no-optional-locks", "--no-advice",
                                  "--version", "--help", "-h", "--html-path", "--man-path", "--info-path"]
        var index = 0
        while index < args.count {
            let arg = args[index]
            if !arg.hasPrefix("-") { return (arg.lowercased(), index) }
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

    private static func writesOutside(_ target: String) -> Bool {
        if target == "<<" { return false }
        if target.hasPrefix("/dev/null") || target.hasPrefix("/dev/std") || target.hasPrefix("/tmp/") { return false }
        return target.hasPrefix("/") || target.hasPrefix("~") || target.hasPrefix("$")
            || target.split(separator: "/").contains("..")
    }

    private static func segmentIsDestructive(_ segment: String, depth: Int) -> Bool {
        var writes: [String] = []
        guard let command = withUnsafeMutablePointer(to: &writes, { read(segment, writes: $0) }) else { return true }
        if writes.contains(where: writesOutside) { return true }
        if sqlDestroys(segment) { return true }
        let program = command.program
        guard !program.isEmpty else { return false }
        let args = command.args
        let flags = args.filter { $0.hasPrefix("-") }
        func shortFlag(_ letter: Character) -> Bool {
            flags.contains { !$0.hasPrefix("--") && $0.dropFirst().contains(letter) }
        }
        let readsInput = writes.contains("<<") || args.contains("-")
        if shells.contains(program) {
            // `bash -c "…"` runs the string: check it. A shell reading its
            // input (`curl … | sh`) or a script file can't be read here.
            guard !readsInput,
                  let index = args.firstIndex(where: { $0.hasPrefix("-") && !$0.hasPrefix("--") && $0.contains("c") }),
                  index + 1 < args.count
            else { return true }
            return isDestructive(args[index + 1], depth: depth + 1)
        }
        // `swift build -c release`: a SwiftPM subcommand, where `-c` is the
        // configuration, not code.
        let swiftSubcommand = program == "swift" && args.first.map { !$0.hasPrefix("-") } == true
        if interpreters.contains(program), !swiftSubcommand {
            // Inline code in any spelling (`-c`, `-Sc`, `-c'…'`, `-ne`,
            // `--eval=…`), code from input, or the bare REPL.
            let inline = flags.contains { flag in
                if flag.hasPrefix("--") { return flag.hasPrefix("--eval") || flag.hasPrefix("--print") || flag.hasPrefix("--command") }
                return flag.dropFirst().contains { "ceEpr".contains($0) }
            }
            let subcommandRuns = (program == "deno" || program == "bun") && ["eval", "x", "-e"].contains(args.first ?? "")
            return args.isEmpty || readsInput || inline || subcommandRuns
        }
        if launchers.contains(program) { return true }
        switch program {
        case "eval", "source", ".", "exec": return true
        case "awk", "gawk", "nawk", "mawk":
            return args.contains { $0.contains("system") || $0.contains("|") || $0.contains(">") } || readsInput
        case "xargs":
            // Options with values (`-I {}`, `-n 1`) make the inner command
            // unreadable here; only a plain `xargs <command>` is checked.
            guard args.first.map({ !$0.hasPrefix("-") }) == true else { return true }
            return isDestructive(args.joined(separator: " "), depth: depth + 1)
        case "sudo", "doas", "su", "dd", "shred", "diskutil", "truncate", "srm", "mkfs", "kill", "killall", "pkill": return true
        case "curl", "wget":
            let output: Set<String> = ["-o", "--output", "-O", "--output-document", "-P", "--directory-prefix"]
            return args.indices.contains { index in
                let arg = args[index]
                if output.contains(arg) { return index + 1 < args.count && writesOutside(args[index + 1]) }
                if let equals = arg.firstIndex(of: "="), output.contains(String(arg[..<equals])) {
                    return writesOutside(String(arg[arg.index(after: equals)...]))
                }
                return arg.hasPrefix("-o") && arg.count > 2 && writesOutside(String(arg.dropFirst(2)))
            }
        case "rm", "unlink":
            return true
        case "chmod", "chown", "chgrp":
            return shortFlag("R") || flags.contains("--recursive") || args.contains { !$0.hasPrefix("-") && writesOutside($0) }
        case "find":
            return args.contains { ["-delete", "-exec", "-execdir", "-ok", "-okdir", "-fprint", "-fprint0", "-fprintf", "-fls"].contains($0) }
        case "sed":
            return shortFlag("i") || flags.contains { $0.hasPrefix("--in-place") }
        case "tee":
            return args.contains { !$0.hasPrefix("-") && writesOutside($0) }
        case "mv", "cp", "ln", "install", "touch", "mkdir", "ditto", "rsync", "scp", "tar", "unzip", "sort", "patch":
            // Any path or option value outside the project may be written.
            return args.contains { arg in
                if !arg.hasPrefix("-") { return writesOutside(arg) }
                if let equals = arg.firstIndex(of: "=") { return writesOutside(String(arg[arg.index(after: equals)...])) }
                return arg.count > 2 && !arg.hasPrefix("--") && writesOutside(String(arg.dropFirst(2)))
            } || (program == "rsync" && args.contains { $0.hasPrefix("--delete") || $0 == "--remove-source-files" })
        case "npm", "pnpm", "yarn", "bun":
            return args.contains { $0 == "-g" || $0 == "--global" || $0.hasPrefix("--prefix") }
        case "git":
            return gitDestroys(args)
        default:
            return program.hasPrefix("mkfs")
        }
    }

    /// Subcommands read below, plus ones that only read or add history.
    /// Anything else, a user's alias included, takes the hold.
    private static let knownGit: Set<String> = [
        "", "status", "log", "diff", "show", "blame", "describe", "rev-parse", "ls-files", "shortlog", "fetch",
        "pull", "push", "commit", "add", "checkout", "switch", "branch", "merge", "rebase", "reset", "clean",
        "stash", "tag", "init", "clone", "restore", "rm", "mv", "gc", "worktree", "reflog", "update-ref",
        "config", "bisect", "cherry-pick", "revert", "grep", "remote", "submodule", "ls-remote", "rev-list",
        "cat-file", "help", "version", "notes", "format-patch", "am", "apply", "range-diff", "show-ref", "for-each-ref",
    ]

    private static func gitDestroys(_ args: [String]) -> Bool {
        guard let git = gitSubcommand(args), knownGit.contains(git.name) else { return true }
        let rest = Array(args.dropFirst(git.index + 1))
        let flags = rest.filter { $0.hasPrefix("-") }
        let paths = rest.filter { !$0.hasPrefix("-") }
        func short(_ letter: Character) -> Bool {
            flags.contains { !$0.hasPrefix("--") && $0.dropFirst().contains(letter) }
        }
        // Git takes any unambiguous start of a long option: `--forc` is
        // `--force`.
        func long(_ name: String) -> Bool {
            flags.contains { flag in
                let base = flag.split(separator: "=", maxSplits: 1).first.map(String.init) ?? flag
                return base.count >= 4 && base.hasPrefix("--") && name.hasPrefix(base)
            }
        }
        if long("--output") || long("--exec") { return true }
        switch git.name {
        case "push":
            return short("f") || short("d")
                || long("--force") || long("--force-with-lease") || long("--mirror") || long("--delete") || long("--prune")
                || paths.contains { $0.hasPrefix(":") || $0.hasPrefix("+") }
        case "reset": return long("--hard") || long("--merge") || long("--keep")
        case "clean": return short("f") || long("--force")
        case "branch":
            return short("D") || short("f") || long("--force")
                || ((short("d") || long("--delete")) && long("--force"))
        case "checkout":
            // A name can be a branch or a path, and a path discards edits.
            // Only creating a branch is known not to; `git switch` changes
            // branches without the hold. Any other option may name paths
            // (`--pathspec-from-file`) or discard edits.
            let known: Set<String> = ["-b", "-q", "--quiet", "-t", "--track", "--no-track", "--detach", "-"]
            if flags.contains(where: { !known.contains($0) }) || rest.contains("--") { return true }
            if flags.contains("-b") { return false }
            return !paths.isEmpty
        case "switch": return short("f") || long("--force") || long("--discard-changes")
        case "restore":
            // Only unstaging leaves the working tree alone.
            return !(flags.allSatisfy { $0 == "--staged" || $0 == "-S" } && !flags.isEmpty)
        case "rm": return short("r") || short("f") || long("--force") || long("--recursive")
        case "stash": return ["drop", "clear"].contains(paths.first ?? "")
        case "reflog": return ["expire", "delete"].contains(paths.first ?? "")
        case "gc": return long("--prune")
        case "worktree": return paths.first == "remove" && (short("f") || long("--force"))
        case "update-ref": return short("d") || long("--delete")
        case "rebase": return short("x")
        // Settings can point hooks, pagers and editors at any program.
        case "config", "bisect", "submodule", "am", "apply": return true
        case "clone": return paths.dropFirst().contains(where: writesOutside)
        default: return false
        }
    }

    private static func sqlDestroys(_ segment: String) -> Bool {
        let text = segment.uppercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let phrases = ["DROP TABLE", "DROP DATABASE", "DROP SCHEMA", "DROP VIEW", "DROP INDEX", "DROP ROLE", "DROP USER",
                       "TRUNCATE ", "DELETE FROM", "FLUSHALL", "FLUSHDB"]
        return phrases.contains { text.contains($0) }
    }
}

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
        if url == file, NSClassFromString("XCTestCase") != nil { return }
        var entry: [String: Any] = [
            "at": ISO8601DateFormatter().string(from: date),
            "agent": provider,
            "tool": tool,
            "target": String(redacted(loggable(target)).prefix(200)),
            "decision": decision,
        ]
        if let scope { entry["scope"] = String(redacted(scope).prefix(400)) }
        guard var line = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys]) else { return }
        line.append(0x0A)
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let size = (try? manager.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size + line.count > maxBytes { try? manager.removeItem(at: url) }
        if !manager.fileExists(atPath: url.path) {
            manager.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: line)
    }

    /// A web address keeps only its scheme and host: a path or query can be
    /// a reset link or a token no pattern recognises.
    static func loggable(_ target: String) -> String {
        guard let url = URL(string: target), let scheme = url.scheme, let host = url.host,
              ["http", "https"].contains(scheme.lowercased())
        else { return target }
        return "\(scheme)://\(host)"
    }

    /// Blanks before the log cuts to length, so a cut can't separate a
    /// secret from the part that marks it. Past the cap, the last word is
    /// dropped too: it may be a secret cut in half.
    static func redacted(_ text: String) -> String {
        let cap = 20_000
        var result = String(text.prefix(cap))
        if text.count > cap, let space = result.lastIndex(where: \.isWhitespace) {
            result = String(result[..<space]) + " •••"
        } else if text.count > cap {
            return "•••"
        }
        for pattern in redactions {
            result = pattern.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "$1•••"
            )
        }
        return result
    }

    private static let redactions: [NSRegularExpression] = [
        #"(://[^\s/:@"']*:)[^\s/@"']+(?=@)"#,
        // A web address keeps its host: the user part and the path can be
        // a password or a reset link.
        #"(?i)(https?://)[^\s/?#@]*@"#,
        #"(?i)(https?://[^\s/"'?#]+)[/?#]\S*"#,
        #"(?i)((?<![\w-])[\w-]{0,40}(?:token|secret|password|passwd|pwd|api[_-]?key|access[_-]?key|private[_-]?key|auth|cookie|credential)[\w-]{0,40}["']?\s*[:=]\s*)("[^"]*"|'[^']*')"#,
        #"(?i)((?:authorization|x-api-key|api-key|cookie)["']?\s*[:=]\s*["']?(?:bearer\s+|basic\s+|token\s+)?)[^"'\n]+"#,
        #"(?i)(bearer\s+)[^\s"']+"#,
        #"(?i)((?<![\w-])[\w-]{0,40}(?:token|secret|pass|pwd|api[_-]?key|access[_-]?key|private[_-]?key|credential|auth|jwt|session|sid|signature)[\w-]{0,40}["']?\s*[:=]\s*["']?)[^\s"',}]+"#,
        #"(?i)((?:^|\s)--?[\w-]{0,40}(?:token|pass|pwd|secret|key|cookie|credential|user|auth|jwt|session|sid|signature)[\w-]{0,20}[ =])("[^"]*"|'[^']*'|[^\s"']+)"#,
        #"((?:^|\s)-[upb](?: +|(?=[^\s-])))("[^"]*"|'[^']*'|[^\s"']+)"#,
        #"(?i)(_auth(?:token)?\s+)("[^"]*"|'[^']*'|[^\s"']+)"#,
        #"()(?:sk-[A-Za-z0-9_-]{16,}|[sr]k_(?:live|test)_[A-Za-z0-9]{10,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|glpat-[A-Za-z0-9_-]{16,}|npm_[A-Za-z0-9]{30,}|xox[abprs]-[A-Za-z0-9-]{10,}|(?:AKIA|ASIA)[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30,}|eyJ[\w-]{8,}\.[\w-]{8,}\.[\w-]*|hooks\.slack\.com/services/[\w/]+)"#,
    ].map { try! NSRegularExpression(pattern: $0) }
}
