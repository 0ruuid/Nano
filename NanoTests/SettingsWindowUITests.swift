import AppKit
import SwiftUI
import XCTest
@testable import Nano

/// Drives Settings through a real window with real mouse events.
///
/// Offscreen renders can't catch window-level bugs: the dashboard editor's
/// drag and drop once broke because the window moved on background drags,
/// and every rendering test still passed. Controls are found by
/// accessibility identifier, not screen position, so layout changes don't
/// break these tests.
@MainActor
final class SettingsWindowUITests: XCTestCase {
    private var suite: String!
    private var window: NSWindow?

    override func setUp() async throws {
        try await super.setUp()
        suite = "nano-ui-\(UUID().uuidString)"
        NanoTestProbe.frames = [:]
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        UserDefaults().removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    // MARK: Harness

    /// A locked screen stops macOS delivering synthetic drags to SwiftUI, so
    /// drag tests only mean something while someone is at the Mac.
    ///
    /// Drag tests are reliable on their own but not after the rest of the
    /// suite has run in the same process, so they run as a separate step:
    /// `TEST_RUNNER_NANO_UI_TESTS=1 xcodebuild … test -only-testing:NanoTests/SettingsWindowUITests`
    private func skipIfScreenLocked() throws {
        if ProcessInfo.processInfo.environment["NANO_UI_TESTS"] != "1" {
            throw XCTSkip("Drag tests run as their own step; set TEST_RUNNER_NANO_UI_TESTS=1.")
        }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked = (session?["CGSSessionScreenIsLocked"] as? Bool) == true
            || (session?["CGSSessionScreenIsLocked"] as? Int) == 1
        if locked {
            throw XCTSkip("The screen is locked; drag tests need an unlocked session.")
        }
    }

    /// Hosts `root` exactly the way the app hosts Settings.
    private func present<Root: View>(_ root: Root, size: NSSize) -> (NSWindow, SettingsHostingView<Root>) {
        let hosting = SettingsHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 160, y: 160), size: size),
            styleMask: SettingsWindowChrome.styleMask,
            backing: .buffered,
            defer: false
        )
        // Earlier test classes leave windows (islands, panels) in this process;
        // any of them can sit over this one or hold key status.
        for other in NSApp.windows where other.isVisible {
            other.orderOut(nil)
        }
        window.contentView = hosting
        SettingsWindowChrome.apply(window)
        window.setContentSize(size)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        self.window = window
        settle(1.0)
        return (window, hosting)
    }

    private func settle(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// Window-space center of a control tagged with `testProbe(id)`.
    private func center(of id: String, in window: NSWindow) -> NSPoint? {
        guard let frame = NanoTestProbe.frames[id], let content = window.contentView else { return nil }
        // Probe frames use a top-left origin; window events use bottom-left.
        return NSPoint(x: frame.midX, y: content.bounds.height - frame.midY)
    }

    private func drag(from start: NSPoint, to end: NSPoint, in window: NSWindow) {
        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1
            )!
        }
        // Tests run in parallel processes whose windows can take focus;
        // take it back right before the gesture starts.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle(0.2)
        window.sendEvent(event(.leftMouseDown, start))
        for step in 1...14 {
            let t = CGFloat(step) / 14
            window.sendEvent(event(.leftMouseDragged, NSPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t)))
            settle(0.02)
        }
        window.sendEvent(event(.leftMouseUp, end))
        settle(0.4)
    }

    private func slotCenter(_ area: DashboardArea, in window: NSWindow) throws -> NSPoint {
        try XCTUnwrap(center(of: "dashboard.slot.\(area.rawValue)", in: window), "slot \(area.rawValue) not found")
    }

    private func makeEditor() -> (NanoSettings, NSWindow) {
        let settings = NanoSettings(defaults: UserDefaults(suiteName: suite)!)
        let viewModel = IslandViewModel(settings: settings)
        let root = DashboardEditor(settings: settings, viewModel: viewModel)
            .frame(width: 606)
            .padding(20)
        let (window, _) = present(root, size: NSSize(width: 646, height: 780))
        return (settings, window)
    }

    // MARK: Tests

    func testDashboardEditorDragSwapsFeaturesInTheRealWindow() throws {
        try skipIfScreenLocked()
        let (settings, window) = makeEditor()
        let origin = window.frame.origin
        XCTAssertEqual(settings.dashboardFeature(in: .area1), .music)
        XCTAssertEqual(settings.dashboardFeature(in: .area2), .calendar)

        drag(from: try slotCenter(.area1, in: window), to: try slotCenter(.area2, in: window), in: window)

        XCTAssertEqual(settings.dashboardFeature(in: .area2), .music)
        XCTAssertEqual(settings.dashboardFeature(in: .area1), .calendar)
        XCTAssertEqual(window.frame.origin, origin, "dragging content must not move the window")
    }

    func testDraggingAFeatureOffTheDashboardRemovesIt() throws {
        try skipIfScreenLocked()
        let (settings, window) = makeEditor()
        XCTAssertEqual(settings.dashboardFeature(in: .area3), .weather)

        let start = try slotCenter(.area3, in: window)
        drag(from: start, to: NSPoint(x: start.x, y: 12), in: window)

        XCTAssertNil(settings.dashboardFeature(in: .area3))
    }

    func testDropOnAnIncompatibleSlotChangesNothing() throws {
        try skipIfScreenLocked()
        let (settings, window) = makeEditor()
        drag(from: try slotCenter(.area1, in: window), to: try slotCenter(.area5, in: window), in: window)

        XCTAssertEqual(settings.dashboardFeature(in: .area1), .music, "Music can't be a quick action")
        XCTAssertEqual(settings.dashboardFeature(in: .area5), .camera)
    }

    func testEverySettingsPageOpensWithItsTitle() throws {
        let settings = NanoSettings(defaults: UserDefaults(suiteName: suite)!)
        settings.setEnabled(true, for: .agents)
        settings.setEnabled(true, for: .cue)
        settings.setEnabled(true, for: .voiceDictation)
        settings.setEnabled(true, for: .codexQuota)
        settings.setEnabled(true, for: .systemMonitor)
        let viewModel = IslandViewModel(settings: settings)
        for destination in SettingsDestination.allCases {
            let (window, _) = present(
                NanoSettingsView(settings: settings, viewModel: viewModel, initialDestination: destination),
                size: SettingsWindowChrome.size
            )
            XCTAssertNotNil(NanoTestProbe.frames["settings.page.title.\(destination.title)"], "\(destination.title) has no page title")
            window.orderOut(nil)
        }
    }

    /// Screenshots of every page in both themes, over a colourful backdrop so
    /// the glass shows. Run on request: TEST_RUNNER_NANO_SNAPSHOTS=1.
    func testRenderEveryPageOnGlass() throws {
        guard ProcessInfo.processInfo.environment["NANO_SNAPSHOTS"] == "1" else { throw XCTSkip("Snapshots run on request") }
        let settings = NanoSettings(defaults: UserDefaults(suiteName: suite)!)
        for module in [NanoModuleID.agents, .cue, .voiceDictation, .mixer, .snap, .storage, .codexQuota, .systemMonitor] {
            settings.setEnabled(true, for: module)
        }
        let viewModel = IslandViewModel(settings: settings)
        let out = URL(fileURLWithPath: "/tmp/nano-shots/redesign", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let pages = (ProcessInfo.processInfo.environment["NANO_SNAPSHOT_PAGES"] ?? "")
            .split(separator: ",").compactMap { SettingsDestination(rawValue: String($0)) }

        for (name, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            let size = SettingsWindowChrome.size
            let origin = NSPoint(x: 160, y: 160)
            let backdrop = NSWindow(
                contentRect: NSRect(origin: NSPoint(x: origin.x - 60, y: origin.y - 60), size: NSSize(width: size.width + 120, height: size.height + 120)),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            backdrop.contentView = NSHostingView(rootView: SnapshotWallpaper())
            backdrop.orderFrontRegardless()
            // The first window after a theme switch still fades from the old one.
            settle(1.5)
            for destination in pages.isEmpty ? SettingsDestination.allCases : pages {
                let (window, _) = present(
                    NanoSettingsView(settings: settings, viewModel: viewModel, initialDestination: destination),
                    size: size
                )
                backdrop.order(.below, relativeTo: window.windowNumber)
                settle(1.2)
                let frame = window.frame
                let screenHeight = NSScreen.screens[0].frame.height
                let rect = "\(Int(frame.minX)),\(Int(screenHeight - frame.maxY)),\(Int(frame.width)),\(Int(frame.height))"
                try shoot(rect, to: out.appendingPathComponent("\(destination.rawValue)-\(name).png"))
                // Then the end of the page, for what sits below the fold.
                if let pane = Self.scrollViews(in: window.contentView).max(by: {
                    ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0)
                }), let document = pane.documentView, document.frame.height > pane.contentSize.height + 40 {
                    let bottom = document.isFlipped ? document.frame.height - pane.contentSize.height : 0
                    pane.contentView.scroll(to: NSPoint(x: 0, y: bottom))
                    pane.reflectScrolledClipView(pane.contentView)
                    settle(0.6)
                    try shoot(rect, to: out.appendingPathComponent("\(destination.rawValue)-\(name)-end.png"))
                }
                window.orderOut(nil)
            }
            backdrop.orderOut(nil)
        }
        NSApp.appearance = nil
    }

    /// The test host can't record the screen, so a shell loop with that
    /// permission takes the shot and deletes the request.
    private func shoot(_ rect: String, to file: URL) throws {
        let request = file.deletingLastPathComponent().appendingPathComponent("request.txt")
        try "\(rect) \(file.path)\n".write(to: request, atomically: true, encoding: .utf8)
        let deadline = Date().addingTimeInterval(15)
        while FileManager.default.fileExists(atPath: request.path), Date() < deadline {
            settle(0.2)
        }
    }

    private static func scrollViews(in view: NSView?) -> [NSScrollView] {
        guard let view else { return [] }
        return (view as? NSScrollView).map { [$0] } ?? [] + view.subviews.flatMap { scrollViews(in: $0) }
    }

    func testTopStripStillMovesTheWindow() throws {
        let settings = NanoSettings(defaults: UserDefaults(suiteName: suite)!)
        let viewModel = IslandViewModel(settings: settings)
        let (window, hosting) = present(
            NanoSettingsView(settings: settings, viewModel: viewModel),
            size: SettingsWindowChrome.size
        )
        XCTAssertFalse(window.isMovableByWindowBackground, "background drags belong to the content")
        XCTAssertFalse(hosting.mouseDownCanMoveWindow)
    }
}

/// A desktop-like backdrop of soft colour, so screenshots show the glass.
private struct SnapshotWallpaper: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            (dark ? Color(red: 0.03, green: 0.04, blue: 0.07) : Color(red: 0.9, green: 0.91, blue: 0.94))
            Circle().fill(dark ? Color(red: 0.16, green: 0.25, blue: 0.69) : Color(red: 0.62, green: 0.77, blue: 1))
                .frame(width: 700).offset(x: -320, y: -260).blur(radius: 120)
            Circle().fill(dark ? Color(red: 0.75, green: 0.28, blue: 0.12) : Color(red: 1, green: 0.76, blue: 0.63))
                .frame(width: 600).offset(x: 380, y: -180).blur(radius: 120)
            Circle().fill(dark ? Color(red: 0.42, green: 0.18, blue: 0.66) : Color(red: 0.79, green: 0.71, blue: 1))
                .frame(width: 650).offset(x: 120, y: 330).blur(radius: 120)
            Circle().fill(dark ? Color(red: 0.06, green: 0.48, blue: 0.42) : Color(red: 0.66, green: 0.9, blue: 0.81))
                .frame(width: 500).offset(x: -380, y: 320).blur(radius: 120)
        }
    }
}
