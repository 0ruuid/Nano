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
                    let reference = window.resetsAt.flatMap {
                        CodexWeeklyQuota.referencePercent(at: context.date, resetsAt: $0)
                    }
                    if detail {
                        breakdown(window, reference: reference, now: context.date)
                    } else {
                        widget(window, reference: reference, now: context.date)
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

    private func breakdown(_ window: NanoUsageWindow, reference: Double?, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(percent(window.remainingPercent))
                    .font(DashboardStyle.digits(30))
                Text("Remaining")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(secondary)
                Spacer(minLength: 0)
            }
            meter(window, height: 8)
            HStack(spacing: 8) {
                provider
                Spacer(minLength: 6)
                usageComparison(window, reference: reference)
            }
            Rectangle().fill(track).frame(height: 1)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(status(for: window, now: now))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(store.error != nil ? Color.orange : secondary)
                    if let reset = window.resetsAt {
                        Text("Resets: \(Self.beijingTime(reset)) (Beijing time)")
                            .foregroundStyle(secondary)
                    }
                }
            }
        }
        .font(.system(size: 11))
        .help(store.error ?? String(localized: "Refreshes automatically"))
    }

    private func widget(_ window: NanoUsageWindow, reference: Double?, now: Date) -> some View {
        VStack(alignment: .leading, spacing: strip ? 2 : 8) {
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
                meter(window, height: 3)
                resetStatus(window, now: now)
            } else {
                provider
                Text("\(percent(window.remainingPercent)) remaining").font(DashboardStyle.digits(22))
                meter(window, height: 6)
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
            let guide = usageValue("Usage guide", percent: reference)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: strip ? 8 : 12) {
                    used
                    guide
                }
                .fixedSize(horizontal: true, vertical: false)
                if detail {
                    VStack(alignment: .trailing, spacing: 4) {
                        used
                        guide
                    }
                } else {
                    guide
                }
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

    private func meter(_ window: NanoUsageWindow, height: CGFloat) -> some View {
        DashboardBar(value: window.remainingPercent / 100, height: height, tint: tint, track: track)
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
