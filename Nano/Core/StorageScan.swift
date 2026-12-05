import AppKit
import Foundation

/// A folder set that can go because its owner rebuilds or downloads it again.
/// The list is BeautifulDisk's (MIT, src/clutter.rs), minus the entries that
/// may hold the user's own work: Nano only suggests what is safe to clear.
struct StorageRule: Sendable {
    let name: String
    let detail: String
    /// Relative to the home folder.
    let paths: [String]

    init(_ name: String, _ detail: String, _ paths: [String]) {
        self.name = name
        self.detail = detail
        self.paths = paths
    }

    static let all: [StorageRule] = [
        StorageRule("Xcode build data", "Rebuilt on the next build.", ["Library/Developer/Xcode/DerivedData", "Library/Developer/Xcode/Products", "Library/Developer/Xcode/UserData/IB Support"]),
        StorageRule("Xcode caches", "Downloaded again when needed.", ["Library/Caches/com.apple.dt.Xcode"]),
        StorageRule("Simulator caches", "Rebuilt on the next build.", ["Library/Developer/CoreSimulator/Caches"]),
        StorageRule("Gradle", "Downloaded again when needed.", [".gradle/caches", ".gradle/wrapper/dists"]),
        StorageRule("pnpm store", "Downloaded again when needed.", ["Library/pnpm/store", "Library/Caches/pnpm", ".cache/pnpm"]),
        StorageRule("bun cache", "Downloaded again when needed.", [".bun/install/cache", "Library/Caches/bun"]),
        StorageRule("npm cache", "Downloaded again when needed.", [".npm/_cacache", ".npm/_npx", ".npm/_logs", ".npm/_prebuilds"]),
        StorageRule("Yarn cache", "Downloaded again when needed.", ["Library/Caches/Yarn", ".cache/yarn"]),
        StorageRule("Go modules", "Downloaded again when needed.", ["go/pkg/mod", "Library/Caches/go-build", ".cache/go-build", "Library/Caches/golangci-lint", ".cache/golangci-lint"]),
        StorageRule("Cargo downloads", "Downloaded again when needed.", [".cargo/registry/cache", ".cargo/registry/src", ".cargo/git/checkouts", ".rustup/downloads", ".rustup/tmp"]),
        StorageRule("uv cache", "Downloaded again when needed.", [".cache/uv"]),
        StorageRule("pip cache", "Downloaded again when needed.", ["Library/Caches/pip", ".cache/pip"]),
        StorageRule("Homebrew downloads", "Downloaded again when needed.", ["Library/Caches/Homebrew", ".cache/Homebrew"]),
        StorageRule("CocoaPods", "Downloaded again when needed.", ["Library/Caches/CocoaPods"]),
        StorageRule("Chrome cache", "Downloaded again when needed.", ["Library/Caches/Google/Chrome", ".cache/google-chrome", ".cache/chromium"]),
        StorageRule("Arc cache", "Downloaded again when needed.", ["Library/Caches/company.thebrowser.Browser"]),
        StorageRule("Brave cache", "Downloaded again when needed.", ["Library/Caches/BraveSoftware", ".cache/BraveSoftware"]),
        StorageRule("Firefox cache", "Downloaded again when needed.", ["Library/Caches/Firefox", ".cache/mozilla"]),
        StorageRule("Safari cache", "Downloaded again when needed.", ["Library/Caches/com.apple.Safari"]),
        StorageRule("Composer cache", "Downloaded again when needed.", ["Library/Caches/composer", ".cache/composer", ".composer/cache"]),
        StorageRule("Bazel cache", "Rebuilt on the next build.", [".cache/bazel"]),
        StorageRule("Compiler caches", "ccache and sccache. Rebuilt on the next build.", [".ccache", ".cache/ccache", "Library/Caches/ccache", ".cache/sccache", "Library/Caches/Mozilla.sccache"]),
        StorageRule("node-gyp headers", "Downloaded again when needed.", [".cache/node-gyp", "Library/Caches/node-gyp", ".node-gyp"]),
        StorageRule("Electron downloads", "Downloaded again when needed.", [".cache/electron", "Library/Caches/electron", ".cache/electron-builder", "Library/Caches/electron-builder"]),
        StorageRule("pre-commit hooks", "Downloaded again when needed.", [".cache/pre-commit"]),
        StorageRule("JetBrains caches", "Indexes and caches. Rebuilt when you open a project.", [".cache/JetBrains", "Library/Caches/JetBrains"]),
        StorageRule("VS Code caches", "Downloaded again when needed.", ["Library/Application Support/Code/CachedData", "Library/Application Support/Code/CachedExtensionVSIXs"]),
        StorageRule("Zed downloads", "Language servers and Node.js Zed installed. Downloaded again when needed.", ["Library/Application Support/Zed/languages", "Library/Application Support/Zed/node", "Library/Application Support/Zed/copilot"]),
        StorageRule("Poetry cache", "Downloaded again when needed.", ["Library/Caches/pypoetry/cache", "Library/Caches/pypoetry/artifacts", ".cache/pypoetry/cache", ".cache/pypoetry/artifacts"]),
        StorageRule("TypeScript types", "Types your editor downloaded. Downloaded again when needed.", ["Library/Caches/typescript", ".cache/typescript"]),
        StorageRule("Zig cache", "Rebuilt on the next build.", ["Library/Caches/zig", ".cache/zig"]),
        StorageRule("Turborepo cache", "Rebuilt on the next build.", ["Library/Caches/turbo", ".cache/turbo"]),
        StorageRule("Ruby gem cache", "Downloaded again when needed.", [".bundle/cache", ".gem/cache", ".gem/specs"]),
        StorageRule("Scala and Coursier", "Downloaded again when needed.", ["Library/Caches/Coursier", ".cache/coursier"]),
        StorageRule("Terraform plugins", "Downloaded again when needed.", [".terraform.d/plugin-cache"]),
        StorageRule("Swift packages", "Swift Package Manager and Carthage. Downloaded again when needed.", ["Library/Caches/org.swift.swiftpm", "Library/Caches/org.carthage.CarthageKit"]),
        StorageRule("Xcode previews", "Rebuilt on the next build.", ["Library/Developer/Xcode/UserData/Previews"]),
        StorageRule("Android build cache", "Rebuilt on the next build.", [".android/cache", ".android/build-cache"]),
        StorageRule("Kotlin Native", "Downloaded again when needed.", [".konan/cache", ".konan/dependencies"]),
        StorageRule("vcpkg cache", "Rebuilt on the next build.", [".cache/vcpkg/archives", "Library/Caches/vcpkg"]),
        StorageRule("Lint and bundler caches", "ESLint, Prettier, mypy, Ruff, Vite, webpack, Prisma and Terraform. Rebuilt when needed.", [".cache/eslint", ".cache/prettier", ".cache/mypy", ".cache/ruff", ".cache/vite", ".cache/webpack", ".cache/prisma", ".cache/terraform"]),
        StorageRule("Corepack downloads", "Downloaded again when needed.", [".cache/node/corepack", "Library/Caches/node/corepack"]),
        StorageRule("Version manager downloads", "pyenv, rbenv, opam and Hex downloads. Downloaded again when needed.", [".pyenv/cache", ".rbenv/cache", ".opam/download-cache", ".hex/cache"]),
        StorageRule("CLI caches", "AWS, Kubernetes, Docker Buildx and Oh My Zsh. Rebuilt when needed.", [".aws/cli/cache", ".kube/cache", ".docker/buildx/cache", ".oh-my-zsh/cache"]),
        StorageRule("Expo caches", "Downloaded again when needed.", [".expo/expo-go", ".expo/android-apk-cache", ".expo/ios-simulator-app-cache", ".expo/native-modules-cache", ".expo/schema-cache", ".expo/template-cache", ".expo/versions-cache"]),
        StorageRule("Trash", "Things you already deleted.", [".Trash"]),
    ]
}

