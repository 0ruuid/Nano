import AppKit
import Foundation
import ServiceManagement

/// The running build, for the About card, bug reports, and update checks.
enum NanoAppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    /// "macOS 26.1 (25B78)".
    static var macOSVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let number = "\(version.majorVersion).\(version.minorVersion)"
            + (version.patchVersion > 0 ? ".\(version.patchVersion)" : "")
        var size = 0
        sysctlbyname("kern.osversion", nil, &size, nil, 0)
        var buffer = [UInt8](repeating: 0, count: max(size, 1))
        sysctlbyname("kern.osversion", &buffer, &size, nil, 0)
        let build = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        return build.isEmpty ? "macOS \(number)" : "macOS \(number) (\(build))"
    }
}

enum NanoLinks {
    static let repository = "valenxi0/Nano"

    /// One-time tips. Optional; nothing in Nano is unlocked by them.
    static let tip = URL(string: "https://ko-fi.com/valenxi")!
    static let sourceCode = URL(string: "https://github.com/valenxi0/Nano")!
    static let followOnX = URL(string: "https://x.com/valenxi")!
    /// Built from the same GitHub releases the update checker reads.
    static let changelog = URL(string: "https://trynano.app/changelog")!
    /// Opens .github/ISSUE_TEMPLATE/bit_request.yml.
    static let requestBit = URL(string: "https://github.com/\(repository)/issues/new?template=bit_request.yml")!

    /// What the update checker reads: the newest published release, skipping
    /// drafts and prereleases. See `NanoUpdateChecker.Feed`.
    static let updateFeed = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    static let latestReleasePage = URL(string: "https://github.com/\(repository)/releases/latest")!

    /// The bug form, with the version fields already filled in. Issue forms
    /// take a field's value from a query item named after its `id`.
    static var reportBug: URL {
        newIssue(template: "bug_report.yml", fields: [
            "version": "\(NanoAppInfo.version) (\(NanoAppInfo.build))",
            "macos-version": NanoAppInfo.macOSVersion,
        ])
    }

    static var requestFeature: URL {
        newIssue(template: "feature_request.yml", fields: [:])
    }

    private static func newIssue(template: String, fields: [String: String]) -> URL {
        var components = URLComponents(string: "https://github.com/\(repository)/issues/new")!
        components.queryItems = [URLQueryItem(name: "template", value: template)]
            + fields.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.url!
    }
}

/// Opening Nano at login. The system's login-item record is the only source
/// of truth, so nothing is mirrored into Nano's own settings.
@MainActor
final class NanoLoginItem: ObservableObject {
    @Published private(set) var status: SMAppService.Status = SMAppService.mainApp.status
    @Published private(set) var errorMessage: String?

    var isEnabled: Bool { status == .enabled }

