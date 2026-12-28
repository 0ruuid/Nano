import SwiftUI

/// One quota snapshot, with the same reading order on the dashboard and in details.
struct CodexQuotaSummary: View {
    @ObservedObject var store: CodexQuotaStore
    var detail = false
    var strip = false
    var onIsland = true

    private var tint: Color { AgentProviderID.codex.accentColor }
    private var secondary: Color { onIsland ? DashboardStyle.secondary : .secondary }
    private var track: Color { onIsland ? .white.opacity(0.12) : .primary.opacity(0.1) }

    var body: some View {
        Group {
            if let window = store.window {
                let start = window.resetsAt?.addingTimeInterval(-CodexWeeklyQuota.duration) ?? .now
                TimelineView(.periodic(from: start, by: 60)) { context in
                    let day = window.resetsAt.flatMap {
                        CodexWeeklyQuota.dayNumber(at: context.date, resetsAt: $0)
                    }
                    if detail {
                        breakdown(window, day: day, now: context.date)
                    } else {
                        widget(window, day: day, now: context.date)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: strip ? 4 : 9) {
                    provider
                    Text(state)
                        .font(.system(size: strip ? 10 : 12, weight: .medium))
                        .foregroundStyle(secondary)
                        .lineLimit(detail ? 2 : 1)
                    if detail, let error = store.error {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                            .lineLimit(2)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var provider: some View {
        HStack(spacing: 6) {
            AgentBrandMark(provider: .codex, size: strip ? 12 : 16)
                .accessibilityHidden(true)
            Text(verbatim: "Codex")
                .font(.system(size: strip ? 11 : 13, weight: .semibold))
                .lineLimit(1)
            Text("7 days")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(secondary)
                .lineLimit(1)
        }
    }

    private func breakdown(_ window: NanoUsageWindow, day: Int?, now: Date) -> some View {
        let reference = day.map(CodexWeeklyQuota.referencePercent(on:))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                AgentBrandMark(provider: .codex, size: 15).accessibilityHidden(true)
                Text(verbatim: "Codex").font(.system(size: 13, weight: .semibold))
                if let day {
                    Text("Day \(day) of \(CodexWeeklyQuota.days)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(secondary)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(percent(window.remainingPercent))
                    .font(DashboardStyle.digits(40))
                    .tracking(-1.2)
                Text("Remaining")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(secondary)
                Spacer(minLength: 6)
                Label(status(for: window, now: now), systemImage: "clock")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(store.error == nil ? secondary : Color.orange)
                    .help(resetHelp(window))
            }
            segmentedMeter(used: window.usedPercent, day: day, height: 7)
            HStack(spacing: 8) {
                Circle().fill(tint).frame(width: 6, height: 6).accessibilityHidden(true)
                usageValue("Used", percent: window.usedPercent)
                Spacer(minLength: 6)
                if let reference {
                    Capsule().fill(secondary).frame(width: 2, height: 9).accessibilityHidden(true)
                    usageValue("Today’s guide", percent: reference)
                }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(quotaSurface, in: RoundedRectangle(cornerRadius: 17))
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(track.opacity(0.65), lineWidth: 1) }
    }

    private func widget(_ window: NanoUsageWindow, day: Int?, now: Date) -> some View {
        let reference = day.map(CodexWeeklyQuota.referencePercent(on:))
        return VStack(alignment: .leading, spacing: strip ? 2 : 8) {
            if strip {
                HStack(spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        provider.fixedSize(horizontal: true, vertical: false)
                        Text(verbatim: "Codex").font(.system(size: 11, weight: .semibold))
                    }
                    Spacer(minLength: 4)
                    Text("\(percent(window.remainingPercent)) remaining")
                        .font(DashboardStyle.digits(11))
                        .fixedSize()
                }
                if let reference {
                    usageComparison(window, reference: reference)
                }
                segmentedMeter(used: window.usedPercent, day: day, height: 3)
                resetStatus(window, now: now)
            } else {
                provider
                Text("\(percent(window.remainingPercent)) remaining").font(DashboardStyle.digits(22))
                segmentedMeter(used: window.usedPercent, day: day, height: 6)
                if let reference {
                    usageComparison(window, reference: reference)
                }
                resetStatus(window, now: now)
            }
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private func usageComparison(_ window: NanoUsageWindow, reference: Double?) -> some View {
        let used = usageValue("Used", percent: window.usedPercent)
        if let reference {
            let guide = usageValue("Today’s guide", percent: reference)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: strip ? 8 : 12) {
                    used
                    guide
                }
                .fixedSize(horizontal: true, vertical: false)
                guide
            }
        } else {
            used
        }
    }

    private func usageValue(_ label: LocalizedStringKey, percent value: Double) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: strip ? 10 : 11))
                .foregroundStyle(secondary)
            Text(percent(value))
                .font(DashboardStyle.digits(detail ? 13 : 11))
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var quotaSurface: Color { onIsland ? .white.opacity(0.05) : .primary.opacity(0.035) }

    private func segmentedMeter(used: Double, day: Int?, height: CGFloat) -> some View {
        let count = CodexWeeklyQuota.days
        let markerHeight = height + (strip ? 3 : 6)
        return GeometryReader { geometry in
            let gap = min(height * 0.5, geometry.size.width / CGFloat(count * 2))
            let segment = max(0, (geometry.size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            ZStack(alignment: .leading) {
                HStack(spacing: gap) {
                    ForEach(0..<count, id: \.self) { index in
                        let fraction = min(1, max(0, used / 100 * Double(count) - Double(index)))
                        Capsule().fill(track)
                            .overlay(alignment: .leading) {
                                Capsule().fill(tint).frame(width: segment * fraction)
                            }
                            .frame(width: segment, height: height)
                    }
                }
                if let day {
                    let boundary = CGFloat(day) * segment + (CGFloat(day) - 0.5) * gap
                    Capsule().fill(secondary)
                        .frame(width: 2, height: markerHeight)
                        .offset(x: max(0, min(geometry.size.width - 2, boundary - 1)))
                }
            }
            .frame(height: markerHeight)
        }
        .frame(height: markerHeight)
        .accessibilityHidden(true)
    }

    private func resetStatus(_ window: NanoUsageWindow, now: Date) -> some View {
        Text(status(for: window, now: now))
            .font(.system(size: strip ? 10 : 11, weight: .medium))
            .foregroundStyle(store.error != nil ? Color.orange : secondary)
    }

    private func percent(_ value: Double) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(0...1)))
    }

    private var state: String {
        if store.isRefreshing { return String(localized: "Loading…") }
        if store.error != nil { return String(localized: "Usage unavailable") }
        return store.isConfigured ? String(localized: "Waiting for quota update") : String(localized: "Connect Grafana in Settings")
    }

    private func status(for window: NanoUsageWindow, now: Date) -> String {
        let seconds = window.resetsAt.map { Int($0.timeIntervalSince(now).rounded(.up)) } ?? 0
        guard seconds > 0 else { return String(localized: "Waiting for quota update") }
        let countdown = NanoUsageFormat.countdown(seconds: max(seconds, 60))
        return store.error == nil ? String(localized: "Resets in \(countdown)") : String(localized: "Quota not updated")
    }

    private static func beijingTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened,
                                        timeZone: TimeZone(identifier: "Asia/Shanghai")!))
    }