struct StorageSuggestion: Identifiable, Equatable, Sendable {
    let name: String
    let detail: String
    let bytes: Int64
    /// The folders that exist, biggest first, for Reveal. Empty for what
    /// only a tool's own command clears, like Docker's build cache.
    let urls: [URL]
    /// The agent that found it, when it came from an agent scan.
    var foundBy: String? = nil

    var id: String { foundBy == nil ? name : "agent:" + (urls.first?.path ?? name) }

    /// The Trash itself is emptied in Finder, never moved into itself.
    var canTrash: Bool {
        !urls.isEmpty && !urls.contains { $0.standardizedFileURL.lastPathComponent == ".Trash" }
    }

    /// Inside home, with no link between home and the folder: a cache
    /// folder linked to a workspace would move that workspace's files.
    nonisolated static func isPlain(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let base = home.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(base + "/") else { return false }
        return url.resolvingSymlinksInPath().path == home.resolvingSymlinksInPath().path + path.dropFirst(base.count)
    }
}

struct StorageDisk: Equatable, Sendable {
    let name: String
    let free: Int64
    let total: Int64

    var used: Int64 { max(total - free, 0) }
}

/// Where the used space goes, after BeautifulDisk's roots (src/disk.rs).
/// System data is whatever the disk uses beyond the others.
enum StorageCategory: String, CaseIterable, Sendable {
    case apps, developer, media, documents, caches, system

    var title: String {
        switch self {
        case .apps: "Apps"
        case .developer: "Developer"
        case .media: "Media"
        case .documents: "Documents"
        case .caches: "Caches"
        case .system: "System"
        }
    }

    func roots(home: URL) -> [URL] {
        let paths: [String] = switch self {
        case .apps: ["Applications"]
        case .developer: ["Library/Developer", "Developer", "Projects"]
        case .media: ["Pictures", "Movies", "Music"]
        case .documents: ["Documents", "Desktop", "Downloads"]
        case .caches: ["Library/Caches"]
        case .system: []
        }
        let inHome = paths.map { home.appendingPathComponent($0, isDirectory: true) }
        return self == .apps ? [URL(fileURLWithPath: "/Applications", isDirectory: true)] + inHome : inHome
    }
}

/// Measures the startup disk and what could go from it. It never deletes:
/// Reveal shows a folder in Finder, and the cleanup is the agent's.
@MainActor
final class StorageStore: ObservableObject {
    @Published private(set) var disk: StorageDisk?
    @Published private(set) var categories: [StorageCategory: Int64] = [:]
    @Published private(set) var suggestions: [StorageSuggestion] = []
    @Published private(set) var isScanning = false
    @Published private(set) var scannedAt: Date?

    /// Smaller folders aren't worth a row.
    nonisolated static let minimumBytes: Int64 = 50_000_000

    var suggestedBytes: Int64 { suggestions.reduce(0) { $0 + $1.bytes } }

    /// What the cleanup agent found, kept across a rescan while it exists.
    private var agentFindings: [StorageSuggestion] = []
    private var localSuggestions: [StorageSuggestion] = []

    var agentFindingBytes: Int64 { agentFindings.reduce(0) { $0 + $1.bytes } }

    func addAgentFinding(_ finding: StorageSuggestion) {
        guard let path = finding.urls.first?.path else { return }
        // A folder already on the list, or inside or around one, is left out.
        let overlaps = suggestions.contains { existing in
            existing.urls.contains { url in
                url.path == path || path.hasPrefix(url.path + "/") || url.path.hasPrefix(path + "/")
            }
        }
        guard !overlaps else { return }
        agentFindings.append(finding)
        publishSuggestions()
    }

    func clearAgentFindings() {
        agentFindings = []
        publishSuggestions()
    }

    private func publishSuggestions() {
        suggestions = (localSuggestions + agentFindings).sorted { $0.bytes > $1.bytes }
    }

