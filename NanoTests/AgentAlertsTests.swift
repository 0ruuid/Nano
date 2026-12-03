import XCTest
@testable import Nano

@MainActor
private final class RecordingPlayer: AgentSoundPlaying {
    var played: [String] = []
    func play(_ name: String) { played.append(name) }
}

/// The approval and question sound: once per request, never for finished
/// turns, and not at all when switched off.
@MainActor
final class AgentAlertsTests: XCTestCase {
    private func attention(_ id: String, kind: AgentHookBridge.RequestKind) -> IslandAgentAttention {
        IslandAgentAttention(AgentHookBridge.PendingRequest(
            id: id,
            source: "claude",
            kind: kind,
            title: "Bash",
            detail: nil,
            options: [],
            sessionID: "s",
            receivedAt: Date(),
            projectName: "p"
        ))
    }

    private func center(
        _ preferences: AgentAlertPreferences = AgentAlertPreferences(),
        player: RecordingPlayer
    ) -> AgentAlertCenter {
        AgentAlertCenter(preferences: { preferences }, presentUsage: { _ in }, player: player, usageStore: nil)
    }

    func testApprovalsAndQuestionsSoundOnceEach() {
        let player = RecordingPlayer()
        let alerts = center(player: player)
        alerts.didPresent(attention("a", kind: .permission))
        alerts.didPresent(attention("a", kind: .permission))
        alerts.didPresent(attention("q", kind: .question))
        XCTAssertEqual(player.played, ["Glass", "Ping"], "a card shown again does not sound twice")
    }

    func testFinishedTurnsAndNoticesStaySilent() {
        let player = RecordingPlayer()
        let alerts = center(player: player)
        alerts.didPresent(attention("c", kind: .completion))
        alerts.didPresent(attention("n", kind: .notification))
        XCTAssertTrue(player.played.isEmpty)
    }

    func testSoundsOffPlaysNothing() {
        var off = AgentAlertPreferences()
        off.soundsEnabled = false
        let player = RecordingPlayer()
        center(off, player: player).didPresent(attention("a", kind: .permission))
        XCTAssertTrue(player.played.isEmpty)
    }

