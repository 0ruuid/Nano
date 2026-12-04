import AppKit
import ApplicationServices
import SwiftUI

/// One place a window can land: a share of the screen's visible frame, in
/// unit coordinates with the origin at the top left.
struct SnapZone: Equatable, Sendable {
    let name: String
    let rect: CGRect

    /// Where the window goes on `visibleFrame`, in AppKit coordinates.
    func frame(in visibleFrame: CGRect) -> CGRect {
        CGRect(
            x: visibleFrame.minX + rect.minX * visibleFrame.width,
            y: visibleFrame.maxY - rect.maxY * visibleFrame.height,
            width: rect.width * visibleFrame.width,
            height: rect.height * visibleFrame.height
        ).integral
    }
}

/// A tile in the island's row of layouts. Each of its zones is a drop target.
struct SnapLayout: Identifiable, Equatable, Sendable {
    let id: String
    let zones: [SnapZone]

    private static func zone(_ name: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> SnapZone {
        SnapZone(name: name, rect: CGRect(x: x, y: y, width: width, height: height))
    }

    /// The layouts Rectangle offers most, as Windows' snap layouts lay them out.
    static let all: [SnapLayout] = [
        SnapLayout(id: "halves", zones: [
            zone("Left half", 0, 0, 0.5, 1), zone("Right half", 0.5, 0, 0.5, 1),
        ]),
        SnapLayout(id: "two-thirds", zones: [
            zone("Left two thirds", 0, 0, 2.0 / 3, 1), zone("Right third", 2.0 / 3, 0, 1.0 / 3, 1),
        ]),
        SnapLayout(id: "thirds", zones: [
            zone("Left third", 0, 0, 1.0 / 3, 1), zone("Center third", 1.0 / 3, 0, 1.0 / 3, 1),
            zone("Right third", 2.0 / 3, 0, 1.0 / 3, 1),
        ]),
        SnapLayout(id: "quarters", zones: [
            zone("Top left", 0, 0, 0.5, 0.5), zone("Top right", 0.5, 0, 0.5, 0.5),
            zone("Bottom left", 0, 0.5, 0.5, 0.5), zone("Bottom right", 0.5, 0.5, 0.5, 0.5),
        ]),
        SnapLayout(id: "half-and-quarters", zones: [
            zone("Left half", 0, 0, 0.5, 1), zone("Top right", 0.5, 0, 0.5, 0.5),
            zone("Bottom right", 0.5, 0.5, 0.5, 0.5),
        ]),
        SnapLayout(id: "center", zones: [
            zone("Left quarter", 0, 0, 0.25, 1), zone("Center half", 0.25, 0, 0.5, 1),
            zone("Right quarter", 0.75, 0, 0.25, 1),
        ]),
        SnapLayout(id: "fill", zones: [zone("Fill the screen", 0, 0, 1, 1)]),
    ]
}

/// A zone in a layout tile, as the island draws and hit-tests it.
struct SnapTarget: Hashable, Sendable {
    let layout: String
    let zone: Int

    var snapZone: SnapZone? {
        SnapLayout.all.first { $0.id == layout }?.zones[safe: zone]
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Watches for a window being dragged in any app, shows where it would land
/// while the pointer is over a zone in the island, and moves it there on
/// release. Uses the Accessibility trust Nano already has.
@MainActor
final class WindowSnapController: ObservableObject {
    @Published private(set) var isDraggingWindow = false
    @Published private(set) var hovered: SnapTarget?

    /// Layout tiles' frames in the island's hosting view, reported by the view.
    var tileFrames: [String: CGRect] = [:]
    /// Called when a window drag ends, dropped or cancelled.
    var onDragEnded: (() -> Void)?

    private var mouseMonitor: Any?
    private var keyMonitor: Any?
    private var candidate: ScreenWindow?
    private var window: ScreenWindow?
    private var dragEvents = 0
    private var hoveredScreen: NSScreen?
    private lazy var preview = SnapPreviewPanel()

    func setEnabled(_ enabled: Bool) {
        if enabled, mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
            ) { [weak self] event in
                // A global event's location is in screen coordinates.
                let type = event.type, location = event.locationInWindow
                MainActor.assumeIsolated { self?.handle(type, at: location) }
            }
        } else if !enabled, let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
            reset()
        }
    }

    /// The zone under the pointer, or nil to clear it. `screen` is the
    /// display the window would land on.
    func hover(_ target: SnapTarget?, on screen: NSScreen?) {
        guard isDraggingWindow else { return }
        if hovered != target { hovered = target }
        hoveredScreen = screen
        if let zone = target?.snapZone, let screen {
            preview.show(zone.frame(in: screen.visibleFrame))
        } else {
            preview.hide()
        }
    }

    /// The zone under `point`, in the hosting view's coordinates. Tiles
    /// reach halfway into the gaps between them, so no spot in the row is dead.
    func target(at point: CGPoint) -> SnapTarget? {
        for layout in SnapLayout.all {
            guard let tile = tileFrames[layout.id], tile.insetBy(dx: -4, dy: -6).contains(point) else { continue }
            let unit = CGPoint(
                x: min(max((point.x - tile.minX) / tile.width, 0), 0.999),
                y: min(max((point.y - tile.minY) / tile.height, 0), 0.999)
            )
            guard let zone = layout.zones.firstIndex(where: { $0.rect.contains(unit) }) else { return nil }
            return SnapTarget(layout: layout.id, zone: zone)
        }
        return nil
    }

    /// Ends a drag whose mouse-up the monitor never saw.
    func cancel() {
        reset()
    }