    /// Opening the module rescans when the last scan is over ten minutes old.
    func refreshIfStale() {
        disk = Self.startupDisk()
        if let scannedAt, Date().timeIntervalSince(scannedAt) < 600 { return }
        rescan()
    }

    /// The whole disk by category, and the suggestions, at once. Categories
    /// fill in as each finishes; System data is what's left at the end.
    func rescan() {
        guard !isScanning else { return }
        isScanning = true
        let disk = Self.startupDisk()
        self.disk = disk
        categories = [:]
        let home = FileManager.default.homeDirectoryForCurrentUser
        let job = StorageScanJob()
        self.job = job
        let group = DispatchGroup()
        let queue = DispatchQueue.global(qos: .utility)
        for category in StorageCategory.allCases where category != .system {
            queue.async(group: group) {
                let bytes = category.roots(home: home).reduce(Int64(0)) { $0 + Self.diskUsage(of: $1, job: job) }
                Task { @MainActor [weak self] in
                    guard self?.job === job else { return }
                    self?.categories[category] = bytes
                }
            }
        }
        queue.async(group: group) {
            let found = (Self.measure(StorageRule.all, home: home) + Self.projectAndToolSuggestions(home: home, job: job))
                .sorted { $0.bytes > $1.bytes }
            Task { @MainActor [weak self] in
                guard let self, self.job === job else { return }
                localSuggestions = found
                agentFindings.removeAll { finding in
                    !finding.urls.contains { FileManager.default.fileExists(atPath: $0.path) }
                }
                publishSuggestions()
            }
        }
        group.notify(queue: .main) { [weak self] in
            MainActor.assumeIsolated { self?.finishScan(job, used: disk?.used ?? 0) }
        }
    }

    /// Closing the module stops a scan halfway; the next open starts again.
    func stop() {
        guard let job else { return }
        job.cancel()
        self.job = nil
        isScanning = false
        scannedAt = nil
    }

    private var job: StorageScanJob?

    private func finishScan(_ finished: StorageScanJob, used: Int64) {
        guard job === finished else { return }
        job = nil
        let counted = categories.values.reduce(0, +)
        categories[.system] = max(used - counted, 0)
        scannedAt = Date()
        isScanning = false
    }

    /// Moves the suggestion's folders to the Trash, where they can be put
    /// back until it's emptied. Only ever on the user's click.
    func trash(_ suggestion: StorageSuggestion) {
        guard suggestion.canTrash else { return }
        // A folder that became a link since the scan is dropped, not
        // moved or measured again.
        let failed = suggestion.urls.filter { StorageSuggestion.isPlain($0) }.filter { url in
            (try? FileManager.default.trashItem(at: url, resultingItemURL: nil)) == nil
        }
        // What couldn't move stays as the row, so it doesn't look cleared
        // and a retry only tries those.
        let remaining = failed.isEmpty ? nil : StorageSuggestion(
            name: suggestion.name, detail: suggestion.detail,
            bytes: failed.reduce(Int64(0)) { $0 + Self.allocatedSize(of: $1) }, urls: failed,
            foundBy: suggestion.foundBy
        )
        for index in [localSuggestions.firstIndex { $0.id == suggestion.id }].compactMap({ $0 }) {
            if let remaining { localSuggestions[index] = remaining } else { localSuggestions.remove(at: index) }
        }
        for index in [agentFindings.firstIndex { $0.id == suggestion.id }].compactMap({ $0 }) {
            if let remaining { agentFindings[index] = remaining } else { agentFindings.remove(at: index) }
        }
        publishSuggestions()
        disk = Self.startupDisk()
    }

    func reveal(_ suggestion: StorageSuggestion) {
        // Folders in different places each open a Finder window; three is
        // enough to find the rest.
        NSWorkspace.shared.activateFileViewerSelecting(Array(suggestion.urls.prefix(3)))
    }

    nonisolated static func measure(_ rules: [StorageRule], home: URL, minimumBytes: Int64 = minimumBytes) -> [StorageSuggestion] {
        rules.compactMap { rule -> StorageSuggestion? in
            let urls = rule.paths
                .map { home.appendingPathComponent($0, isDirectory: true) }
                .filter { FileManager.default.fileExists(atPath: $0.path) && StorageSuggestion.isPlain($0, home: home) }
            let bytes = urls.reduce(Int64(0)) { $0 + allocatedSize(of: $1) }
            guard bytes >= minimumBytes else { return nil }
            return StorageSuggestion(name: rule.name, detail: rule.detail, bytes: bytes, urls: urls)
        }
        .sorted { $0.bytes > $1.bytes }
    }

    /// node_modules in old projects, simulators nobody opens, and Docker's
    /// build cache: BeautifulDisk's other finds that are safe to suggest.
    nonisolated static func projectAndToolSuggestions(home: URL, now: Date = Date(), job: StorageScanJob? = nil) -> [StorageSuggestion] {
        var found: [StorageSuggestion] = []
        let modules = staleNodeModules(home: home, now: now, job: job)
            .filter { StorageSuggestion.isPlain($0, home: home) }
            .map { ($0, diskUsage(of: $0, job: job)) }
            .sorted { $0.1 > $1.1 }
        let moduleBytes = modules.reduce(0) { $0 + $1.1 }
        if moduleBytes >= minimumBytes {
            found.append(StorageSuggestion(
                name: modules.count == 1 ? "node_modules in 1 project" : "node_modules in \(modules.count) projects",
                detail: "Untouched for 3 months. Reinstalled with your package manager.",
                bytes: moduleBytes,
                urls: modules.map(\.0)
            ))
        }
        let devices = unusedSimulators(home: home, now: now).filter { StorageSuggestion.isPlain($0, home: home) }
            .map { ($0, diskUsage(of: $0, job: job)) }
            .sorted { $0.1 > $1.1 }
        let deviceBytes = devices.reduce(0) { $0 + $1.1 }
        if deviceBytes >= minimumBytes {
            found.append(StorageSuggestion(
                name: devices.count == 1 ? "1 unused simulator" : "\(devices.count) unused simulators",
                detail: "Not opened in a month. Running ones are left out.",
                bytes: deviceBytes,
                urls: devices.map(\.0)
            ))
        }
        if let cache = dockerBuildCache(home: home, job: job), cache >= minimumBytes {
            found.append(StorageSuggestion(
                name: "Docker build cache",
                detail: "Rebuilt on the next build. Images and volumes are left out.",
                bytes: cache,
                urls: []
            ))
        }
        return found
    }