    private func resetHelp(_ window: NanoUsageWindow) -> String {
        if let error = store.error { return error }
        if let date = window.resetsAt {
            return String(localized: "Resets: \(Self.beijingTime(date)) (Beijing time)")
        }
        return String(localized: "Waiting for quota update")
    }
}

struct AgentBalanceBadge: View {
    @ObservedObject var store: NewAPIBalanceStore
    var onIsland = true

    var body: some View {
        if let balance = store.balance {
            HStack(spacing: 6) {
                Image(systemName: "creditcard").accessibilityHidden(true)
                Text("Balance")
                Text(balance.formatted)
                    .font(DashboardStyle.digits(15))
                    .foregroundStyle(onIsland ? .white : .primary)
                    .lineLimit(1)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(onIsland ? .white.opacity(0.65) : .secondary)
            .padding(.horizontal, 9)
            .frame(height: 29)
            .background(onIsland ? .white.opacity(0.055) : .primary.opacity(0.05), in: Capsule())
            .overlay { Capsule().strokeBorder(onIsland ? .white.opacity(0.09) : .primary.opacity(0.1), lineWidth: 1) }
            .opacity(store.error == nil ? 1 : 0.72)
            .accessibilityElement(children: .combine)
            .help(store.error ?? String(localized: "Balance"))
        }
    }
}

struct CodexQuotaSettingsPane: View {
    @ObservedObject var store: CodexQuotaStore
    let openIsland: () -> Void
    @State private var connection = CodexQuotaConnection()
    @State private var secret = ""
    @State private var message: String?
    @State private var connecting = false
    @State private var connectTask: Task<Void, Never>?
    @State private var confirmsDisconnect = false

