import Combine
import Foundation
import Security

struct CodexQuotaConnection: Codable, Sendable {
    enum Authentication: String, Codable, CaseIterable, Identifiable {
        case basic, token
        var id: Self { self }
        var title: String {
            switch self {
            case .basic: String(localized: "Username and password")
            case .token: String(localized: "Service account token")
            }
        }
    }

    var address = ""
    var datasource = ""
    var organization = ""
    var host = ""
    var authentication: Authentication = .basic
    var username = ""
    var account: String?

    func request(secret: String) throws -> URLRequest {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let datasource = datasource.trimmingCharacters(in: .whitespacesAndNewlines)
        var endpoint: URLComponents
        guard let components = URLComponents(string: address), components.scheme?.lowercased() == "https",
              components.host?.isEmpty == false, components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              datasource.range(of: #"^[a-zA-Z0-9_-]+$"#, options: .regularExpression) != nil
        else { throw CodexQuotaError.invalidAddress }
        endpoint = components
        let base = components.percentEncodedPath.hasSuffix("/")
            ? String(components.percentEncodedPath.dropLast()) : components.percentEncodedPath
        endpoint.percentEncodedPath = base + "/api/datasources/proxy/uid/\(datasource)/api/v1/query"
        endpoint.queryItems = [URLQueryItem(name: "query", value: #"{__name__=~"codex_limit_(used_percent|reset_timestamp_seconds|window_seconds)",limit_id="codex"}"#)]
        guard let url = endpoint.url else { throw CodexQuotaError.invalidAddress }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let organization = organization.trimmingCharacters(in: .whitespacesAndNewlines)
        if !organization.isEmpty {
            guard let org = Int(organization), org > 0 else { throw CodexQuotaError.invalidOrganization }
            request.setValue(String(org), forHTTPHeaderField: "X-Grafana-Org-Id")
        }
        guard !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !secret.contains(where: \.isNewline) else { throw CodexQuotaError.credentials }
        switch authentication {
        case .basic:
            let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !username.isEmpty, !username.contains(":"), !username.contains(where: \.isNewline) else {
                throw CodexQuotaError.credentials
            }
            let encoded = Data("\(username):\(secret)".utf8).base64EncodedString()
            request.setValue("Basic \(encoded)", forHTTPHeaderField: "Authorization")
        case .token:
            guard !secret.contains(where: \.isWhitespace) else { throw CodexQuotaError.credentials }
            request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    /// Never reuse a saved secret when the user edits its destination or identity.
    func canReuseSecret(from saved: Self) -> Bool {
        address == saved.address && datasource == saved.datasource && organization == saved.organization
            && authentication == saved.authentication && (authentication == .token || username == saved.username)
    }
}

enum CodexQuotaError: LocalizedError, Equatable {
    case invalidAddress, invalidOrganization, credentials, denied, invalidResponse, noWindow, ambiguous, incomplete, keychain, network

    var errorDescription: String? {
        switch self {
        case .invalidAddress: String(localized: "Enter an HTTPS Grafana address and a data source UID.")
        case .invalidOrganization: String(localized: "Organization ID must be a positive number.")
        case .credentials: String(localized: "Enter valid Grafana credentials. Usernames cannot contain colons.")
        case .denied: String(localized: "Grafana denied access. Check the credentials and data source permissions.")
        case .invalidResponse: String(localized: "Grafana did not return a valid quota response.")
        case .noWindow: String(localized: "No seven-day Codex quota was found.")
        case .ambiguous: String(localized: "Several seven-day quotas matched. Enter the account label and, if needed, the host label.")
        case .incomplete: String(localized: "The quota or reset time is missing or invalid.")
        case .keychain: String(localized: "Nano could not access the saved Grafana credentials in Keychain.")
        case .network: String(localized: "Could not reach Grafana. Check the address and try again.")
        }
    }
}

enum CodexWeeklyQuota {
    static let days = 7
    private static let day: TimeInterval = 24 * 60 * 60
    static let duration = Double(days) * day

    static func referencePercent(at date: Date, resetsAt: Date) -> Double? {
        dayNumber(at: date, resetsAt: resetsAt).map(referencePercent(on:))
    }

    static func referencePercent(on day: Int) -> Double {
        Double(day) / Double(days) * 100
    }

    static func dayNumber(at date: Date, resetsAt: Date) -> Int? {
        let offset = date.timeIntervalSince(resetsAt)
        guard (-duration..<duration).contains(offset) else { return nil }
        // The last reported reset also anchors the next week while Grafana refreshes.
        let elapsedDays = Int((offset < 0 ? offset + duration : offset) / day)
        return elapsedDays + 1
    }
}

enum CodexQuotaClient {
    private struct Response: Decodable {
        struct Payload: Decodable {
            let resultType: String
            let result: [Sample]
        }
        let status: String
        let data: Payload?
    }

    private struct Sample: Decodable {
        let metric: [String: String]
        let number: Double?

        enum CodingKeys: String, CodingKey { case metric, value }

        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            metric = try fields.decode([String: String].self, forKey: .metric)
            if var values = try? fields.nestedUnkeyedContainer(forKey: .value),
               (try? values.decode(Double.self)) != nil,
               let value = try? values.decode(String.self) {
                number = Double(value)
            } else {
                number = nil
            }
        }
    }

    static func parse(_ data: Data, host: String, account: String? = nil) throws -> NanoUsageWindow {
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              response.status == "success", let payload = response.data, payload.resultType == "vector"
        else { throw CodexQuotaError.invalidResponse }
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let account = account?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rows = payload.result.filter { $0.metric["limit_id"] == "codex" }
        let weeks = rows.filter {
            $0.metric["__name__"] == "codex_limit_window_seconds" && $0.number == CodexWeeklyQuota.duration
                && (host.isEmpty || $0.metric["host"] == host)
                && (account.isEmpty || $0.metric["account"] == account)
        }
        guard let week = weeks.first else { throw CodexQuotaError.noWindow }
        guard weeks.count == 1 else { throw CodexQuotaError.ambiguous }
        let keys = ["host", "account", "limit_id", "limit_name", "window"]
        func value(_ name: String) throws -> Double {
            let rows = rows.filter { row in
                row.metric["__name__"] == name && keys.allSatisfy { row.metric[$0] == week.metric[$0] }
            }
            guard rows.count < 2 else { throw CodexQuotaError.ambiguous }
            guard let value = rows.first?.number, value.isFinite else { throw CodexQuotaError.incomplete }
            return value
        }
        let used = try value("codex_limit_used_percent")
        let reset = try value("codex_limit_reset_timestamp_seconds")
        guard (0...100).contains(used), reset > 0, reset <= 253_402_300_799 else { throw CodexQuotaError.incomplete }
        return NanoUsageWindow(id: "codex.grafana.weekly", label: "7d", usedPercent: used,
                               resetsAt: Date(timeIntervalSince1970: reset), resetAfterSeconds: nil)
    }

    static func fetch(_ connection: CodexQuotaConnection, secret: String) async throws -> NanoUsageWindow {
        let request = try connection.request(secret: secret)
        let (data, response) = try await QuotaHTTP.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw CodexQuotaError.invalidResponse }
        if [401, 403].contains(response.statusCode) { throw CodexQuotaError.denied }
        guard response.statusCode == 200 else { throw CodexQuotaError.invalidResponse }
        return try parse(data, host: connection.host, account: connection.account)
    }
}

enum QuotaHTTP {
    // Keep credentials on the configured origin.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()

    static func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request, delegate: NoRedirects())
    }
}

@MainActor
final class CodexQuotaStore: ObservableObject {
    @Published private(set) var connection: CodexQuotaConnection?
    @Published private(set) var window: NanoUsageWindow?
    @Published private(set) var error: String?
    @Published private(set) var isRefreshing = false
    let balanceStore = NewAPIBalanceStore()

