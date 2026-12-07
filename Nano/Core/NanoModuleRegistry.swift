import Foundation

/// The product-facing contract for a Nano feature.
///
/// Settings, onboarding and dashboard placement all read this same registry so
/// adding a module no longer requires separate, easy-to-drift feature lists.
struct NanoModuleDescriptor: Equatable, Sendable {
    let id: NanoModuleID
    let title: String
    let dashboardTitle: String
    let symbol: String
    let description: String
    let isEnabledByDefault: Bool
    let dashboardAreas: Set<DashboardArea>
    let notificationSources: Set<IslandNotificationSource>
}

/// An optional feature from Settings › Bits. It stays off, and downloads
/// nothing, until it's turned on; then it gets its own settings page.
struct NanoBit: Identifiable, Sendable {
    /// The open-source project a Bit is built from. Its card and page link the
    /// repository to credit it.
    struct Source: Sendable {
        let project: String
        let author: String
        let license: String
        let repository: URL

        var credit: (title: String, url: URL) {
            ("Based on \(project) by \(author) (\(license))", repository)
        }

        /// The repository owner's GitHub picture, bundled so Settings makes
        /// no network request: `avatar-<owner>` in the asset catalog.
        var avatar: String {
            "avatar-" + (repository.pathComponents.dropFirst().first ?? author)
        }
    }

    let module: NanoModuleID
    var source: Source?
    var author: String? = nil

    var id: NanoModuleID { module }

    static let all: [NanoBit] = [
        NanoBit(module: .agents),
        NanoBit(module: .voiceDictation),
        NanoBit(module: .cue),
        NanoBit(module: .mixer),
        NanoBit(module: .snap, source: Source(
            project: "Rectangle",
            author: "Ryan Hanson",
            license: "MIT",
            repository: URL(string: "https://github.com/rxhanson/Rectangle")!
        )),
        NanoBit(module: .storage, source: Source(
            project: "BeautifulDisk",
            author: "Vaibhav Pathak",
            license: "MIT",
            repository: URL(string: "https://github.com/vkpdeveloper/beautifuldisk")!
        )),
        NanoBit(module: .codexQuota, author: "0ruuid"),
        NanoBit(module: .systemMonitor, author: "0ruuid"),
    ]
}

enum NanoModuleRegistry {
    private static let defaults: Set<NanoModuleID> = [
        .calendar, .timer, .camera, .weather, .agents, .music, .cue,
        .battery, .bluetooth, .volume, .brightness, .tray,
    ]

    static let modules: [NanoModuleDescriptor] = NanoModuleID.allCases.map { id in
        NanoModuleDescriptor(
            id: id,
            title: title(for: id),
            dashboardTitle: title(for: id),
            symbol: symbol(for: id),
            description: description(for: id),
            isEnabledByDefault: defaults.contains(id),
            dashboardAreas: areas(for: id),
            notificationSources: notificationSources(for: id)
        )
    }

    private static let byID = Dictionary(uniqueKeysWithValues: modules.map { ($0.id, $0) })

    static func descriptor(for id: NanoModuleID) -> NanoModuleDescriptor {
        byID[id]!
    }

    static var primaryFeatures: [NanoModuleID] {
        [.music, .weather, .agents, .cue, .tray, .calendar, .timer]
    }

    static var defaultEnabled: Set<NanoModuleID> {
        Set(modules.lazy.filter(\.isEnabledByDefault).map(\.id))
    }

    static func compatibleModules(for area: DashboardArea) -> [NanoModuleID] {
        let preferredOrder: [NanoModuleID]
        switch area {
        case .area1:
            preferredOrder = primaryFeatures + [.mixer]
        case .area2:
            preferredOrder = [.music, .calendar, .timer, .weather, .agents, .storage, .codexQuota, .systemMonitor]
        case .area3, .area4:
            preferredOrder = [.music, .weather, .agents, .calendar, .timer, .battery, .camera, .mixer, .storage, .codexQuota, .systemMonitor]
        case .area5, .area6:
            preferredOrder = [.camera, .timer, .agents, .weather, .mixer, .storage]
        }
        return preferredOrder.filter { descriptor(for: $0).dashboardAreas.contains(area) }
    }

    /// Why `module` cannot sit in a slot of this size, phrased for Settings.
    /// Nil when it fits.
    static func unfitReason(for module: NanoModuleID, in slot: DashboardSlot) -> String? {
        guard !slots(for: module).contains(slot) else { return nil }
        switch (module, slot) {
        case (.music, .quick): return String(localized: "Too small for playback controls. Media keys and the compact island cover this.")
        case (.calendar, .quick): return String(localized: "A date alone isn't useful here. Use a Status strip for the next event.")
        case (.cue, .medium): return String(localized: "The queue needs the width to keep to-dos readable.")
        case (.cue, _): return String(localized: "One truncated line isn't a queue. Cue needs the Wide slot.")
        case (.tray, .medium): return String(localized: "Needs the width for files plus the AirDrop target.")
        case (.tray, _): return String(localized: "Too small to drop files onto. Tray needs the Wide slot.")
        case (.camera, _): return String(localized: "Camera is a launcher. A live feed here would keep the camera on.")
        case (.battery, _): return String(localized: "Battery is one number. It fits a Status strip.")
        case (.storage, .wide): return String(localized: "The full list is the Storage panel. Here it's free space and what to clear.")
        case (.mixer, .medium): return String(localized: "Sliders need the width. Mixer fits Wide, a Status strip or a quick mic mute.")
        default: return String(localized: "\(descriptor(for: module).dashboardTitle) doesn't fit a \(slot.title) slot.")
        }
    }

    /// Every slot size this module can be placed in.
    static func slots(for module: NanoModuleID) -> Set<DashboardSlot> {
        Set(descriptor(for: module).dashboardAreas.map(\.slot))
    }