    /// Where people keep projects, searched for node_modules (BeautifulDisk's
    /// PROJECTS). A project counts as untouched when neither its folder,
    /// its package.json nor its node_modules changed in 90 days.
    nonisolated static func staleNodeModules(home: URL, now: Date = Date(), job: StorageScanJob? = nil) -> [URL] {
        let cutoff = now.addingTimeInterval(-90 * 86_400)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        func modified(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        var found: [URL] = []
        for folder in ["Developer", "Projects", "Documents", "Desktop", "Downloads"] {
            let root = home.appendingPathComponent(folder, isDirectory: true)
            guard let walker = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true }
            ) else { continue }
            for case let url as URL in walker {
                if job?.isCancelled == true { return found }
                guard let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isDirectory == true, values.isSymbolicLink != true else { continue }
                if url.lastPathComponent == "node_modules" {
                    walker.skipDescendants()
                    let project = url.deletingLastPathComponent()
                    let touched = [project, project.appendingPathComponent("package.json"), url].map(modified).max() ?? .distantPast
                    if touched < cutoff { found.append(url) }
                } else if walker.level >= 6 {
                    walker.skipDescendants()
                }
            }
        }
        return found
    }

    /// Simulator devices that aren't running and weren't used in 30 days,
    /// read from each device's own device.plist.
    nonisolated static func unusedSimulators(home: URL, now: Date = Date()) -> [URL] {
        let devices = home.appendingPathComponent("Library/Developer/CoreSimulator/Devices", isDirectory: true)
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        let folders = (try? FileManager.default.contentsOfDirectory(at: devices, includingPropertiesForKeys: nil)) ?? []
        return folders.filter { folder in
            guard folder.lastPathComponent.count == 36,
                  let data = try? Data(contentsOf: folder.appendingPathComponent("device.plist")),
                  let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { return false }
            let booted = (plist["state"] as? Int) == 3
            // No record of use is unknown, not unused.
            guard let lastUsed = plist["lastUsedAt"] as? Date else { return false }
            return !booted && lastUsed < cutoff
        }
    }

    /// What `docker builder prune` would free, when Docker is installed and
    /// running. Five seconds at most.
    nonisolated static func dockerBuildCache(home: URL, job: StorageScanJob? = nil) -> Int64? {
        let candidates = [
            "/opt/homebrew/bin/docker", "/usr/local/bin/docker",
            "/Applications/Docker.app/Contents/Resources/bin/docker",
            home.appendingPathComponent(".docker/bin/docker").path,
            home.appendingPathComponent(".orbstack/bin/docker").path,
        ]
        guard let docker = candidates.first(where: FileManager.default.isExecutableFile(atPath:)),
              let output = run(docker, ["system", "df", "--format", "{{.Type}}\t{{.Reclaimable}}"], timeout: 5, job: job)
        else { return nil }
        let line = output.split(separator: "\n").first { $0.hasPrefix("Build Cache\t") }
        return line.flatMap { $0.split(separator: "\t").last?.split(separator: " ").first }.flatMap { dockerBytes(String($0)) }
    }

    /// Docker's sizes, like "1.25GB" or "512kB", in powers of 1000.
    nonisolated static func dockerBytes(_ size: String) -> Int64? {
        guard let split = size.firstIndex(where: \.isLetter), let number = Double(size[..<split]) else { return nil }
        let scale: Double = switch size[split...] {
        case "B": 1
        case "kB", "KB": 1e3
        case "MB": 1e6
        case "GB": 1e9
        case "TB": 1e12
        default: 0
        }
        return scale == 0 ? nil : Int64(number * scale)
    }

    /// What `du` says the folder takes, without crossing into other volumes.
    /// Far faster than walking it from Swift for a whole home folder.
    nonisolated static func diskUsage(of url: URL, job: StorageScanJob? = nil) -> Int64 {
        guard FileManager.default.fileExists(atPath: url.path),
              let output = run("/usr/bin/du", ["-skx", url.path], timeout: 600, job: job),
              let kilobytes = output.split(whereSeparator: \.isWhitespace).first.flatMap({ Int64($0) })
        else { return 0 }
        return kilobytes * 1024
    }

    /// A command's output, or nil when it couldn't start or ran past
    /// `timeout`. `du` exits 1 when a folder is unreadable but still prints
    /// the rest, so the exit status isn't checked.
    nonisolated private static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval, job: StorageScanJob?) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard job?.isCancelled != true else { return nil }
        do { try process.run() } catch { return nil }
        job?.add(process)
        let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: deadline)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        deadline.cancel()
        job?.remove(process)
        guard process.terminationReason == .exit, job?.isCancelled != true else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// What the folder takes on disk. Unreadable folders count as empty.
    nonisolated static func allocatedSize(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else {
            return 0
        }
        var total: Int64 = 0
        for case let file as URL in files {
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    static func startupDisk() -> StorageDisk? {
        let root = URL(fileURLWithPath: "/")
        guard let values = try? root.resourceValues(forKeys: [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]), let total = values.volumeTotalCapacity, let free = values.volumeAvailableCapacityForImportantUsage else {
            return nil
        }
        return StorageDisk(name: values.volumeName ?? "Macintosh HD", free: free, total: Int64(total))
    }
}

/// One scan's commands, so closing Storage can stop them.
final class StorageScanJob: @unchecked Sendable {
    private let lock = NSLock()
    private var running: [ObjectIdentifier: Process] = [:]
    private var cancelled = false

    var isCancelled: Bool { lock.withLock { cancelled } }

    func add(_ process: Process) {
        let stop = lock.withLock {
            running[ObjectIdentifier(process)] = process
            return cancelled
        }
        if stop { process.terminate() }
    }

    func remove(_ process: Process) {
        lock.withLock { _ = running.removeValue(forKey: ObjectIdentifier(process)) }
    }

    func cancel() {
        let all = lock.withLock {
            cancelled = true
            return Array(running.values)
        }
        all.filter(\.isRunning).forEach { $0.terminate() }
    }
}

struct StorageCleanupModel: Hashable, Sendable {
    let id: String
    let title: String
}

/// The agents that can run the cleanup: the ones Nano hooks into, each with
/// a skills folder Storage Rescue can go in.
enum StorageCleanupAgent: String, CaseIterable, Identifiable, Sendable {
    case claude, codex, gemini, cursor, kimi, pi, grok, opencode, devin

    var id: String { rawValue }

    var provider: AgentProviderID { AgentProviderID(rawValue: rawValue)! }

    var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .gemini: "Gemini CLI"
        case .cursor: "Cursor"
        case .kimi: "Kimi Code"
        case .pi: "Pi"
        case .grok: "Grok"
        case .opencode: "OpenCode"
        case .devin: "Devin"
        }
    }

    /// The command, or the commands to try in order: Cursor's CLI was
    /// `cursor-agent` before it became `agent`.
    var executables: [String] {
        self == .cursor ? ["cursor-agent", "agent"] : [rawValue]
    }

    var executable: String { executables[0] }

    var modelFlag: String {
        switch self {
        case .codex, .gemini, .kimi, .grok, .opencode: "-m"
        case .claude, .cursor, .pi, .devin: "--model"
        }
    }

    /// Cheaper first, except Codex, which keeps its own picker's order.
    /// Opus and Fable are offered, never the default.
    var models: [StorageCleanupModel] {
        let list: [(String, String)] = switch self {
        case .claude: [("haiku", "Haiku"), ("sonnet", "Sonnet"), ("opus", "Opus"), ("fable", "Fable")]
        case .codex: Self.codexCatalog ?? [("gpt-6.2-sol", "GPT-6.2 Sol"), ("gpt-6.2-astra", "GPT-6.2 Astra"), ("gpt-6-luna", "GPT-6 Luna")]
        case .gemini: [("flash-lite", "Flash-Lite"), ("flash", "Flash"), ("pro", "Pro")]
        case .cursor: [("composer-2.5", "Composer 2.5"), ("composer-2.5-fast", "Composer 2.5 Fast")]
        case .kimi: [("kimi-code/k3", "K3"), ("kimi-code/kimi-for-coding", "Kimi for Coding")]
        case .pi: [("haiku", "Claude Haiku"), ("sonnet", "Claude Sonnet"), ("gemini-3.8-flash", "Gemini Flash")]
        case .grok: [("grok-4.7-build-fast", "Grok 4.7 Build Fast"), ("grok-4.6", "Grok 4.6"), ("grok-4.7", "Grok 4.7")]
        case .opencode: [("anthropic/claude-haiku-5-5", "Claude Haiku"), ("anthropic/claude-sonnet-5-5", "Claude Sonnet"), ("google/gemini-3.8-flash", "Gemini Flash")]
        case .devin: [("swe-2-flash", "SWE-2 Flash"), ("sonnet", "Sonnet"), ("opus", "Opus"), ("fable", "Fable")]
        }
        return list.map { StorageCleanupModel(id: $0.0, title: $0.1) }
    }

    /// What runs until the user picks: a mid or small model, since the
    /// cleanup mostly measures folders and asks. Pi and OpenCode can run any
    /// provider, so they keep the user's own setup.
    var defaultModel: String? {
        switch self {
        case .claude, .devin: "sonnet"
        case .codex: models.first?.id
        case .gemini: "flash"
        case .cursor: "composer-2.5"
        case .kimi: "kimi-code/k3"
        case .grok: "grok-4.7-build-fast"
        case .pi, .opencode: nil
        }
    }

    /// The models Codex lists in its own picker, newest first, from the
    /// catalog it caches. Read once a launch: it changes when Codex updates.
    private static let codexCatalog: [(String, String)]? = {
        let file = AgentRoutes.root(for: .codex).appendingPathComponent("models_cache.json")
        guard let data = try? Data(contentsOf: file),
              let catalog = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = catalog["models"] as? [[String: Any]]
        else { return nil }
        let listed = models
            .filter { $0["visibility"] as? String == "list" }
            .sorted { ($0["priority"] as? Int ?? .max) < ($1["priority"] as? Int ?? .max) }
            .compactMap { model -> (String, String)? in
                guard let slug = model["slug"] as? String, !slug.isEmpty else { return nil }
                // "GPT-6.2-Sol" reads as "GPT-6.2 Sol" beside the other agents' names.
                let name = (model["display_name"] as? String).map {
                    $0.replacingOccurrences(of: #"(?<=\d)-(?=[A-Za-z])"#, with: " ", options: .regularExpression)
                } ?? slug
                return (slug, name)
            }
        return listed.isEmpty ? nil : listed
    }()

    /// Each agent's own skills folder, under the config folder Nano's hooks
    /// already use (CLAUDE_CONFIG_DIR, CODEX_HOME and the like included).
    func skillsFolder(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        let realHome = home == FileManager.default.homeDirectoryForCurrentUser
        return AgentRoutes.root(for: provider, home: home, environment: realHome ? ProcessInfo.processInfo.environment : [:])
            .appendingPathComponent("skills", isDirectory: true)
    }

    init?(provider: AgentProviderID) {
        self.init(rawValue: provider.rawValue)
    }

    /// The ones on this Mac, by the same check Nano uses to offer hooks.
    static func installed() -> [StorageCleanupAgent] {
        let present = AgentHookBridge.installationProviders(Set(allCases.map(\.provider)))
        return allCases.filter { present.contains($0.provider) }
    }

    static let prompt = "Use the storage-rescue skill to free up space on this Mac. Survey first, then ask me before you move or delete anything."

    /// The arguments that open an interactive session with the prompt sent.
    /// Kimi Code can't take a first prompt and stay open, so it gets none and
    /// the script puts the prompt on the clipboard instead.
    func arguments(model: String?) -> [String] {
        let modelArguments = model.map { [modelFlag, $0] } ?? []
        switch self {
        case .gemini: return modelArguments + ["-i", Self.prompt]
        case .opencode: return modelArguments + ["--prompt", Self.prompt]
        case .devin: return modelArguments + ["--", Self.prompt]
        case .kimi: return modelArguments
        case .claude, .codex, .cursor, .pi, .grok: return modelArguments + [Self.prompt]
        }
    }

    /// A login zsh script that starts the first of `executables` it finds.
    func script(model: String?) -> String {
        func quoted(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let arguments = arguments(model: model).map(quoted).joined(separator: " ")
        var lines = ["#!/bin/zsh -l", "cd ~"]
        if self == .kimi {
            lines.append("printf '%s' \(quoted(Self.prompt)) | pbcopy")
            lines.append("echo 'Nano copied the cleanup prompt. Paste it into Kimi Code to start.'")
        }
        for executable in executables {
            lines.append("command -v \(executable) >/dev/null && exec \(executable) \(arguments)")
        }
        lines.append("echo \(quoted("Nano couldn't find \(executable) on your PATH."))")
        return lines.joined(separator: "\n") + "\n"
    }

    /// Starts the agent in Terminal with Storage Rescue. The agent asks before
    /// every move or deletion; its questions reach the island as agent cards.
    func startCleanup(model: String?) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Nano Storage Cleanup.command")
        try script(model: model).write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        NSWorkspace.shared.open(url)
    }
}

/// Storage Rescue by Da7-Tech (MIT), an instruction-only skill, pinned to one
/// commit. Nano installs it into the cleanup agent's skills folder while the
/// Bit is on and removes only a copy it installed itself.
enum StorageRescueSkill {
    static let commit = "9c3082b06181b6c21f88104dec8d129209901bb9"
    static let files = [
        "SKILL.md", "LICENSE",
        "references/app-data.md", "references/external-drives.md", "references/offload-protocol.md",
        "references/reclaim-catalog.md", "references/system-data.md",
    ]
    private static let marker = ".installed-by-nano"

    static func folder(for agent: StorageCleanupAgent, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        agent.skillsFolder(home: home).appendingPathComponent("storage-rescue", isDirectory: true)
    }

    static func isInstalled(for agent: StorageCleanupAgent, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let skill = folder(for: agent, home: home).appendingPathComponent("SKILL.md").path
        return (try? FileManager.default.attributesOfItem(atPath: skill)[.type] as? FileAttributeType) == .typeRegular
    }

    /// Downloads every file before anything lands in the skills folder, so a
    /// failed download leaves no half skill behind. An existing copy the
    /// user installed is left as it is.
    static func install(for agent: StorageCleanupAgent) async throws {
        let destination = folder(for: agent)
        let fileManager = FileManager.default
        try checkReplaceable(destination, agent: agent)
        if isInstalled(for: agent), !fileManager.fileExists(atPath: destination.appendingPathComponent(marker).path) { return }
        let staging = fileManager.temporaryDirectory.appendingPathComponent("storage-rescue-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: staging) }
        for file in files {
            let source = URL(string: "https://raw.githubusercontent.com/Da7-Tech/storage-rescue/\(commit)/skills/storage-rescue/\(file)")!
            let (data, response) = try await URLSession.shared.data(from: source)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let target = staging.appendingPathComponent(file)
            try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target)
        }
        try Data().write(to: staging.appendingPathComponent(marker))
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Checked again after the download: the folder may have appeared.
        try checkReplaceable(destination, agent: agent)
        if isInstalled(for: agent), !fileManager.fileExists(atPath: destination.appendingPathComponent(marker).path) { return }
        if fileManager.fileExists(atPath: destination.path) { try fileManager.removeItem(at: destination) }
        try fileManager.moveItem(at: staging, to: destination)
    }

    struct FolderInUse: Error {
        let folder: URL
    }

    /// Nothing there, Nano's own copy, or the user's own install of the
    /// skill are all fine. Any other folder by that name is the user's and
    /// stops the install, so cleanup never starts without the skill.
    private static func checkReplaceable(_ destination: URL, agent: StorageCleanupAgent) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: destination.path),
              !fileManager.fileExists(atPath: destination.appendingPathComponent(marker).path),
              !isInstalled(for: agent)
        else { return }
        throw FolderInUse(folder: destination)
    }

    static func remove(for agent: StorageCleanupAgent, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let destination = folder(for: agent, home: home)
        guard FileManager.default.fileExists(atPath: destination.appendingPathComponent(marker).path) else { return }
        try? FileManager.default.removeItem(at: destination)
    }
}