    func testPreferencesFallBackPerField() throws {
        let empty = try JSONDecoder().decode(AgentAlertPreferences.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, AgentAlertPreferences())
        let partial = try JSONDecoder().decode(AgentAlertPreferences.self, from: Data(#"{"soundsEnabled": false}"#.utf8))
        XCTAssertFalse(partial.soundsEnabled)
        XCTAssertTrue(partial.usageAlertsEnabled)
        let odd = try JSONDecoder().decode(AgentAlertPreferences.self, from: Data(#"{"usageThreshold": 33}"#.utf8))
        XCTAssertEqual(odd.usageThreshold, 80)
    }
}

/// Usage alerts: one per window per reset period, and no repeat after a
/// restart.
@MainActor
final class AgentUsageAlertTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 2_000_000_000)

    private func window(_ used: Double, resetsIn hours: Double? = 2, id: String = "claude.5h", at offset: TimeInterval = 0) -> NanoUsageWindow {
        NanoUsageWindow(
            id: id,
            label: "5h",
            usedPercent: used,
            resetsAt: hours.map { base.addingTimeInterval($0 * 3600 + offset) },
            resetAfterSeconds: nil
        )
    }

    func testCrossingTheThresholdAlertsOncePerPeriod() {
        var tracker = AgentUsageAlertTracker()
        XCTAssertTrue(tracker.evaluate([(.claude, window(60))], threshold: 80).isEmpty)
        XCTAssertEqual(tracker.evaluate([(.claude, window(82))], threshold: 80).count, 1)
        XCTAssertTrue(tracker.evaluate([(.claude, window(90))], threshold: 80).isEmpty, "same period, already said")
        XCTAssertTrue(tracker.evaluate([(.claude, window(95, at: 40))], threshold: 80).isEmpty,
                      "a reset time that drifts by seconds is the same period")
    }

    func testANewPeriodCanAlertAgain() {
        var tracker = AgentUsageAlertTracker()
        _ = tracker.evaluate([(.claude, window(85, resetsIn: 1))], threshold: 80)
        XCTAssertTrue(tracker.evaluate([(.claude, window(3, resetsIn: 6))], threshold: 80).isEmpty, "no reset card")
        XCTAssertEqual(tracker.evaluate([(.claude, window(81, resetsIn: 6))], threshold: 80).count, 1)
    }

    func testANewPeriodAlreadyPastTheLineAlertsAgain() {
        var tracker = AgentUsageAlertTracker()
        _ = tracker.evaluate([(.claude, window(85, resetsIn: 1))], threshold: 80)
        XCTAssertEqual(tracker.evaluate([(.claude, window(88, resetsIn: 6))], threshold: 80).count, 1)
    }

    func testAWindowWithoutResetTimeRearmsWellUnderTheLine() {
        var tracker = AgentUsageAlertTracker()
        _ = tracker.evaluate([(.cursor, window(85, resetsIn: nil))], threshold: 80)
        _ = tracker.evaluate([(.cursor, window(78, resetsIn: nil))], threshold: 80)
        XCTAssertTrue(tracker.evaluate([(.cursor, window(85, resetsIn: nil))], threshold: 80).isEmpty,
                      "a small dip is not a new period")
        _ = tracker.evaluate([(.cursor, window(60, resetsIn: nil))], threshold: 80)
        XCTAssertEqual(tracker.evaluate([(.cursor, window(85, resetsIn: nil))], threshold: 80).count, 1)
    }

    func testWindowsAreTrackedSeparately() {
        var tracker = AgentUsageAlertTracker()
        let alerts = tracker.evaluate([
            (.claude, window(85, id: "claude.5h")),
            (.claude, window(40, id: "claude.7d")),
            (.codex, window(90, id: "codex.primary")),
        ], threshold: 80)
        XCTAssertEqual(alerts.map(\.key), ["claude|claude.5h", "codex|codex.primary"])
    }

    private func snapshot(_ provider: AgentProviderID, _ windows: [NanoUsageWindow], hasQuota: Bool = true) -> AgentProviderSnapshot {
        var snapshot = AgentProviderSnapshot(
            id: provider, isConfigured: true, isActive: false, projectName: nil,
            lastActivityAt: nil, usage: windows, usageMessage: nil
        )
        snapshot.hasQuota = hasQuota
        return snapshot
    }

    func testTheCenterPresentsWithoutASoundAndRemembersAcrossLaunches() throws {
        let suite = "NanoTests.usageAlerts.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let player = RecordingPlayer()
        var presented: [AgentUsageAlert] = []
        AgentAlertCenter(preferences: { AgentAlertPreferences() }, presentUsage: { presented.append($0) },
                         player: player, usageStore: store)
            .usageDidRefresh([snapshot(.claude, [window(85)]), snapshot(.openrouter, [window(99, id: "or")], hasQuota: false)])
        XCTAssertEqual(presented.map(\.key), ["claude|claude.5h"], "providers without a quota are skipped")
        XCTAssertTrue(player.played.isEmpty, "usage cards make no sound")

        // Nano restarts: the same window in the same period stays quiet.
        var again: [AgentUsageAlert] = []
        AgentAlertCenter(preferences: { AgentAlertPreferences() }, presentUsage: { again.append($0) },
                         player: RecordingPlayer(), usageStore: store)
            .usageDidRefresh([snapshot(.claude, [window(87)])])
        XCTAssertTrue(again.isEmpty)
    }

    func testUsageAlertsOff() {
        var off = AgentAlertPreferences()
        off.usageAlertsEnabled = false
        var presented = 0
        AgentAlertCenter(preferences: { off }, presentUsage: { _ in presented += 1 },
                         player: RecordingPlayer(), usageStore: nil)
            .usageDidRefresh([snapshot(.claude, [window(95)])])
        XCTAssertEqual(presented, 0)
    }
}