    private var enabled = false
    private var loaded = false
    private var timer: Timer?
    private var refreshTask: Task<Void, Never>?
    private var secret: String?

    var isConfigured: Bool { connection != nil }

    func start() {
        guard !enabled else { return }
        enabled = true
        balanceStore.start()
        loadIfNeeded()
        refresh()
    }

    func stop() {
        balanceStore.stop()
        clearConnection()
    }

    private func clearConnection() {
        enabled = false
        timer?.invalidate()
        timer = nil
        refreshTask?.cancel()
        refreshTask = nil
        isRefreshing = false
        secret = nil
        loaded = false
        connection = nil
        window = nil
        error = nil
    }

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        do {
            let saved = try QuotaKeychain.load(Record.self, account: "grafana")
            connection = saved?.connection
            secret = saved?.secret
        } catch {
            self.error = Self.message(error)
        }
    }

    /// Save only after the supplied connection returned a usable quota.
    func connect(_ draft: CodexQuotaConnection, secret entered: String) async throws {
        let value = if !entered.isEmpty { entered }
            else if let connection, draft.canReuseSecret(from: connection) { secret ?? "" }
            else { "" }
        let window = try await CodexQuotaClient.fetch(draft, secret: value)
        try Task.checkCancellation()
        try QuotaKeychain.save(Record(connection: draft, secret: value), account: "grafana")
        // A refresh for the previous connection must not overwrite this one.
        refreshTask?.cancel()
        refreshTask = nil
        isRefreshing = false
        loaded = true
        connection = draft
        secret = value
        publish(window)
        scheduleRefresh()
    }