// MARK: - Agent scan

/// The cleanup agent surveys the Mac in the background, read-only, and its
/// finds join the Storage list as they arrive. Nano does any removing, and
/// only on the user's click. Kimi Code, Grok and OpenCode have no mode that
/// is sure to only read, so they still open in Terminal and ask there.
@MainActor
final class StorageAgentScan: ObservableObject {
    enum Phase: Equatable {
        case idle, scanning, finished, failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var agent: StorageCleanupAgent?
    /// Where the agent is looking now, from the last command it ran.
    @Published private(set) var looking: String?
    @Published private(set) var foundCount = 0

    /// Each validated find, measured by Nano.
    var onFind: ((StorageSuggestion) -> Void)?

    private var process: Process?
    private var buffer = Data()
    private var seenPaths: Set<String> = []
    private var lastError: String?

    var isScanning: Bool { phase == .scanning }

    static func supports(_ agent: StorageCleanupAgent) -> Bool {
        switch agent {
        case .claude, .codex, .gemini, .cursor, .pi, .devin: true
        case .kimi, .grok, .opencode: false
        }
    }

    /// Hook events from a run in here belong to this scan, not to a session.
    nonisolated static let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("Nano Storage Scan", isDirectory: true)

    nonisolated static func isScanDirectory(_ path: String?) -> Bool {
        guard let path else { return false }
        let base = directory.standardizedFileURL.path
        let candidate = URL(fileURLWithPath: path).standardizedFileURL.path
        return candidate == base || candidate.hasPrefix(base + "/")
            || candidate.replacingOccurrences(of: "/private/", with: "/") == base.replacingOccurrences(of: "/private/", with: "/")
    }