    static func module(for source: IslandNotificationSource) -> NanoModuleID? {
        modules.first { $0.notificationSources.contains(source) }?.id
    }

    private static func areas(for id: NanoModuleID) -> Set<DashboardArea> {
        switch id {
        case .music: [.area1, .area2, .area3, .area4]
        case .weather, .agents: Set(DashboardArea.allCases)
        case .tray, .cue: [.area1]
        case .calendar: [.area1, .area2, .area3, .area4]
        case .timer: Set(DashboardArea.allCases)
        case .camera: [.area3, .area4, .area5, .area6]
        case .battery: [.area3, .area4]
        case .storage: [.area2, .area3, .area4, .area5, .area6]
        case .codexQuota, .systemMonitor: [.area2, .area3, .area4]
        case .mixer: [.area1, .area3, .area4, .area5, .area6]
        case .bluetooth, .volume, .brightness, .voiceDictation, .notificationLabs, .snap: []
        }
    }

    private static func notificationSources(
        for id: NanoModuleID
    ) -> Set<IslandNotificationSource> {
        switch id {
        case .volume: [.volume]
        case .brightness: [.brightness]
        case .bluetooth: [.bluetooth]
        case .battery: [.battery]
        case .timer: [.timer]
        case .agents: [.agent]
        case .notificationLabs: [.system]
        default: []
        }
    }

    private static func title(for id: NanoModuleID) -> String {
        switch id {
        case .calendar: String(localized: "Calendar")
        case .timer: String(localized: "Timer")
        case .camera: String(localized: "Camera")
        case .weather: String(localized: "Weather")
        case .agents: String(localized: "Agents")
        case .music: String(localized: "Music")
        case .battery: String(localized: "Battery")
        case .bluetooth: String(localized: "Bluetooth Devices")
        case .volume: String(localized: "Volume HUD")
        case .brightness: String(localized: "Brightness HUD")
        case .tray: String(localized: "Tray")
        case .voiceDictation: "Quill"
        case .notificationLabs: String(localized: "Notifications")
        case .cue: "Cue"
        case .mixer: "Mixer"
        case .snap: "Snap"
        case .storage: String(localized: "Storage")
        case .codexQuota: String(localized: "Agent Quota")
        case .systemMonitor: String(localized: "System Monitor")
        }
    }

    private static func symbol(for id: NanoModuleID) -> String {
        switch id {
        case .calendar: "calendar"
        case .timer: "timer"
        case .camera: "camera.fill"
        case .weather: "cloud.sun.fill"
        case .agents: "terminal.fill"
        case .music: "music.note"
        case .battery: "battery.75percent"
        case .bluetooth: "wave.3.right"
        case .volume: "speaker.wave.2.fill"
        case .brightness: "sun.max.fill"
        case .tray: "tray.full.fill"
        case .voiceDictation: "mic.fill"
        case .notificationLabs: "bell.badge.fill"
        case .cue: "checklist"
        case .mixer: "slider.vertical.3"
        case .snap: "rectangle.split.2x1"
        case .storage: "internaldrive"
        case .codexQuota: "gauge.with.dots.needle.50percent"
        case .systemMonitor: "waveform.path.ecg"
        }
    }

    private static func description(for id: NanoModuleID) -> String {
        switch id {
        case .music: String(localized: "Control Apple Music, Spotify, or QQ Music from Nano.")
        case .weather: String(localized: "See current conditions and your local forecast.")
        case .agents: String(localized: "See coding agents at work, and answer them from the island.")
        case .tray: String(localized: "Hold files, links, and images until you drag them out, or AirDrop them.")
        case .calendar: String(localized: "See upcoming events from Apple Calendar.")
        case .timer: String(localized: "Run a focus timer with goals and breaks.")
        case .camera: String(localized: "Open a private camera preview.")
        case .battery: String(localized: "See the Mac's current battery status.")
        case .bluetooth: String(localized: "See supported connected Bluetooth devices.")
        case .volume: String(localized: "View and adjust the current output volume.")
        case .brightness: String(localized: "See display brightness changes.")
        case .voiceDictation: String(localized: "Hold a shortcut, speak, and your words land where you type.")
        case .notificationLabs: String(localized: "Recent macOS and Nano alerts, with reply for iMessage.")
        case .cue: String(localized: "Stash to-dos, prompts, and screenshots per project.")
        case .mixer: String(localized: "Adjust volume and mute for each app on your Mac.")
        case .snap: String(localized: "Drag a window to the island and drop it on a layout to place it.")
        case .storage: String(localized: "See which caches fill your disk, and let an agent clean up, asking first.")
        case .codexQuota: String(localized: "See your remaining seven-day quota and when it resets.")
        case .systemMonitor: String(localized: "See CPU, memory, storage, and live network activity.")
        }
    }
}

@MainActor
struct NanoModuleRuntime {
    let activate: () -> Void
    let deactivate: () -> Void

    static let passive = NanoModuleRuntime(activate: {}, deactivate: {})
}

/// Runtime counterpart to `NanoModuleRegistry`. The view model composes native
/// service implementations here once, then callers activate a module without a
/// growing provider-style switch.
@MainActor
final class NanoModuleRuntimeRegistry {
    private let runtimes: [NanoModuleID: NanoModuleRuntime]

    init(runtimes: [NanoModuleID: NanoModuleRuntime]) {
        self.runtimes = runtimes
    }

    func activate(_ module: NanoModuleID) {
        (runtimes[module] ?? .passive).activate()
    }

    func deactivate(_ module: NanoModuleID?) {
        guard let module else { return }
        (runtimes[module] ?? .passive).deactivate()
    }
}