    /// Registered, but the user switched Nano off under Login Items.
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() {
        status = SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

struct NanoUpdate: Equatable, Codable, Sendable {
    let version: String
    let downloadURL: URL
    let pageURL: URL
    let notes: String?
    /// The DMG's size in bytes, from the release asset.
    var downloadSize: Int64? = nil

    /// The first line of the release notes that says something: headings and
    /// list markers are skipped, so "## What's new\n- Faster tray" gives
    /// "Faster tray".
    var summary: String? {
        notes?.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("#") }
            .map { String($0.drop { "-*• ".contains($0) }) }
    }

    /// One heading of the release notes and its bullets, shortened.
    struct ChangelogSection: Equatable, Sendable {
        let heading: String
        let items: [String]

        /// "### New" reads as "New features" on the update card.
        var title: String {
            switch heading.lowercased() {
            case "new": "New features"
            case "changed": "Changes and fixes"
            case "fixed", "fixes", "bug fixes": "Bug fixes"
            default: heading
            }
        }
    }

    /// The changelog's short version, section by section: each bullet's bold
    /// title, else its first sentence. Reads the layout RELEASE_PROCESS.md
    /// asks for and stops at the "Install" heading.
    var changelog: [ChangelogSection] {
        guard let notes else { return [] }
        var sections: [ChangelogSection] = []
        var heading: String?
        var items: [String] = []
        func close() {
            if let heading, !items.isEmpty { sections.append(ChangelogSection(heading: heading, items: items)) }
            items = []
        }
        for raw in notes.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") {
                close()
                let title = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                if title.lowercased().hasPrefix("install") { break }
                heading = title
                continue
            }
            guard heading != nil, line.hasPrefix("- ") || line.hasPrefix("* ") else { continue }
            let item = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
            let text: Substring
            if item.hasPrefix("**"), let end = item.dropFirst(2).range(of: "**") {
                text = item[item.index(item.startIndex, offsetBy: 2)..<end.lowerBound]
            } else if let stop = item.range(of: ". ") {
                text = item[..<stop.lowerBound]
            } else {
                text = item[...]
            }
            let plain = (try? AttributedString(
                markdown: String(text),
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )).map { String($0.characters) } ?? String(text)
            var highlight = plain.trimmingCharacters(in: .whitespaces)
            while highlight.hasSuffix(".") { highlight.removeLast() }
            if !highlight.isEmpty { items.append(highlight) }
        }
        close()
        return sections
    }

    static let preview = NanoUpdate(
        version: "1.0.1",
        downloadURL: URL(string: "https://github.com/valenxi0/Nano/releases/download/v1.0.1/Nano-1.0.1.dmg")!,
        pageURL: URL(string: "https://github.com/valenxi0/Nano/releases/tag/v1.0.1")!,
        notes: """
        Nano 1.0.1 makes the tray faster and the Mixer quieter.

        ### New
        - **Faster tray.** Files appear the moment you drop them.
        - **A quieter Mixer.** Per-app volume remembers where you left it.
        - **Search Quill history.** Find any transcript from the last day.

        ### Changed
        - The island opens straight out of the notch. It no longer fades in.
        - `Esc` closes every card.
        - Long questions show in full on their card.

        ### Install

        Download `Nano-1.0.1.dmg`, open it, and drag Nano into Applications.
        """,
        downloadSize: 12_400_000
    )
}