    nonisolated static let prompt = """
    Use the storage-rescue skill to survey this Mac for space that can be freed safely. \
    This is a read-only survey: don't delete, move or change anything, and don't ask me questions. \
    Before you look in an area, print a line: NANO_LOOKING <absolute path>. \
    Each time you find a file or folder of 50 MB or more inside my home folder that is safe to move to the Trash, \
    print one line right away: NANO_ITEM {"name": "<short name>", "path": "<absolute path>", "bytes": <size in bytes>, \
    "why": "<one short sentence: what it is and what happens after it's removed>"}. \
    Never list personal files like documents, photos or projects with uncommitted work. \
    When you're done, print NANO_DONE.
    """

    func arguments(for agent: StorageCleanupAgent, model: String?) -> [String] {
        let modelArguments = model.map { [agent.modelFlag, $0] } ?? []
        switch agent {
        case .claude:
            // Only commands that read. Claude checks each part of a compound
            // command, so "du … && rm …" is still refused.
            return ["-p", Self.prompt, "--output-format", "stream-json", "--verbose",
                    "--allowedTools", "Bash(du:*)", "Bash(ls:*)", "Bash(stat:*)", "Bash(df:*)", "Bash(mdls:*)", "Read", "Glob", "Grep", "Skill",
                    "--disallowedTools", "Edit", "Write", "NotebookEdit", "WebFetch", "WebSearch"]
                + modelArguments
        case .codex:
            // Codex's read-only sandbox refuses any write.
            return ["exec", "--json", "--sandbox", "read-only", "--skip-git-repo-check"] + modelArguments + [Self.prompt]
        case .gemini:
            // Plan mode reads, lists and searches; anything else is denied
            // when there's no one to ask. Nano measures sizes itself.
            return ["-p", Self.prompt, "-o", "stream-json", "--approval-mode", "plan"] + modelArguments
        case .cursor:
            // Ask mode answers without changing anything; never --force.
            return ["-p", Self.prompt, "--output-format", "stream-json", "--mode", "ask"] + modelArguments
        case .pi:
            // Pi asks for nothing, so it only gets tools that read.
            return ["-p", "--mode", "json", "--no-session", "--tools", "read,grep,find,ls"] + modelArguments + [Self.prompt]
        case .devin:
            // Auto runs only reads; writes and shell are refused without a
            // person to approve them. It prints plain text.
            return ["-p", Self.prompt, "--permission-mode", "auto", "--respect-workspace-trust", "false"] + modelArguments
        case .kimi, .grok, .opencode:
            return []
        }
    }