    var body: some View {
        SettingsPage(title: "Agent Quota", subtitle: "See your remaining seven-day quota and when it resets.") {
            SettingsCard {
                CodexQuotaSummary(store: store, detail: true, onIsland: false)
                HStack {
                    Button("Open on the island", action: openIsland)
                    Button("Edit Dashboard…") {
                        NotificationCenter.default.post(name: .nanoOpenSettings, object: SettingsDestination.dashboard.rawValue)
                    }
                    Spacer()
                    AgentBalanceBadge(store: store.balanceStore, onIsland: false)
                }
                .controlSize(.small)
            }
            SettingsSection("Grafana connection", footer: "Nano queries Grafana over HTTPS. Credentials are stored in this Mac’s Keychain.") {
                Group {
                    field("Grafana address", text: $connection.address, prompt: "https://grafana.example.com")
                    field("Data source UID", text: $connection.datasource)
                    field("Organization ID", text: $connection.organization, prompt: "Optional")
                    field("Host label", text: $connection.host, prompt: "Optional")
                    SettingsRow("Authentication") {
                        Picker("Authentication", selection: $connection.authentication) {
                            ForEach(CodexQuotaConnection.Authentication.allCases) { method in
                                Text(method.title).tag(method)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    if connection.authentication == .basic { field("Username", text: $connection.username) }
                    let title: LocalizedStringKey = connection.authentication == .basic ? "Password" : "Service account token"
                    SettingsRow(connection.authentication == .basic ? "Password" : "Service account token") {
                        SecureField(title, text: $secret, prompt: savedSecretPrompt)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 245)
                    }
                }
                .disabled(connecting)
                SettingsRow("Test and save", subtitle: "If more than one seven-day quota matches, fill in the host label.") {
                    if store.isConfigured {
                        Button("Disconnect", role: .destructive) { confirmsDisconnect = true }
                            .disabled(connecting)
                    }
                    Button(connecting ? "Connecting…" : "Test and save", action: connect)
                        .disabled(connecting)
                }
                if let message {
                    Text(message).font(.system(size: 11)).foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
            }
            AgentBalanceSettings(store: store.balanceStore)
        }
        .onAppear {
            store.start()
            connection = store.connection ?? CodexQuotaConnection()
        }
        .onDisappear {
            connectTask?.cancel()
            connectTask = nil
            connecting = false
            secret = ""
        }
        .confirmationDialog("Disconnect Grafana?", isPresented: $confirmsDisconnect) {
            Button("Disconnect", role: .destructive) { disconnect() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var savedSecretPrompt: Text? {
        guard let saved = store.connection, connection.canReuseSecret(from: saved) else { return nil }
        return Text("Saved in Keychain")
    }

    private func field(_ label: LocalizedStringResource, text: Binding<String>, prompt: LocalizedStringKey? = nil) -> some View {
        SettingsRow(label) {
            TextField(text: text, prompt: prompt.map { Text($0) }) { Text(label) }
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .frame(width: 245)
        }
    }

    private func connect() {
        let draft = connection
        let entered = secret
        message = nil
        connecting = true
        connectTask = Task { @MainActor in
            do {
                try await store.connect(draft, secret: entered)
                guard !Task.isCancelled else { return }
                secret = ""
                message = nil
            } catch {
                guard !Task.isCancelled else { return }
                message = CodexQuotaStore.message(error)
            }
            connecting = false
            connectTask = nil
        }
    }

    private func disconnect() {
        do {
            try store.disconnect()
            connection = CodexQuotaConnection()
            secret = ""
            message = nil
        } catch {
            message = CodexQuotaStore.message(error)
        }
    }
}

private struct AgentBalanceSettings: View {
    @ObservedObject var store: NewAPIBalanceStore
    @State private var address = ""
    @State private var token = ""
    @State private var message: String?
    @State private var connectTask: Task<Void, Never>?
    @State private var confirmsDisconnect = false

    var body: some View {
        SettingsSection("Balance connection", footer: "In Security & Access, create a nap_ access token with Profile → View. Nano stores the token in Keychain.") {
            SettingsRow("Server address") {
                TextField("Server address", text: $address, prompt: Text("https://example.com"))
                    .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 245)
                    .disabled(connectTask != nil)
            }
            SettingsRow("Access token") {
                SecureField("Access token", text: $token, prompt: tokenPrompt)
                    .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 245)
                    .disabled(connectTask != nil)
            }
            SettingsRow("Test and save") {
                if store.address != nil {
                    Button("Disconnect", role: .destructive) { confirmsDisconnect = true }
                        .disabled(connectTask != nil)
                }
                Button(connectTask == nil ? "Test and save" : "Connecting…", action: connect)
                    .disabled(connectTask != nil || address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let message = message ?? store.error {
                Text(message).font(.system(size: 11)).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
        }
        .onAppear { address = store.address ?? "" }
        .onChange(of: store.address) { previous, current in
            if address.isEmpty || address == previous { address = current ?? "" }
        }
        .onDisappear {
            connectTask?.cancel()
            connectTask = nil
            token = ""
        }
        .confirmationDialog("Disconnect balance?", isPresented: $confirmsDisconnect) {
            Button("Disconnect", role: .destructive) { disconnect() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var tokenPrompt: Text? {
        guard let saved = store.address,
              (try? NewAPIBalanceClient.baseURL(address).absoluteString) == saved else { return nil }
        return Text("Saved in Keychain")
    }

    private func connect() {
        let address = address
        let token = token
        message = nil
        connectTask = Task { @MainActor in
            do {
                try await store.connect(address: address, token: token)
                guard !Task.isCancelled else { return }
                self.address = store.address ?? address
                self.token = ""
            } catch {
                guard !Task.isCancelled else { return }
                message = NewAPIBalanceStore.message(error)
            }
            connectTask = nil
        }
    }

    private func disconnect() {
        do {
            try store.disconnect()
            address = ""
            token = ""
            message = nil
        } catch {
            message = NewAPIBalanceStore.message(error)
        }
    }
}
