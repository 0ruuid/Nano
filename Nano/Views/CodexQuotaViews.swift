import SwiftUI

/// The same remaining balance is shown in the widget, island, and settings.
struct CodexQuotaSummary: View {
    @ObservedObject var store: CodexQuotaStore
    var detail = false
    var strip = false
    var onIsland = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            if strip {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        DashboardStyle.label(String(localized: "Codex · 7 days"), symbol: "gauge.with.dots.needle.50percent")
                        Spacer(minLength: 0)
                        Text(store.window.map(balance) ?? state)
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    }
                    if let window = store.window {
                        HStack(spacing: 8) {
                            DashboardBar(value: window.remainingPercent / 100)
                                .accessibilityHidden(true)
                            Text(status(for: window, now: now))
                                .font(.system(size: 10))
                                .foregroundStyle(store.error != nil ? Color.orange : secondary)
                                .layoutPriority(1)
                        }
                    }
                }
                .lineLimit(1)
            } else {
                VStack(alignment: .leading, spacing: detail ? 9 : 7) {
                    Text("Codex · 7 days")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(secondary)
                    if let window = store.window {
                        Text(balance(window))
                            .font(DashboardStyle.digits(detail ? 29 : 23))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if onIsland {
                            DashboardBar(value: window.remainingPercent / 100, height: detail ? 5 : 4)
                                .accessibilityHidden(true)
                        } else {
                            ProgressView(value: window.remainingPercent, total: 100)
                                .accessibilityHidden(true)
                        }
                        Text(status(for: window, now: now))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(store.error != nil ? Color.orange : secondary)
                            .lineLimit(detail ? 2 : 1)
                    } else {
                        Text(state)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(secondary)
                            .lineLimit(detail ? 2 : 1)
                    }
                    if detail {
                        if let reset = store.window?.resetsAt {
                            Text("Resets: \(Self.beijingTime(reset)) (Beijing time)")
                        }
                        if let updated = store.updatedAt {
                            Text("Last updated: \(updated.formatted(date: .abbreviated, time: .shortened))")
                        }
                        if let error = store.error {
                            Text(error).foregroundStyle(.orange).lineLimit(2)
                        }
                    }
                }
                .font(.system(size: 11))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var secondary: Color { onIsland ? DashboardStyle.secondary : .secondary }

    private func balance(_ window: NanoUsageWindow) -> String {
        let fraction = window.remainingPercent / 100
        let percent = fraction.formatted(.percent.precision(.fractionLength(0...1)))
        return String(localized: "\(percent) remaining", comment: "Codex quota, shown as the percentage that is left")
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

struct CodexQuotaModuleView: View {
    @ObservedObject var store: CodexQuotaStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CodexQuotaSummary(store: store, detail: true)
            Spacer(minLength: 0)
            HStack {
                Button("Settings") {
                    NotificationCenter.default.post(name: .nanoOpenSettings, object: SettingsDestination.codexQuota.rawValue)
                }
                .islandButton(.secondary)
                Spacer()
                Button(store.isRefreshing ? "Refreshing…" : "Refresh now") { store.refresh() }
                    .islandButton(.secondary)
                    .disabled(!store.isConfigured || store.isRefreshing)
            }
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
        SettingsPage(title: "Codex quota", subtitle: "See your remaining seven-day quota and when it resets.") {
            SettingsCard {
                CodexQuotaSummary(store: store, detail: true, onIsland: false)
                HStack {
                    Button("Open on the island", action: openIsland)
                    Button("Edit Dashboard…") {
                        NotificationCenter.default.post(name: .nanoOpenSettings, object: SettingsDestination.dashboard.rawValue)
                    }
                    Spacer()
                    Button(store.isRefreshing ? "Refreshing…" : "Refresh now") { store.refresh() }
                        .disabled(!store.isConfigured || store.isRefreshing || connecting)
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