    private func handle(_ type: NSEvent.EventType, at location: CGPoint) {
        switch type {
        case .leftMouseDown:
            reset()
            // Without Accessibility the window can't be moved, and the
            // layouts would promise a drop that does nothing.
            guard AXIsProcessTrusted() else { return }
            // Where the press landed, before anything moves: by the first
            // drag event the pointer can be past a window that lags behind it.
            candidate = ScreenWindow.under(location)
        case .leftMouseDragged:
            dragEvents += 1
            guard !isDraggingWindow else { return }
            if let candidate, dragEvents <= 40, dragEvents.isMultiple(of: 2),
               let bounds = ScreenWindow.bounds(of: candidate.id),
               bounds.size == candidate.bounds.size,
               hypot(bounds.minX - candidate.bounds.minX, bounds.minY - candidate.bounds.minY) > 1 {
                // The window under the press moved, whole, with the pointer: a
                // title bar drag, not a resize, a text selection or a file.
                window = candidate
                isDraggingWindow = true
                watchEscape()
            }
        case .leftMouseUp:
            guard isDraggingWindow else { return reset() }
            let dropped = window.flatMap { window in
                hovered?.snapZone.flatMap { zone in hoveredScreen.map { (window, zone, $0) } }
            }
            reset()
            if let (window, zone, screen) = dropped {
                // Let the app finish its own drag before the move, or it puts
                // the window back where the pointer let go.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    guard let element = window.accessibilityElement() else { return }
                    AXWindowAccess.setFrame(zone.frame(in: screen.visibleFrame), of: element)
                }
            }
        default:
            break
        }
    }

    private func watchEscape() {
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return }
            MainActor.assumeIsolated { self?.reset() }
        }
    }

    private func reset() {
        let wasDragging = isDraggingWindow
        candidate = nil
        window = nil
        dragEvents = 0
        hoveredScreen = nil
        if hovered != nil { hovered = nil }
        if isDraggingWindow { isDraggingWindow = false }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        preview.hide()
        if wasDragging { onDragEnded?() }
    }
}

/// A window as the window server lists it. Its bounds stay current while
/// it's dragged, which an app's own Accessibility answers don't.
struct ScreenWindow {
    let id: CGWindowID
    let pid: pid_t
    /// Top-left origin, like Accessibility's coordinates.
    let bounds: CGRect

    /// The frontmost ordinary window under `point` (AppKit coordinates)
    /// that isn't Nano's.
    static func under(_ point: CGPoint) -> ScreenWindow? {
        let flipped = CGPoint(x: point.x, y: AXWindowAccess.mainHeight - point.y)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.lazy.compactMap(ScreenWindow.init).first { $0.bounds.contains(flipped) && $0.pid != getpid() }
    }

    static func bounds(of id: CGWindowID) -> CGRect? {
        let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]] ?? []
        return list.first.flatMap(ScreenWindow.init)?.bounds
    }

    private init?(_ info: [String: Any]) {
        guard info[kCGWindowLayer as String] as? Int == 0,
              let id = info[kCGWindowNumber as String] as? CGWindowID,
              let pid = info[kCGWindowOwnerPID as String] as? pid_t,
              let bounds = (info[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
        else { return nil }
        self.id = id
        self.pid = pid
        self.bounds = bounds
    }

    /// The app's Accessibility element for this window, matched by its
    /// current frame.
    func accessibilityElement() -> AXUIElement? {
        guard let now = Self.bounds(of: id) else { return nil }
        let app = AXUIElementCreateApplication(pid)
        // A hung app would otherwise hold Nano's main thread for the
        // default six seconds.
        AXUIElementSetMessagingTimeout(app, 0.5)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return nil }
        return windows.first { element in
            guard let frame = AXWindowAccess.frame(of: element) else { return false }
            return abs(frame.minX - now.minX) < 2 && abs(frame.minY - now.minY) < 2
                && abs(frame.width - now.width) < 2 && abs(frame.height - now.height) < 2
        }
    }
}

/// Window moves through the Accessibility API, whose coordinates start at
/// the top left of the main display.
enum AXWindowAccess {
    static var mainHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    /// Top-left origin.
    static func frame(of window: AXUIElement) -> CGRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        var origin = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size,
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        return CGRect(origin: origin, size: dimensions)
    }

    /// `frame` is in AppKit coordinates. Size, then position, then size
    /// again: an app that clamps its size on one display gets it right on
    /// the next.
    static func setFrame(_ frame: CGRect, of window: AXUIElement) {
        var origin = CGPoint(x: frame.minX, y: mainHeight - frame.maxY)
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin),
              let dimensions = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
    }
}

/// The dashed outline on screen where the window will land.
@MainActor
private final class SnapPreviewPanel {
    /// Where the outline is headed; the panel's own frame is mid-flight
    /// while it animates.
    private var target: CGRect?
    private lazy var panel: NSPanel = {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = NSHostingView(rootView: SnapPreviewShape())
        return panel
    }()

    func show(_ frame: CGRect) {
        let inset = frame.insetBy(dx: 6, dy: 6)
        guard inset != target else { return }
        let wasShowing = target != nil
        target = inset
        if wasShowing {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(inset, display: true)
            }
        } else {
            panel.setFrame(inset, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel.animator().alphaValue = 1
            }
        }
    }

    func hide() {
        guard target != nil else { return }
        target = nil
        panel.orderOut(nil)
    }
}

private struct SnapPreviewShape: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        shape
            .fill(Color(red: 0.43, green: 0.49, blue: 1).opacity(0.16))
            .overlay { shape.strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])) }
    }
}