@MainActor
final class NanoUpdateChecker: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case current(checkedAt: Date)
        case noReleases(checkedAt: Date)
        case available(NanoUpdate)
        case failed(String)
    }

    @Published private(set) var status: Status = .idle

    private let settings: NanoSettings
    private let defaults: UserDefaults
    private let session: URLSession
    private var timer: Timer?
    private var task: Task<Void, Never>?

    /// Automatic checks run at most this often.
    static let interval: TimeInterval = 24 * 60 * 60
    private static let lastCheckedKey = "updates.lastCheckedAt"
    private static let pendingKey = "updates.pending"

    /// A found update is kept, so the menu item, banner, and sidebar dot come
    /// back after a restart. It goes once this version is the one running.
    init(settings: NanoSettings, defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.settings = settings
        self.defaults = defaults
        self.session = session
        if let data = defaults.data(forKey: Self.pendingKey),
           let update = try? JSONDecoder().decode(NanoUpdate.self, from: data),
           Self.isVersion(update.version, newerThan: NanoAppInfo.version) {
            status = .available(update)
        } else {
            defaults.removeObject(forKey: Self.pendingKey)
        }
    }

    private func remember(_ update: NanoUpdate?) {
        if let update, let data = try? JSONEncoder().encode(update) {
            defaults.set(data, forKey: Self.pendingKey)
        } else {
            defaults.removeObject(forKey: Self.pendingKey)
        }
    }

    /// The newer version, kept through a recheck or a failed check: only
    /// an answer from GitHub takes it away.
    var available: NanoUpdate? {
        switch status {
        case let .available(update): update
        case .idle, .checking, .failed:
            storedUpdate().flatMap { Self.isVersion($0.version, newerThan: NanoAppInfo.version) ? $0 : nil }
        case .current, .noReleases: nil
        }
    }

    var lastCheckedAt: Date? {
        defaults.object(forKey: Self.lastCheckedKey) as? Date
    }

    /// Checks now if the last automatic check is a day old, then re-evaluates
    /// every few hours for Macs that stay awake for days.
    func start() {
        checkIfDue()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
        timer.tolerance = 30 * 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func checkIfDue() {
        guard settings.checksForUpdates else { return }
        if let lastCheckedAt, Date().timeIntervalSince(lastCheckedAt) < Self.interval { return }
        checkNow()
    }

    private func storedUpdate() -> NanoUpdate? {
        guard let data = defaults.data(forKey: Self.pendingKey) else { return nil }
        return try? JSONDecoder().decode(NanoUpdate.self, from: data)
    }

    func checkNow() {
        guard status != .checking else { return }
        let cached = available ?? storedUpdate()
        status = .checking
        task = Task { [weak self] in
            guard let self else { return }
            let result = await Self.fetchLatest(
                from: NanoLinks.updateFeed,
                fallbackURL: NanoLinks.latestReleasePage,
                cached: cached,
                session: session
            )
            // Only an answer counts as a check. After a failure the time stays
            // as it was, so the next tick tries again.
            switch result {
            case let .success(update?):
                defaults.set(Date(), forKey: Self.lastCheckedKey)
                let newer = Self.isVersion(update.version, newerThan: NanoAppInfo.version)
                remember(newer ? update : nil)
                status = newer ? .available(update) : .current(checkedAt: Date())
            case .success(nil):
                defaults.set(Date(), forKey: Self.lastCheckedKey)
                remember(nil)
                status = .noReleases(checkedAt: Date())
            case let .failure(message):
                status = .failed(message)
            }
        }
    }

    func download() {
        guard let update = available, Self.isNanoRelease(update.downloadURL) else { return }
        NSWorkspace.shared.open(update.downloadURL)
    }

    func openChangelog() {
        NSWorkspace.shared.open(NanoLinks.changelog)
    }

    /// The feed is only trusted to send the browser to an https address.
    nonisolated static func isSecure(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
    }

    /// A page or download under Nano's own releases on GitHub. Anything the
    /// feed or a cache hands back is checked against this before it opens.
    nonisolated static func isNanoRelease(_ url: URL, repository: String = NanoLinks.repository) -> Bool {
        guard isSecure(url), url.host?.lowercased() == "github.com", url.port == nil, url.user == nil else { return false }
        // The raw path, still percent-encoded: `%2f`, `%5c` and `;` change
        // which page GitHub serves.
        let raw = url.path(percentEncoded: true)
        guard url.absoluteString.lowercased().hasPrefix("https://github.com/"),
              !raw.contains(where: { "%\\;".contains($0) })
        else { return false }
        // Only a release page or one of its downloads: not `releases/new`
        // or `releases/edit/…`.
        let parts = url.pathComponents.filter { $0 != "/" }
        let prefix = repository.lowercased().split(separator: "/").map(String.init) + ["releases"]
        guard parts.count >= prefix.count, parts.prefix(prefix.count).map({ $0.lowercased() }) == prefix,
              !parts.contains(where: { $0 == ".." || $0 == "." || $0.isEmpty })
        else { return false }
        let route = Array(parts.dropFirst(prefix.count))
        switch route.first {
        case "tag": return route.count == 2
        case "download": return route.count == 3
        case "latest": return route.count == 1 || (route.count == 3 && route[1] == "download")
        default: return false
        }
    }

    /// Compares dotted numbers, ignoring a leading "v": 0.10.0 is newer than 0.9.2.
    /// A prerelease comes before its release, so 1.0.0-beta.1 is not newer
    /// than 1.0.0. Build metadata after "+" is ignored.
    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        func parts(_ version: String) -> (numbers: [Int], prerelease: [String]) {
            let trimmed = String(version.trimmingCharacters(in: .whitespaces).drop { $0 == "v" || $0 == "V" })
            let withoutBuild = trimmed.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
                .first.map(String.init) ?? ""
            let pieces = withoutBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
                .map(String.init)
            let numbers = (pieces.first ?? "").split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
            let prerelease = pieces.count > 1 ? pieces[1].split(separator: ".").map(String.init) : []
            return (numbers, prerelease)
        }
        let lhs = parts(candidate)
        let rhs = parts(current)
        for index in 0..<max(lhs.numbers.count, rhs.numbers.count) {
            let left = index < lhs.numbers.count ? lhs.numbers[index] : 0
            let right = index < rhs.numbers.count ? rhs.numbers[index] : 0
            if left != right { return left > right }
        }
        // Same numbers. A release beats a prerelease of itself.
        if lhs.prerelease.isEmpty || rhs.prerelease.isEmpty {
            return lhs.prerelease.isEmpty && !rhs.prerelease.isEmpty
        }
        for index in 0..<max(lhs.prerelease.count, rhs.prerelease.count) {
            guard index < lhs.prerelease.count else { return false }
            guard index < rhs.prerelease.count else { return true }
            let left = lhs.prerelease[index]
            let right = rhs.prerelease[index]
            if left == right { continue }
            switch (Int(left), Int(right)) {
            case let (leftNumber?, rightNumber?): return leftNumber > rightNumber
            case (_?, nil): return false
            case (nil, _?): return true
            case (nil, nil): return left > right
            }
        }
        return false
    }

    struct Feed: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: URL
            let size: Int64?

            enum CodingKeys: String, CodingKey {
                case name, size
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String
        let htmlURL: URL
        let body: String?
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case body
            case assets
        }

        var dmg: Asset? {
            assets.first { $0.name.lowercased().hasSuffix(".dmg") }
        }
    }

    private enum FetchResult: Sendable {
        case success(NanoUpdate?)
        case failure(String)
    }

    private enum WebReleaseRedirect: Equatable {
        case release(tag: String, pageURL: URL)
        case noReleases
        case invalid
    }

    private nonisolated static func normalizedVersion(fromTag tag: String) -> String {
        String(tag.drop { $0 == "v" || $0 == "V" })
    }

    private nonisolated static func mergingCachedDetails(from cached: NanoUpdate?, into update: NanoUpdate) -> NanoUpdate {
        guard let cached, cached.version == update.version else { return update }
        let keepCachedDownload = update.downloadURL == update.pageURL && cached.downloadURL != cached.pageURL
        return NanoUpdate(
            version: update.version,
            downloadURL: keepCachedDownload ? cached.downloadURL : update.downloadURL,
            pageURL: update.pageURL,
            notes: cached.notes,
            downloadSize: update.downloadSize ?? cached.downloadSize
        )
    }

    private nonisolated static func parseWebReleaseRedirect(
        finalURL: URL?,
        repository: String = NanoLinks.repository
    ) -> WebReleaseRedirect {
        guard let url = finalURL,
              isSecure(url),
              url.host?.lowercased() == "github.com"
        else { return .invalid }

        let repoParts = repository.split(separator: "/").map { $0.lowercased() }
        guard repoParts.count == 2 else { return .invalid }

        let pathParts = Array(url.pathComponents.drop { $0 == "/" })
        guard pathParts.count >= 3,
              pathParts[0].lowercased() == repoParts[0],
              pathParts[1].lowercased() == repoParts[1],
              pathParts[2] == "releases"
        else { return .invalid }

        if pathParts.count == 3 { return .noReleases }

        guard pathParts.count == 5, pathParts[3] == "tag" else { return .invalid }
        let tag = pathParts[4]
        guard !normalizedVersion(fromTag: tag).isEmpty else { return .invalid }
        let page = NanoLinks.sourceCode.appendingPathComponent("releases/tag").appendingPathComponent(tag)
        return .release(tag: tag, pageURL: page)
    }

    /// A 404 means no release is published yet (or the repository is private).
    private nonisolated static func fetchLatest(
        from url: URL,
        fallbackURL: URL = NanoLinks.latestReleasePage,
        cached: NanoUpdate? = nil,
        session: URLSession
    ) async -> FetchResult {
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Nano/\(NanoAppInfo.version)", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            if code == 404 { return .success(nil) }
            // Unsigned requests share 60 an hour per address, so behind a VPN
            // or office network the API answers 403 or 429. The release page
            // isn't counted against that.
            if code == 403 || code == 429 {
                let fallback = await fetchLatestFromWeb(from: fallbackURL, cached: cached, session: session)
                if case .success = fallback { return fallback }
                return .failure(String(localized: "GitHub rate-limited update checks"))
            }
            guard code == 200 else { return .failure(String(localized: "The update server answered \(code)")) }
            let feed = try JSONDecoder().decode(Feed.self, from: data)
            let download = feed.dmg?.browserDownloadURL ?? feed.htmlURL
            guard isNanoRelease(download), isNanoRelease(feed.htmlURL) else {
                return .failure(String(localized: "The update information couldn't be read"))
            }
            let notes = feed.body?.trimmingCharacters(in: .whitespacesAndNewlines)
            return .success(NanoUpdate(
                version: normalizedVersion(fromTag: feed.tagName),
                downloadURL: download,
                pageURL: feed.htmlURL,
                notes: notes?.isEmpty == false ? notes : nil,
                downloadSize: feed.dmg?.size
            ))
        } catch is DecodingError {
            return .failure(String(localized: "The update information couldn't be read"))
        } catch {
            return .failure(String(localized: "Couldn't reach GitHub"))
        }
    }

    private nonisolated static func fetchLatestFromWeb(from url: URL, cached: NanoUpdate?, session: URLSession) async -> FetchResult {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("Nano/\(NanoAppInfo.version)", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        do {
            let (_, response) = try await session.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { return .failure(String(localized: "The update server answered \(code)")) }
            switch parseWebReleaseRedirect(finalURL: response.url) {
            case .noReleases:
                return .success(nil)
            case .invalid:
                return .failure(String(localized: "The update information couldn't be read"))
            case let .release(tag, pageURL):
                let version = normalizedVersion(fromTag: tag)
                let candidateDMG = NanoLinks.sourceCode
                    .appendingPathComponent("releases")
                    .appendingPathComponent("download")
                    .appendingPathComponent(tag)
                    .appendingPathComponent("Nano-\(version).dmg")
                let asset = isVersion(version, newerThan: NanoAppInfo.version)
                    ? await probeAsset(at: candidateDMG, session: session)
                    : nil
                return .success(mergingCachedDetails(from: cached, into: NanoUpdate(
                    version: version,
                    downloadURL: asset?.url ?? pageURL,
                    pageURL: pageURL,
                    notes: nil,
                    downloadSize: asset?.size
                )))
            }
        } catch {
            return .failure(String(localized: "Couldn't reach GitHub"))
        }
    }

    private nonisolated static func probeAsset(at url: URL, session: URLSession) async -> (url: URL, size: Int64?)? {
        guard isSecure(url) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("Nano/\(NanoAppInfo.version)", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200,
                  http.url.map(isSecure) == true
            else { return nil }
            let rawSize = http.value(forHTTPHeaderField: "Content-Length").flatMap(Int64.init)
                ?? (http.expectedContentLength > 0 ? http.expectedContentLength : nil)
            let size = rawSize.flatMap { $0 > 0 ? $0 : nil }
            return (url, size)
        } catch {
            return nil
        }
    }
}
