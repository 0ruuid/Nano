import AppKit
import Foundation

/// A sound when an agent needs you, and a card when a usage window passes a
/// threshold. Stored as one value in settings.
struct AgentAlertPreferences: Codable, Equatable, Sendable {
    /// A sound when an approval or question card appears.
    var soundsEnabled = true
    var usageAlertsEnabled = true
    /// Percent used at which a usage window is announced.
    var usageThreshold = 80

    static let usageThresholdChoices = [50, 70, 80, 90]

    init() {}

    /// Missing or out-of-range fields fall back to their defaults, so a
    /// field added later never resets the others.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AgentAlertPreferences()
        soundsEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .soundsEnabled)) ?? defaults.soundsEnabled
        usageAlertsEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .usageAlertsEnabled))
            ?? defaults.usageAlertsEnabled
        let threshold = (try? container.decodeIfPresent(Int.self, forKey: .usageThreshold)) ?? defaults.usageThreshold
        usageThreshold = Self.usageThresholdChoices.contains(threshold) ? threshold : defaults.usageThreshold
    }
}

// MARK: - Usage alerts

/// A usage window past the user's threshold.
struct AgentUsageAlert: Equatable, Sendable {
    let provider: AgentProviderID
    let window: NanoUsageWindow

    var key: String { AgentUsageAlertTracker.key(provider: provider, windowID: window.id) }
}

/// Decides which usage windows to announce, once per reset period.
///
/// Stored between launches so a window already announced is not announced
/// again when Nano restarts.
struct AgentUsageAlertTracker: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var alerted = false
        /// The reset time of the period that was announced, when known.
        var alertedResetsAt: Double?
    }

    var entries: [String: Entry] = [:]

    /// Providers report a period's end with a few seconds of drift between
    /// fetches (Codex sends seconds-until-reset); periods are hours apart.
    static let periodTolerance: TimeInterval = 15 * 60
    /// Usage this far under the threshold counts as a new period when the
    /// window has no reset time.
    static let rearmMargin: Double = 10

    static func key(provider: AgentProviderID, windowID: String) -> String {
        "\(provider.rawValue)|\(windowID)"
    }

    mutating func evaluate(_ windows: [(AgentProviderID, NanoUsageWindow)], threshold: Double) -> [AgentUsageAlert] {
        var alerts: [AgentUsageAlert] = []
        for (provider, window) in windows {
            let key = Self.key(provider: provider, windowID: window.id)
            var entry = entries[key] ?? Entry()
            let used = window.usedPercent
            let resetsAt = window.resetsAt?.timeIntervalSince1970
            if entry.alerted {
                let periodAdvanced = resetsAt.flatMap { new in
                    entry.alertedResetsAt.map { new - $0 > Self.periodTolerance }
                } ?? false
                if periodAdvanced || used < threshold - Self.rearmMargin {
                    entry.alerted = false
                }
            }
            if !entry.alerted, used >= threshold {
                entry.alerted = true
                entry.alertedResetsAt = resetsAt
                alerts.append(AgentUsageAlert(provider: provider, window: window))
            }
            entries[key] = entry
        }
        return alerts
    }
}

// MARK: - Sounds

@MainActor
protocol AgentSoundPlaying: AnyObject {
    func play(_ name: String)
}

@MainActor
final class SystemAgentSoundPlayer: AgentSoundPlaying {
    /// NSSound stops when released, so the one playing is kept.
    private var current: NSSound?

    func play(_ name: String) {
        guard let next = NSSound(named: NSSound.Name(name)) else { return }
        current?.stop()
        current = next
        next.play()
    }
}

/// Plays the sound for approval and question cards, once per request, and
/// turns usage refreshes into usage cards.
@MainActor
final class AgentAlertCenter {
    private let preferences: () -> AgentAlertPreferences
    private let presentUsage: (AgentUsageAlert) -> Void
    private let player: AgentSoundPlaying
    private let usageStore: UserDefaults?
    private let now: () -> Date
    private var usageTracker: AgentUsageAlertTracker
    static let usageStateKey = "agents.usageAlertState"

    /// Requests already announced, so a card shown again (a redelivered
    /// hook, a card coming back after the dashboard closes) does not sound twice.
    private var announced: [String: Date] = [:]

    init(
        preferences: @escaping () -> AgentAlertPreferences,
        presentUsage: @escaping (AgentUsageAlert) -> Void,
        player: AgentSoundPlaying = SystemAgentSoundPlayer(),
        usageStore: UserDefaults? = .standard,
        now: @escaping () -> Date = Date.init
    ) {
        self.preferences = preferences
        self.presentUsage = presentUsage
        self.player = player
        self.usageStore = usageStore
        self.now = now
        usageTracker = usageStore?.data(forKey: Self.usageStateKey)
            .flatMap { try? JSONDecoder().decode(AgentUsageAlertTracker.self, from: $0) }
            ?? AgentUsageAlertTracker()
    }

    static func soundName(for kind: AgentHookBridge.RequestKind) -> String? {
        switch kind {
        case .permission: "Glass"
        case .question: "Ping"
        case .notification, .completion: nil
        }
    }

    /// Called after a usage refresh. Announces windows past the threshold.
    func usageDidRefresh(_ snapshots: [AgentProviderSnapshot]) {
        let preferences = preferences()
        guard preferences.usageAlertsEnabled else { return }
        let windows = snapshots
            .filter { $0.isConfigured && $0.hasQuota }
            .flatMap { snapshot in snapshot.usage.map { (snapshot.id, $0) } }
        let alerts = usageTracker.evaluate(windows, threshold: Double(preferences.usageThreshold))
        if let data = try? JSONEncoder().encode(usageTracker) {
            usageStore?.set(data, forKey: Self.usageStateKey)
        }
        alerts.forEach(presentUsage)
    }

    /// Called when an agent card is shown.
    func didPresent(_ attention: IslandAgentAttention) {
        guard let sound = Self.soundName(for: attention.kind) else { return }
        let cutoff = now().addingTimeInterval(-3600)
        announced = announced.filter { $0.value > cutoff }
        guard announced[attention.requestID] == nil else { return }
        announced[attention.requestID] = now()
        guard preferences().soundsEnabled else { return }
        player.play(sound)
    }
}
