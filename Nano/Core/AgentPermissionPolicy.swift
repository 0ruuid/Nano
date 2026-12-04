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
        "git", "ls", "pwd", "wc", "cat", "head", "tail", "rg", "grep", "which",
    ]
    private static let readOnlyGit: Set<String> = [
        "status", "log", "diff", "show", "blame", "describe", "rev-parse", "ls-files", "shortlog",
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
        // Braces, `=(…)` and zsh's `?(e:…)` expand or run something.
        guard !prefix.isEmpty, prefix.count <= 1_000, !prefix.contains("*"), !prefix.contains("$"),
              !prefix.contains(where: { ">|<;&`\\\n\r{}()?[]!".contains($0) }),
              !AgentCommandRisk.isDestructive(prefix),
              let command = AgentCommandRisk.Command(prefix), !command.wrapped,
              // `./git` would match a program the project ships, not git.
              command.program == prefix.split(separator: " ").first.map(String.init),
              ruleablePrograms.contains(command.program),
              command.args.allSatisfy(staysInProject)
        else { return false }
        var subcommand = command.args.first ?? ""
        if command.program == "git" {
            guard let git = AgentCommandRisk.gitSubcommand(command.args), git.index == 0,
                  readOnlyGit.contains(git.name), command.args.first == git.name,
                  // Git accepts any start of an option (`--upl` is
                  // `--upload-pack`), so only whole options known to read.
                  command.args.dropFirst().allSatisfy({ !$0.hasPrefix("--") || readingGitOptions.contains(String($0.prefix { $0 != "=" })) })
            else { return false }
            subcommand = git.name
        } else if command.args.contains(where: { arg in
            // Options that write a file, run another program, or open
            // compressed files with one.
            arg.hasPrefix("-") && ["pre", "bin", "exec", "pager", "output", "command", "cmd", "hook", "config", "zip", "follow",
                                   "hidden", "ignore"]
                .contains { arg.lowercased().contains($0) } || arg == "-z"
                // rg `-u` searches hidden and ignored files; `-L` follows links.
                || (["rg", "grep"].contains(command.program) && arg.hasPrefix("-") && !arg.hasPrefix("--")
                    && arg.dropFirst().contains { $0 == "u" || $0 == "L" })
        }) {
            return false
        }
        // An exact command matches only itself. A `prefix:*` rule matches
        // whatever follows, so it needs a program and subcommand with no
        // option that runs another program or writes a file.
        guard wildcard else { return true }
        return command.args.count <= 1 && wildcardAllowed[command.program]?.contains(subcommand) == true
    }

    private static let readingGitOptions: Set<String> = [
        "--oneline", "--stat", "--shortstat", "--numstat", "--summary", "--short", "--porcelain", "--name-only",
        "--name-status", "--cached", "--staged", "--graph", "--decorate", "--all", "--no-color", "--color",
        "--abbrev-commit", "--pretty", "--format", "--patch", "--no-patch", "--branch", "--max-count", "--since",
        "--until", "--author", "--reverse", "--first-parent", "--merges", "--no-merges", "--word-diff",
        "--untracked-files", "--ignored", "--show-toplevel", "--abbrev-ref", "--verify", "--is-inside-work-tree",
        "--count", "--tags", "--long", "--dry-run", "--quiet", "--verbose",
    ]

    /// A word of a saved command: no home, absolute path, climb or hidden
    /// file, in the word itself or an option's value.
    private static func staysInProject(_ word: String) -> Bool {
        // `--file=x` and `-fx` both carry a value.
        let value = !word.hasPrefix("-") ? word
            : word.contains("=") ? String(word.drop { $0 != "=" }.dropFirst())
            : word.hasPrefix("--") ? "" : String(word.dropFirst(2))
        if value.isEmpty { return true }
        if value.hasPrefix("/") || value.hasPrefix("~") || value.contains("$") { return false }
        return !value.split(separator: "/").contains { $0 == ".." || ($0.hasPrefix(".") && $0 != ".") }
    }

    /// Program → subcommands a `prefix:*` rule may cover. "" is the program
    /// on its own. `go test -exec`, `cargo --config …runner`, `rg --pre` and
    /// `git log --ext-diff` are why the list is this short; they still get
    /// an exact-command rule where the program allows one.
    private static let wildcardAllowed: [String: Set<String>] = [
        "git": ["status"],
        "pwd": [""],
    ]

    static func safePathOrDomainRule(_ content: String) -> Bool {
        if content.hasPrefix("domain:") {
            let host = content.dropFirst("domain:".count).lowercased()
            return isPublicHostName(host)
        }
        guard content.count <= 1_000 else { return false }
        var path = normalized(content)
        while path.hasSuffix("/.") { path.removeLast(2) }
        // A bare name matches at any depth: `config` is `.git/config` too.
        guard !path.isEmpty, !content.hasPrefix("//"), path.contains("/") else { return false }
        // Plain names only, with `/**` or `/*` at the end at most. Any other
        // glob (`.en[v]`, `hook?`) can match what the checks below refuse,
        // and a hidden folder anywhere (`.git`, `.claude`, `.vscode`) holds
        // settings that run code.
        var plain = Substring(path)
        for tail in ["/**", "/*"] where plain.hasSuffix(tail) {
            plain = plain.dropLast(tail.count)
            break
        }
        let named = plain.split(separator: "/")
        guard plain.allSatisfy({ $0.isLetter || $0.isNumber || " -_.+@/~".contains($0) }),
              !named.contains(where: { $0 == ".." || ($0.hasPrefix(".") && $0 != ".") }),
              !named.dropFirst().contains(where: { $0.hasPrefix("~") }),
              named.first.map({ !$0.hasPrefix("~") || $0 == "~" }) ?? true
        else { return false }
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
        // Two or more labels, none empty (`localhost.`, `.foo`, `a..b`), a
        // letter TLD, and no all-digit label: `127.1`, `2130706433` and
        // `10.0.0.1.nip.io` all reach a private address.
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, !labels.contains(where: \.isEmpty),
              let tld = labels.last, tld.count >= 2, tld.allSatisfy(\.isLetter),
              labels.filter({ $0.allSatisfy(\.isNumber) }).count < 2,
              !labels.contains(where: { $0.hasPrefix("0x") || $0.hasPrefix("-") })
        else { return false }
        let local = [
            "localhost", "local", "internal", "lan", "home", "arpa", "localdomain", "corp", "intranet", "private",
            "test", "invalid", "example", "box", "svc", "cluster", "nip.io", "sslip.io", "xip.io", "localtest.me", "lvh.me",
            "ts.net", "local.gd", "vcap.me", "traefik.me", "nip.direct", "mshome.net", "docker", "consul", "gateway",
            "router", "workgroup", "intra",
        ]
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
        "script", "sandbox-exec", "open", "launchctl", "nsenter", "flock", "parallel", "ssh", "sftp",
        // Editors and tools that run a command given in their arguments.
        "vi", "vim", "nvim", "ex", "ed", "emacs", "expect", "trap", "coproc", "repeat",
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
        /// Names set before the program (`GIT_PAGER=x git log`).
        var environment: [String] = []

        init?(_ text: String) {
            let segments = AgentCommandRisk.segments(text)
            guard segments.count == 1, let command = AgentCommandRisk.read(segments[0]) else { return nil }
            self = command
        }

        fileprivate init(program: String, args: [String], wrapped: Bool, environment: [String] = []) {
            self.program = program
            self.args = args
            self.wrapped = wrapped
            self.environment = environment
        }
    }

    static func isDestructive(_ command: String) -> Bool {
        isDestructive(command, depth: 0)
    }

    private static func isDestructive(_ command: String, depth: Int) -> Bool {
        guard depth < 4, command.count <= maxLength else { return true }
        let command = withoutHeredocBodies(command)
        // `$'…'` reads `\'` as a quote where the splitter below doesn't, and
        // zsh runs `=(cmd)` and glob qualifiers like `*(e:'cmd':)`.
        if command.contains("$'") { return true }
        if ["=(", "*(", "?("].contains(where: { withoutQuotes(command, double: true).contains($0) }) { return true }
        // Single quotes keep a backtick or `$(` as text.
        let expanding = withoutQuotes(command, double: false)
        for marker in ["$(", "`", "<(", ">("] where expanding.contains(marker) { return true }
        if pipedIntoInterpreter.firstMatch(in: command, range: NSRange(command.startIndex..., in: command)) != nil {
            return true
        }
        let parts = segments(command)
        guard parts.count <= 200 else { return true }
        // After `cd ~`, every relative path below points outside the project.
        if parts.count > 1, parts.contains(where: { part in
            guard let step = read(part), ["cd", "pushd"].contains(step.program) else { return false }
            return step.args.first(where: { !$0.hasPrefix("-") || $0 == "-" }).map { $0 == "-" || writesOutside($0) } ?? true
        }) { return true }
        return parts.contains { segmentIsDestructive($0, depth: depth) }
    }

    /// Heredoc bodies are input, not commands. A body with a quoted
    /// delimiter expands nothing, so it goes; so does an unquoted one with
    /// no substitution in it. `"$(cat <<'EOF' … EOF)"`, the usual way agents
    /// write a commit message, becomes plain text. Walked by hand: a regex
    /// here was quadratic on blank lines.
    static func withoutHeredocBodies(_ command: String) -> String {
        var text = command
        var from = text.startIndex
        for _ in 0..<20 {
            guard let start = text.range(of: "<<", range: from..<text.endIndex) else { break }
            var cursor = start.upperBound
            if cursor < text.endIndex, text[cursor] == "<" { from = text.index(after: cursor); continue }
            let tabs = cursor < text.endIndex && text[cursor] == "-"
            if tabs { cursor = text.index(after: cursor) }
            while cursor < text.endIndex, text[cursor] == " " { cursor = text.index(after: cursor) }
            let quoted = cursor < text.endIndex && (text[cursor] == "'" || text[cursor] == "\"")
            if quoted { cursor = text.index(after: cursor) }
            let nameStart = cursor
            while cursor < text.endIndex, text[cursor].isLetter || text[cursor].isNumber || text[cursor] == "_" {
                cursor = text.index(after: cursor)
            }
            let name = text[nameStart..<cursor]
            guard !name.isEmpty, let lineEnd = text[cursor...].firstIndex(of: "\n") else { break }
            let bodyStart = text.index(after: lineEnd)
            var lineStart = bodyStart
            var close: Range<String.Index>?
            while true {
                let end = text[lineStart...].firstIndex(of: "\n") ?? text.endIndex
                let line = text[lineStart..<end]
                if (tabs ? line.drop { $0 == "\t" } : line) == name { close = lineStart..<end; break }
                guard end < text.endIndex else { break }
                lineStart = text.index(after: end)
            }
            guard let close else { break }
            let body = text[bodyStart..<close.lowerBound]
            if !quoted, body.contains("$(") || body.contains("`") || body.contains("<(") {
                from = close.upperBound
                continue
            }
            var replaced = bodyStart..<close.upperBound
            var replacement = ""
            // The whole `$(cat <<'X' … X)` is literal text.
            if quoted, text[..<start.lowerBound].hasSuffix("$(cat ") {
                var after = close.upperBound
                while after < text.endIndex, text[after].isWhitespace { after = text.index(after: after) }
                if after < text.endIndex, text[after] == ")" {
                    replaced = text.index(start.lowerBound, offsetBy: -6)..<text.index(after: after)
                    replacement = "text"
                }
            }
            let offset = text.distance(from: text.startIndex, to: replaced.lowerBound) + replacement.count
            text.replaceSubrange(replaced, with: replacement)
            from = text.index(text.startIndex, offsetBy: offset)
        }
        return text
    }

    /// The command with single-quoted text removed, and double-quoted text
    /// too when `double` is set.
    private static func withoutQuotes(_ command: String, double: Bool) -> String {
        var result = ""
        var inSingle = false
        var inDouble = false
        var escaped = false
        for character in command {
            if escaped { escaped = false; if !inSingle { result.append(character) }; continue }
            if character == "\\", !inSingle { escaped = true; result.append(character); continue }
            if character == "'", !inDouble { inSingle.toggle(); continue }
            if character == "\"", !inSingle { inDouble.toggle(); if double { continue } }
            if !inSingle, !(double && inDouble) { result.append(character) }
        }
        return result
    }

    /// `curl … | python3 /dev/stdin` runs whatever arrives, whatever the
    /// interpreter's options say.
    private static let pipedIntoInterpreter = try! NSRegularExpression(
        pattern: #"(?<!\|)\|(?!\|)\s*(?:(?:env|command|exec|nohup|nice|time|sudo)\s+(?:-[^\s|;&]+\s+)*)*(?:[^\s|;&]*/)?(?:python[\d.]*|node|ruby|perl|php|deno|bun|lua|osascript|swift|sh|bash|zsh|dash|fish|ksh|pwsh)(?!\s+-m\s)(?:\s|$)"#,
        options: [.caseInsensitive]
    )

    /// Splits on the shell's separators, by unicode scalar so `\r\n` is two
    /// breaks and not one character the split never sees. `2>&1` and `>&2`
    /// are redirections, not background jobs.
    private static func segments(_ command: String) -> [String] {
        var text = command
        for redirect in [">&", "<&", ">|"] { text = text.replacingOccurrences(of: redirect, with: redirect.dropLast() + "") }
        let breaks = Set(";|&\n\r".unicodeScalars)
        var parts: [String] = []
        var current = String.UnicodeScalarView()
        // A separator inside quotes is text: `git commit -m "a; b"`.
        var quote: Unicode.Scalar?
        var escaped = false
        for scalar in text.unicodeScalars {
            if escaped {
                escaped = false
                current.append(scalar)
            } else if scalar == "\\", quote != "'" {
                escaped = true
                current.append(scalar)
            } else if let open = quote {
                if scalar == open { quote = nil }
                current.append(scalar)
            } else if scalar == "'" || scalar == "\"" {
                quote = scalar
                current.append(scalar)
            } else if breaks.contains(scalar) {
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
        var environment: [String] = []
        while let first = raw.first {
            if shellWords.contains(first) || first.hasPrefix("(") || first.hasPrefix("{") { return nil }
            if first.range(of: #"^[A-Za-z_][A-Za-z0-9_]*=.*$"#, options: .regularExpression) != nil {
                environment.append(String(first.prefix { $0 != "=" }))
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
            return Command(program: "", args: [], wrapped: wrapped, environment: environment)
        }
        // A glob, brace or `=cmd` in the program name hides which program runs.
        guard first == "[" || !first.contains(where: { "[]?*{}=$~".contains($0) }) else { return nil }
        return Command(
            // `URL` would read `.` as the current folder's name.
            program: first == "." ? "." : URL(fileURLWithPath: first).lastPathComponent.lowercased(),
            args: Array(raw.dropFirst()),
            wrapped: wrapped,
            environment: environment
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
        let climbs = target.split(separator: "/").contains("..")
        // A brace can expand to any path: `{~/.zshrc,b}`. Each choice is
        // read as its own path; `src/{a,b}` and `x.json{,.bak}` stay in.
        if let open = target.firstIndex(of: "{") {
            guard let shut = target[open...].firstIndex(of: "}"),
                  !target[target.index(after: open)...].dropFirst().contains("{")
            else { return true }
            let head = target[..<open]
            let tail = target[target.index(after: shut)...]
            return target[target.index(after: open)..<shut].split(separator: ",", omittingEmptySubsequences: false)
                .contains { writesOutside(String(head + $0 + tail)) }
        }
        if !climbs, ["/dev/null", "/dev/std", "/tmp/", "$TMPDIR/", "${TMPDIR}/"].contains(where: { target.hasPrefix($0) }) {
            return false
        }
        return target.hasPrefix("/") || target.hasPrefix("~") || target.hasPrefix("$") || climbs
    }

    private static func segmentIsDestructive(_ segment: String, depth: Int) -> Bool {
        var writes: [String] = []
        guard let command = withUnsafeMutablePointer(to: &writes, { read(segment, writes: $0) }) else { return true }
        if writes.contains(where: writesOutside) { return true }
        // `GIT_PAGER`, `PATH`, `NODE_OPTIONS`, `DYLD_*` and many more run
        // code of their choosing. Only names known to be inert pass.
        if command.environment.contains(where: runsCode) { return true }
        let program = command.program
        guard !program.isEmpty else { return false }
        if databaseClients.contains(program) || command.args.contains(where: { databaseClients.contains($0.lowercased()) }),
           sqlDestroys(segment) { return true }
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
        if ["npm", "pnpm", "yarn", "bun"].contains(program), args.prefix(while: { $0 != "--" }).contains(where: { ($0.hasPrefix("-") && !$0.hasPrefix("--") && $0.contains("g"))
            || $0 == "--global" || $0.hasPrefix("--prefix") || $0.hasPrefix("--location") || $0 == "global" || $0 == "prefix" }) {
            return true
        }
        let swiftSubcommand = program == "swift" && args.first.map { !$0.hasPrefix("-") } == true
        if interpreters.contains(program), !swiftSubcommand {
            // Inline code in any spelling (`-c`, `-Sc`, `-c'…'`, `-ne`,
            // `--eval=…`), code from input, or the bare REPL.
            // Only the interpreter's own options: the script's (`x.py -c a`)
            // and a module's (`-m pytest -rA`) come after.
            let own = args.prefix { $0.hasPrefix("-") && $0 != "-m" && $0 != "-" }
            let inline = own.contains { flag in
                if flag.hasPrefix("--") { return flag.hasPrefix("--eval") || flag.hasPrefix("--print") || flag.hasPrefix("--command") }
                return flag.dropFirst().contains { "ceEpr".contains($0) }
            }
            let subcommandRuns = (program == "deno" || program == "bun") && ["eval", "x", "-e"].contains(args.first ?? "")
            return args.isEmpty || readsInput || inline || subcommandRuns
        }
        if program == "xcrun", let tool = args.first, !tool.hasPrefix("-") {
            return isDestructive(args.joined(separator: " "), depth: depth + 1)
        }
        if program == "open", !args.isEmpty, args.allSatisfy({ $0.hasPrefix("https://") || $0.hasPrefix("http://") }) {
            return false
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
        case "kill":
            // `kill -0` only asks whether a process exists.
            return args.first != "-0"
        case "sudo", "doas", "su", "dd", "shred", "diskutil", "truncate", "srm", "mkfs", "killall", "pkill": return true
        case "curl", "wget":
            // Sending a local file out, or a wget command, holds wherever.
            if args.contains(where: { ["-T", "--upload-file", "--post-file", "--body-file", "-e", "--execute"].contains($0)
                || $0.hasPrefix("@") || $0.contains("=@") || $0.hasPrefix("--upload-file=") || $0.hasPrefix("--post-file=") }) {
                return true
            }
            let output: Set<String> = [
                "-o", "--output", "-O", "--output-document", "-P", "--directory-prefix", "--output-dir", "-D", "--dump-header",
                "-c", "--cookie-jar", "--trace", "--trace-ascii", "--stderr", "--libcurl", "--etag-save", "--hsts", "--alt-svc",
                "-a", "--append-output", "--output-file",
            ]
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
            // `w file` writes and `e` runs a command, from inside the script.
            return shortFlag("i") || flags.contains { $0.hasPrefix("--in-place") }
                || args.contains { $0.range(of: #"(^|[;{}/\n\s\d$])[wWe](\s|$)"#, options: .regularExpression) != nil }
        case "tee":
            return args.contains { !$0.hasPrefix("-") && writesOutside($0) }
        case "mv", "cp", "ln", "install", "touch", "mkdir", "rmdir", "ditto", "rsync", "scp", "tar", "unzip", "sort", "patch":
            // `host:path` copies the project off this Mac; `-e` picks the
            // program rsync runs.
            if (program == "rsync" || program == "scp"),
               args.contains(where: { $0 == "-e" || $0.hasPrefix("--rsh") || $0.hasPrefix("-e")
                   || (!$0.hasPrefix("-") && !$0.hasPrefix("/") && !$0.hasPrefix(".") && $0.contains(":")) }) {
                return true
            }
            // A link points anywhere; only where it's made is written.
            if program == "ln" { return args.last(where: { !$0.hasPrefix("-") }).map(writesOutside) ?? true }
            if program == "sort" {
                return args.indices.contains { index in
                    let arg = args[index]
                    if arg == "-o" || arg == "--output" { return index + 1 < args.count && writesOutside(args[index + 1]) }
                    if arg.hasPrefix("--output=") { return writesOutside(String(arg.dropFirst(9))) }
                    return arg.hasPrefix("-o") && arg.count > 2 && writesOutside(String(arg.dropFirst(2)))
                }
            }
            // Any path or option value outside the project may be written.
            return args.contains { arg in
                if !arg.hasPrefix("-") { return writesOutside(arg) }
                if let equals = arg.firstIndex(of: "=") { return writesOutside(String(arg[arg.index(after: equals)...])) }
                return arg.count > 2 && !arg.hasPrefix("--") && writesOutside(String(arg.dropFirst(2)))
            } || (program == "rsync" && args.contains { $0.hasPrefix("--del") || $0.hasPrefix("--remove") })
        case "git":
            return gitDestroys(args)
        case "dropdb", "dropuser", "trash":
            return true
        default:
            return program.hasPrefix("mkfs") || holdsSubcommand(program, args)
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
        "merge-base", "symbolic-ref", "ls-tree", "check-ignore", "var", "count-objects", "lfs",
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
                return base.count >= 3 && base.hasPrefix("--") && name.hasPrefix(base)
            }
        }
        if long("--output") || long("--exec") || long("--upload-pack") || long("--receive-pack") { return true }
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
        case "switch": return short("f") || short("C") || long("--force") || long("--force-create") || long("--discard-changes")
        case "restore":
            // Only unstaging leaves the working tree alone.
            return !(flags.allSatisfy { $0 == "--staged" || $0 == "-S" } && !flags.isEmpty)
        case "rm": return short("r") || short("f") || long("--force") || long("--recursive")
        case "stash": return ["drop", "clear"].contains(paths.first ?? "")
        case "reflog": return ["expire", "delete"].contains(paths.first ?? "")
        case "gc": return long("--prune")
        case "worktree":
            return (paths.first == "remove" && (short("f") || long("--force")))
                || (paths.first == "add" && paths.dropFirst().contains(where: writesOutside))
        case "update-ref": return true
        case "rebase": return short("x")
        case "fetch", "pull":
            return short("f") || long("--force") || paths.contains { $0.hasPrefix("+") || $0.contains(":+") }
        case "remote": return ["remove", "rm", "set-url", "prune"].contains(paths.first ?? "")
        case "symbolic-ref": return paths.count > 1 || short("d") || long("--delete")
        case "clone", "ls-remote":
            return short("u") || paths.dropFirst().contains(where: writesOutside)
        case "grep": return short("O") || long("--open-files-in-pager")
        case "tag": return short("d") || short("f") || long("--delete") || long("--force")
        case "init": return paths.contains(where: writesOutside)
        case "format-patch":
            return short("o") || long("--output-directory")
        // Settings can point hooks, pagers and editors at any program.
        case "config":
            // Reading a value is fine; anything that sets one is not.
            let reads: Set<String> = ["--get", "--get-all", "--get-regexp", "--list", "-l", "--show-origin", "--local", "--global", "--null", "-z"]
            return !(flags.contains { ["--get", "--get-all", "--get-regexp", "--list", "-l"].contains($0) } && flags.allSatisfy(reads.contains))
        case "bisect", "submodule", "am", "apply": return true
        default: return false
        }
    }

    /// Only a database client runs SQL; elsewhere "delete from" is just
    /// words, as in a commit message.
    private static let databaseClients: Set<String> = [
        "psql", "mysql", "mariadb", "sqlite3", "sqlite", "mongosh", "mongo", "redis-cli", "clickhouse", "clickhouse-client",
        "duckdb", "cockroach", "sqlcmd",
    ]

    /// Any write, or a client command that runs a shell (`.shell`, `\!`).
    private static func sqlDestroys(_ segment: String) -> Bool {
        let text = segment.lowercased()
        let words = ["drop", "delete", "truncate", "alter", "update", "insert", "flush", "replace", "grant", "revoke",
                     ".shell", ".system", "\\!", "system(", "copy", "attach", "load_extension"]
        return words.contains { text.contains($0) }
    }

    /// A variable some program reads as code, a program to run, or where
    /// to find either. Inert names (`NODE_ENV`, `CI`) and plain settings
    /// (`API_URL`, `NEXT_PUBLIC_X`) pass.
    private static func runsCode(_ name: String) -> Bool {
        let name = name.uppercased()
        if inertEnvironment.contains(name) || name.hasPrefix("LC_") { return false }
        if ["GIT_", "DYLD_", "LD_", "NPM_CONFIG_", "PYTHON", "RUBY", "PERL", "NODE_", "BASH_", "ZDOTDIR", "JAVA_", "CARGO_",
            "RUSTC", "GOROOT", "GOPATH", "ENV"].contains(where: { name.hasPrefix($0) }) { return true }
        return ["PATH", "OPTION", "OPT", "COMMAND", "CMD", "EDITOR", "PAGER", "VISUAL", "SHELL", "ASKPASS", "BROWSER",
                "HOME", "PRELOAD", "HOOK", "EXEC", "PROMPT", "PLUGIN", "LIB", "INCLUDE", "SSH"].contains { name.contains($0) }
    }

    private static let inertEnvironment: Set<String> = [
        "CI", "NODE_ENV", "RAILS_ENV", "RACK_ENV", "RUST_LOG", "RUST_BACKTRACE", "DEBUG", "LANG", "LANGUAGE", "TZ",
        "FORCE_COLOR", "NO_COLOR", "TERM", "COLUMNS", "LINES", "PORT", "HOST", "VERBOSE", "LOG_LEVEL",
        "PYTHONUNBUFFERED", "PYTHONDONTWRITEBYTECODE", "GOFLAGS", "CGO_ENABLED", "GOOS", "GOARCH",
    ]

    /// Programs whose named subcommands delete, publish or tear down.
    /// `aws s3 rm`, `kubectl delete`, `terraform destroy`, `npm publish`.
    private static let destructiveSubcommands: [String: Set<String>] = [
        "docker": ["rm", "rmi", "prune", "kill", "down"], "podman": ["rm", "rmi", "prune", "kill", "down"],
        // Runners: the tool they start is named in their arguments.
        "npx": runnerWords, "bunx": runnerWords, "uvx": runnerWords, "bundle": runnerWords,
        "kubectl": ["delete", "drain", "replace"], "helm": ["uninstall", "delete"],
        "terraform": ["destroy", "-destroy"], "tofu": ["destroy", "-destroy"], "pulumi": ["destroy"],
        "aws": ["rm", "rb", "delete", "terminate", "--delete"], "gcloud": ["delete"], "az": ["delete"],
        "gh": ["delete", "merge", "close", "archive", "transfer"],
        "npm": ["publish", "unpublish", "deprecate"], "pnpm": runnerWords, "yarn": runnerWords, "bun": runnerWords,
        "cargo": ["publish", "yank"], "vercel": ["rm", "remove"], "netlify": ["delete"],
        "fly": ["destroy"], "flyctl": ["destroy"],
        "brew": ["uninstall", "remove", "rm"], "pip": ["uninstall"], "pip3": ["uninstall"], "pipx": ["uninstall"],
        "rails": ["db:drop", "db:reset"], "rake": ["db:drop", "db:reset"], "prisma": ["reset"], "supabase": ["reset"],
        "crontab": ["-r"], "security": ["delete"], "tmutil": ["delete"], "dscl": ["-delete"],
        "defaults": ["delete", "write"], "xattr": ["-c", "-d", "-cr", "-rc", "-dr", "-rd"], "zip": ["-m"],
    ]

    private static let runnerWords: Set<String> = [
        "publish", "rimraf", "reset", "--force-reset", "db:drop", "db:reset", "migrate:fresh", "flush", "destroy",
    ]

    /// `delete-stack` counts as `delete`.
    private static func holdsSubcommand(_ program: String, _ args: [String]) -> Bool {
        guard let words = destructiveSubcommands[program] else { return false }
        return args.contains { arg in
            let arg = arg.lowercased()
            return words.contains { arg == $0 || arg.hasPrefix($0 + "-") }
        }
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

    /// What the log keeps of a shell command: its program, and the
    /// subcommand of a program known to have them (`git push`, `npm test`).
    /// Arguments can be passwords no pattern recognises, so none are kept.
    static func summary(ofCommand command: String) -> String {
        let command = String(command.prefix(2_000))
        let first = command.split(whereSeparator: { ";|&\n".contains($0) }).first.map(String.init) ?? command
        // A program name that isn't a program on this Mac may be a secret.
        guard let read = AgentCommandRisk.Command(first), !read.program.isEmpty,
              subcommandPrograms.contains(read.program) || isInstalledProgram(read.program)
        else { return "command" }
        var summary = read.program
        // Only a word in the subcommand's own place: after an option it may
        // be that option's value (`--token abc deploy`).
        let word = read.program == "git"
            ? AgentCommandRisk.gitSubcommand(read.args).flatMap { $0.index == 0 ? $0.name : nil }
            : read.args.first
        if subcommandPrograms.contains(read.program), let word, !word.hasPrefix("-"),
           word.count <= 24, word.allSatisfy({ $0.isLetter || $0 == "-" || $0 == ":" }) {
            summary += " " + word
        }
        let more = command.count > first.count
        return more ? summary + " …" : summary
    }

    private static func isInstalledProgram(_ name: String) -> Bool {
        guard name.allSatisfy({ $0.isLetter || $0.isNumber || "-_.+".contains($0) }) else { return false }
        let folders = ["/usr/bin", "/bin", "/usr/sbin", "/sbin", "/usr/local/bin", "/opt/homebrew/bin"]
        return folders.contains { FileManager.default.isExecutableFile(atPath: $0 + "/" + name) }
    }

    private static let subcommandPrograms: Set<String> = [
        "git", "npm", "pnpm", "yarn", "bun", "cargo", "swift", "go", "docker", "kubectl", "brew", "gh", "pip", "pip3",
        "make", "xcodebuild", "terraform", "aws", "gcloud", "vercel", "supabase", "rails", "rake", "bundle", "uv",
    ]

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