    func start(agent: StorageCleanupAgent, model: String?) {
        guard !isScanning else { return }
        self.agent = agent
        phase = .scanning
        looking = nil
        foundCount = 0
        seenPaths = []
        buffer = Data()
        partialText = ""
        lastError = nil

        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        func quoted(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let arguments = arguments(for: agent, model: model).map(quoted).joined(separator: " ")
        // A login shell, so the agent is found on the user's own PATH.
        var lines = ["cd \(quoted(Self.directory.path))"]
        // Only Cursor's own name: a bare `agent` on PATH can be another CLI.
        for executable in agent == .cursor ? ["cursor-agent"] : agent.executables {
            lines.append("command -v \(executable) >/dev/null && exec \(executable) \(arguments) </dev/null")
        }
        lines.append("echo 'NANO_MISSING' >&2; exit 127")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-l", "-c", lines.joined(separator: "\n")]
        process.currentDirectoryURL = Self.directory
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { @MainActor in self?.receive(data) }
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in self?.noteError(text) }
        }
        process.terminationHandler = { [weak self] finished in
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            let status = finished.terminationStatus
            let reason = finished.terminationReason
            Task { @MainActor in self?.finish(status: status, reason: reason) }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            phase = .failed(String(localized: "Couldn't start \(agent.title)."))
        }
    }

    func stop() {
        guard let process, process.isRunning else { return }
        process.terminate()
    }