    func disconnect() throws {
        try QuotaKeychain.save(nil as Record?, account: "grafana")
        let wasEnabled = enabled
        clearConnection()
        enabled = wasEnabled
        loaded = true
    }

    private func refresh() {
        guard enabled, let connection, let secret, refreshTask == nil else { return }
        timer?.invalidate()
        timer = nil
        isRefreshing = true
        refreshTask = Task { [weak self] in
            do {
                let window = try await CodexQuotaClient.fetch(connection, secret: secret)
                guard !Task.isCancelled, let self else { return }
                publish(window)
            } catch {
                guard !Task.isCancelled else { return }
                self?.error = Self.message(error)
            }
            guard let self else { return }
            isRefreshing = false
            refreshTask = nil
            scheduleRefresh()
        }
    }

    private func publish(_ window: NanoUsageWindow) {
        self.window = window
        error = nil
    }

    private func scheduleRefresh() {
        timer?.invalidate()
        guard enabled, isConfigured else { return }
        let timer = Timer(timeInterval: 300, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer.tolerance = 30
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    static func message(_ error: Error) -> String {
        (error as? CodexQuotaError)?.localizedDescription ?? CodexQuotaError.network.localizedDescription
    }

    private struct Record: Codable {
        let connection: CodexQuotaConnection
        let secret: String
    }
}

enum QuotaKeychain {
    private static func query(account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.nanoapp.Nano") + ".codex-quota",
         kSecAttrAccount as String: account]
    }

    static func load<Record: Decodable>(_ type: Record.Type, account: String) throws -> Record? {
        var lookup = query(account: account)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let record = try? JSONDecoder().decode(type, from: data)
        else { throw CodexQuotaError.keychain }
        return record
    }

    static func save<Record: Encodable>(_ record: Record?, account: String) throws {
        let query = query(account: account)
        guard let record else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw CodexQuotaError.keychain }
            return
        }
        let data = try JSONEncoder().encode(record)
        let values = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            let item = query.merging(values) { _, value in value }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw CodexQuotaError.keychain }
        } else if status != errSecSuccess {
            throw CodexQuotaError.keychain
        }
    }
}
