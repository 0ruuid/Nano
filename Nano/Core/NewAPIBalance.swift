import Combine
import Foundation

enum NewAPIBalanceError: LocalizedError {
    case invalidAddress, invalidToken, denied, invalidResponse, keychain, network

    var errorDescription: String? {
        switch self {
        case .invalidAddress: String(localized: "Enter an HTTPS server address.")
        case .invalidToken: String(localized: "Enter an access token beginning with nap_.")
        case .denied: String(localized: "Access denied. Check the token’s Profile → View permission.")
        case .invalidResponse: String(localized: "The server did not return a valid balance.")
        case .keychain: String(localized: "Nano could not access the saved balance connection in Keychain.")
        case .network: String(localized: "Could not reach the balance server.")
        }
    }
}

struct NewAPIBalance: Equatable, Sendable {
    let amount: Decimal
    let currencyCode: String
    let customSymbol: String?

    var formatted: String {
        if let customSymbol {
            return customSymbol + amount.formatted(.number.precision(.fractionLength(2)))
        }
        let style = Decimal.FormatStyle.Currency(code: currencyCode).precision(.fractionLength(2))
        return amount.formatted(currencyCode == "USD" ? style.locale(Locale(identifier: "en_US")) : style)
    }
}

enum NewAPIBalanceClient {
    private struct Envelope<Payload: Decodable>: Decodable {
        let success: Bool
        let data: Payload?
    }

    private struct Account: Decodable {
        let quota: Decimal
    }

    private struct Status: Decodable {
        let quotaPerUnit: Decimal
        let quotaDisplayType: String
        let usdExchangeRate: Decimal?
        let customCurrencyExchangeRate: Decimal?
        let customCurrencySymbol: String?
    }

    static func baseURL(_ address: String) throws -> URL {
        guard var components = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "https", components.host?.isEmpty == false,
              components.user == nil, components.password == nil, components.query == nil, components.fragment == nil
        else { throw NewAPIBalanceError.invalidAddress }
        let path = components.percentEncodedPath
        if let overview = path.range(of: "/dashboard/overview", options: .backwards),
           path[overview.upperBound...].isEmpty || path[overview.upperBound...] == "/" {
            components.percentEncodedPath = String(path[..<overview.lowerBound])
        }
        if components.percentEncodedPath.hasSuffix("/") { components.percentEncodedPath.removeLast() }
        guard let url = components.url else { throw NewAPIBalanceError.invalidAddress }
        return url
    }

    static func requests(address: String, token: String) throws -> (account: URLRequest, status: URLRequest) {
        let url = try baseURL(address)
        guard token.hasPrefix("nap_"), token.count > 4, !token.contains(where: { $0.isWhitespace || $0.isNewline })
        else { throw NewAPIBalanceError.invalidToken }

        func request(_ path: String) -> URLRequest {
            var request = URLRequest(url: url.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            return request
        }
        var account = request("api/user/self")
        account.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return (account, request("api/status"))
    }

    static func parse(account: Data, status: Data) throws -> NewAPIBalance {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let user = try? decoder.decode(Envelope<Account>.self, from: account), user.success,
              let quota = user.data?.quota, quota.isFinite,
              let server = try? decoder.decode(Envelope<Status>.self, from: status), server.success,
              let settings = server.data, settings.quotaPerUnit.isFinite, settings.quotaPerUnit > 0
        else { throw NewAPIBalanceError.invalidResponse }

        let usd = quota / settings.quotaPerUnit
        switch settings.quotaDisplayType {
        case "USD", "TOKENS":
            return NewAPIBalance(amount: usd, currencyCode: "USD", customSymbol: nil)
        case "CNY":
            guard let rate = settings.usdExchangeRate, rate.isFinite, rate > 0 else { throw NewAPIBalanceError.invalidResponse }
            return NewAPIBalance(amount: usd * rate, currencyCode: "CNY", customSymbol: nil)
        case "CUSTOM":
            guard let rate = settings.customCurrencyExchangeRate, rate.isFinite, rate > 0,
                  let symbol = settings.customCurrencySymbol, !symbol.isEmpty else { throw NewAPIBalanceError.invalidResponse }
            return NewAPIBalance(amount: usd * rate, currencyCode: "USD", customSymbol: symbol)
        default:
            throw NewAPIBalanceError.invalidResponse
        }
    }

    static func fetch(address: String, token: String) async throws -> NewAPIBalance {
        let requests = try requests(address: address, token: token)
        async let status = response(to: requests.status)
        return try await parse(account: response(to: requests.account), status: status)
    }

    private static func response(to request: URLRequest) async throws -> Data {
        let (data, response) = try await QuotaHTTP.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw NewAPIBalanceError.invalidResponse }
        if status == 401 || status == 403 { throw NewAPIBalanceError.denied }
        guard status == 200 else { throw NewAPIBalanceError.invalidResponse }
        return data
    }
}

@MainActor
final class NewAPIBalanceStore: ObservableObject {
    @Published private(set) var address: String?
    @Published private(set) var balance: NewAPIBalance?
    @Published private(set) var error: String?

    private struct Connection: Codable {
        let address: String
        let token: String
    }

    private static let account = "new-api"
    private var connection: Connection?
    private var refreshTask: Task<Void, Never>?
    private var enabled = false
    private var revision = 0

    func start() {
        guard !enabled else { return }
        enabled = true
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        do {
            connection = try QuotaKeychain.load(Connection.self, account: Self.account)
            address = connection?.address
            refresh()
        } catch {
            self.error = NewAPIBalanceError.keychain.localizedDescription
        }
    }

    func stop() {
        enabled = false
        clear()
    }

    func connect(address: String, token: String) async throws {
        let address = try NewAPIBalanceClient.baseURL(address).absoluteString
        let entered = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = entered.isEmpty && connection?.address == address ? connection?.token ?? "" : entered
        let revision = revision
        let balance = try await NewAPIBalanceClient.fetch(address: address, token: token)
        try Task.checkCancellation()
        guard revision == self.revision else { throw CancellationError() }

        let updated = Connection(address: address, token: token)
        try save(updated)
        connection = updated
        self.address = address
        self.balance = balance
        error = nil
        self.revision += 1
        refresh(immediately: false)
    }

    func disconnect() throws {
        try save(nil)
        clear()
    }

    private func save(_ connection: Connection?) throws {
        do {
            try QuotaKeychain.save(connection, account: Self.account)
        } catch {
            throw NewAPIBalanceError.keychain
        }
    }

    private func clear() {
        revision += 1
        refreshTask?.cancel()
        refreshTask = nil
        connection = nil
        address = nil
        balance = nil
        error = nil
    }

    private func refresh(immediately: Bool = true) {
        refreshTask?.cancel()
        guard enabled, let connection else { return }
        refreshTask = Task { [weak self] in
            if !immediately { try? await Task.sleep(for: .seconds(300)) }
            while !Task.isCancelled {
                do {
                    let balance = try await NewAPIBalanceClient.fetch(address: connection.address, token: connection.token)
                    guard !Task.isCancelled else { return }
                    self?.balance = balance
                    self?.error = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.error = Self.message(error)
                }
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    static func message(_ error: Error) -> String {
        (error as? NewAPIBalanceError ?? .network).localizedDescription
    }
}