    private func noteError(_ text: String) {
        let line = text.split(separator: "\n").last.map(String.init)?.trimmingCharacters(in: .whitespaces)
        if let line, !line.isEmpty { lastError = line }
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line: Data(line))
        }
    }

    /// Streamed pieces of a message, until a line is whole.
    private var partialText = ""

    private func handle(line: Data) {
        // Devin prints plain text rather than JSON.
        guard let event = try? JSONSerialization.jsonObject(with: line) else {
            if let text = String(data: line, encoding: .utf8) { take(Self.parse(text)) }
            return
        }
        let found = Self.read(event)
        if let error = found.error { lastError = error }
        take(found)
        guard !found.partial.isEmpty else { return }
        partialText += found.partial
        guard let end = partialText.lastIndex(of: "\n") else { return }
        let whole = String(partialText[...end])
        partialText = String(partialText[partialText.index(after: end)...])
        take(Self.parse(whole))
    }

    private func take(_ found: (items: [Item], looking: [String], error: String?, partial: String)) {
        if let path = found.looking.last { looking = Self.shortPath(path) }
        for item in found.items where seenPaths.insert(item.path).inserted {
            measure(item)
        }
    }

    struct Item: Equatable {
        let name: String
        let path: String
        let why: String
    }

    /// The finds, the places looked at, and any error, from one line of the
    /// agent's JSON stream. Claude and Codex nest text and commands
    /// differently, so every string is read by its key.
    nonisolated static func read(_ event: Any) -> (items: [Item], looking: [String], error: String?, partial: String) {
        var items: [Item] = []
        var looking: [String] = []
        var error: String?
        var partial = ""
        func text(_ string: String) {
            let parsed = parse(string)
            items += parsed.items
            looking += parsed.looking
        }
        func walk(_ value: Any, key: String?) {
            if let dictionary = value as? [String: Any] {
                if dictionary["type"] as? String == "error" || dictionary["type"] as? String == "turn.failed" {
                    error = (dictionary["message"] as? String)
                        ?? ((dictionary["error"] as? [String: Any])?["message"] as? String)
                }
                // Gemini marks a streamed piece of a message with delta: true.
                if dictionary["delta"] as? Bool == true, let piece = dictionary["content"] as? String {
                    partial += piece
                    return
                }
                for (key, child) in dictionary { walk(child, key: key) }
            } else if let array = value as? [Any] {
                array.forEach { walk($0, key: key) }
            } else if let string = value as? String {
                switch key {
                case "text", "result", "content": text(string)
                // Pi streams a message in pieces.
                case "delta": partial += string
                case "command": if let path = commandPath(string) { looking.append(path) }
                default: break
                }
            }
        }
        walk(event, key: nil)
        return (items, looking, error, partial)
    }

    /// The NANO_ lines in a piece of the agent's text.
    nonisolated static func parse(_ string: String) -> (items: [Item], looking: [String], error: String?, partial: String) {
        var items: [Item] = []
        var looking: [String] = []
        do {
            for raw in string.split(separator: "\n") {
                let line = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "`"))
                if line.hasPrefix("NANO_LOOKING ") {
                    looking.append(String(line.dropFirst("NANO_LOOKING ".count)))
                } else if let start = line.range(of: "NANO_ITEM ") {
                    let json = line[start.upperBound...]
                    guard let data = json.data(using: .utf8),
                          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let path = object["path"] as? String, !path.isEmpty
                    else { continue }
                    let name = (object["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                        ?? URL(fileURLWithPath: path).lastPathComponent
                    items.append(Item(name: name, path: path, why: object["why"] as? String ?? ""))
                }
            }
        }
        return (items, looking, nil, "")
    }

    /// The folder a read command looks at: its last argument that is a path.
    nonisolated static func commandPath(_ command: String) -> String? {
        command.split(whereSeparator: { $0 == " " || $0 == "'" || $0 == "\"" })
            .map(String.init)
            .last { $0.hasPrefix("/") || $0.hasPrefix("~/") || $0.hasPrefix("$HOME/") }
            .map { $0.replacingOccurrences(of: "$HOME", with: "~").trimmingCharacters(in: CharacterSet(charactersIn: ";|&)*")) }
    }

    /// A file reads as the folder it's in: "Looking in" names places.
    nonisolated static func shortPath(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        let folder = !(name as NSString).pathExtension.isEmpty && !name.hasPrefix(".")
            ? (path as NSString).deletingLastPathComponent : path
        return (folder as NSString).abbreviatingWithTildeInPath
    }

    /// What Nano will offer to move to the Trash: inside home, no link on the
    /// way, and never home's own top folders or the places that hold keys.
    nonisolated static func acceptable(_ path: String, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL? {
        let expanded = (path as NSString).expandingTildeInPath
        guard expanded.hasPrefix("/") else { return nil }
        let url = URL(fileURLWithPath: expanded).standardizedFileURL
        guard StorageSuggestion.isPlain(url, home: home),
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        let relative = url.path.dropFirst(home.standardizedFileURL.path.count + 1).split(separator: "/").map(String.init)
        guard let top = relative.first else { return nil }
        let guarded = [".ssh", ".gnupg", ".aws", ".config", ".claude", ".codex", ".local", ".zshrc", ".Trash"]
        if guarded.contains(top) { return nil }
        if relative.count == 1, !top.hasPrefix(".") { return nil }
        let joined = "/" + relative.joined(separator: "/") + "/"
        let sensitive = ["/Library/Keychains/", "/Library/Mobile Documents/", "/Library/Mail/", "/Library/Messages/",
                         "/Library/Application Support/AddressBook/", "/Library/Containers/com.apple.", "/Library/Group Containers/"]
        if sensitive.contains(where: { joined.hasPrefix($0) }) { return nil }
        if relative.count == 2, top == "Library" { return relative[1] == "Caches" || relative[1] == "Logs" ? url : nil }
        return url
    }

    private func measure(_ item: Item) {
        guard let url = Self.acceptable(item.path) else { return }
        let agent = agent
        Task.detached(priority: .utility) {
            let bytes = StorageStore.allocatedSize(of: url)
            guard bytes >= StorageStore.minimumBytes else { return }
            let suggestion = StorageSuggestion(
                name: item.name,
                detail: item.why.isEmpty ? Self.shortPath(url.path) : item.why,
                bytes: bytes,
                urls: [url],
                foundBy: agent?.title
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                foundCount += 1
                onFind?(suggestion)
            }
        }
    }

    private func finish(status: Int32, reason: Process.TerminationReason) {
        process = nil
        looking = nil
        if reason == .uncaughtSignal {
            phase = foundCount > 0 ? .finished : .idle
        } else if status == 127 {
            phase = .failed(String(localized: "Nano couldn't find \(agent?.title ?? "the agent") on your PATH."))
        } else if status != 0, foundCount == 0 {
            phase = .failed(lastError.map { String($0.prefix(140)) } ?? String(localized: "\(agent?.title ?? "The agent") stopped before it found anything."))
        } else {
            phase = .finished
        }
    }
}
