import AppKit
import EventKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsDestination: String, CaseIterable, Identifiable {
    case general
    case island
    case dashboard
    case notifications
    case bits
    case agents
    case voiceDictation
    case cue
    case mixer
    case snap
    case storage
    case codexQuota
    case systemMonitor
    case permissions
    case privacy
    case support

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .island: String(localized: "Island")
        case .dashboard: String(localized: "Dashboard")
        case .notifications: String(localized: "Notifications")
        case .bits: "Bits"
        case .agents: String(localized: "Agents")
        case .voiceDictation: "Quill"
        case .cue: "Cue"
        case .mixer: "Mixer"
        case .snap: "Snap"
        case .storage: String(localized: "Storage")
        case .codexQuota: NanoModuleID.codexQuota.title
        case .systemMonitor: NanoModuleID.systemMonitor.title
        case .permissions: String(localized: "Permissions")
        case .privacy: String(localized: "Nano & Privacy")
        case .support: String(localized: "Support & projects")
        }
    }

    /// The animated sidebar glyph where one exists; SF Symbols otherwise.
    var hoverIcon: SettingsHoverIcon? {
        switch self {
        case .general: .slidersHorizontal
        case .dashboard: .layoutDashboard
        case .notifications: .filledBell
        case .agents: .terminal
        case .voiceDictation: .radio
        case .cue: .listCheck
        case .privacy: .shieldCheck
        case .bits: .blocks
        case .snap: .columns
        case .storage: .hardDrive
        // Mixer shows its own symbol, so it does not share General's glyph.
        case .island, .permissions, .mixer, .codexQuota, .systemMonitor, .support: nil
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .island: "rectangle.topthird.inset.filled"
        case .dashboard: "square.grid.2x2"
        case .notifications: "bell"
        case .bits: "puzzlepiece.extension"
        case .agents: "terminal"
        case .voiceDictation: "waveform"
        case .cue: "checklist"
        case .mixer: "slider.vertical.3"
        case .snap: "rectangle.split.2x1"
        case .storage: "internaldrive"
        case .codexQuota: NanoModuleID.codexQuota.symbol
        case .systemMonitor: NanoModuleID.systemMonitor.symbol
        case .permissions: "hand.raised"
        case .privacy: "lock.shield"
        case .support: "heart"
        }
    }

    /// Words people search for that don't appear in the page title.
    var keywords: [String] {
        switch self {
        case .general:
            ["click to open", "auto-hide", "full screen", "hover", "display", "monitor", "features", "music", "calendar", "weather", "timer", "camera", "tray", "setup"]
        case .island:
            ["appearance", "surface", "solid black", "liquid glass", "hybrid", "color", "opacity", "shape", "notch", "floating", "gradient", "tint"]
        case .dashboard:
            ["widgets", "layout", "slots", "drag", "customize"]
        case .notifications:
            ["volume", "brightness", "bluetooth", "airpods", "charging", "timer", "imessage", "media keys", "hud"]
        case .bits:
            ["add-ons", "store", "marketplace", "extensions", "plugins", "optional"]
        case .agents:
            ["claude", "codex", "cursor", "gemini", "tokens", "usage", "quota", "hooks", "remaining"]
        case .voiceDictation:
            ["quill", "dictation", "voice", "microphone", "shortcut", "transcribe", "model", "language", "dictionary"]
        case .cue:
            ["to-do", "prompt", "capture", "screenshot", "folders"]
        case .mixer:
            ["audio", "volume", "sound", "mute", "output", "headphones", "speaker"]
        case .snap:
            ["window", "rectangle", "tile", "layout", "split", "halves", "resize", "move"]
        case .storage:
            ["disk", "space", "free", "cleanup", "clean", "cache", "caches", "full", "storage rescue"]
        case .codexQuota:
            ["codex", "grafana", "quota", "额度", "用量"]
        case .systemMonitor:
            ["cpu", "ram", "memory", "network", "disk", "内存", "网络", "硬盘"]
        case .permissions:
            ["accessibility", "camera", "microphone", "location", "automation", "full disk access", "contacts", "grant"]
        case .privacy:
            ["about", "version", "analytics", "telemetry", "data"]
        case .support:
            ["donate", "tip", "ko-fi", "sponsor", "github", "projects", "repositories"]
        }
    }

    @MainActor
    static func available(settings: NanoSettings) -> [SettingsDestination] {
        allCases.filter { destination in
            switch destination {
            case .agents: settings.isEnabled(.agents)
            case .voiceDictation: settings.isEnabled(.voiceDictation)
            case .cue: settings.isEnabled(.cue)
            case .mixer: settings.isEnabled(.mixer)
            case .snap: settings.isEnabled(.snap)
            case .storage: settings.isEnabled(.storage)
            case .codexQuota: settings.isEnabled(.codexQuota)
            case .systemMonitor: settings.isEnabled(.systemMonitor)
            default: true
            }
        }
    }

    /// The page a Bit gets while it's on.
    static func page(for module: NanoModuleID) -> SettingsDestination? {
        switch module {
        case .agents: .agents
        case .voiceDictation: .voiceDictation
        case .cue: .cue
        case .mixer: .mixer
        case .snap: .snap
        case .storage: .storage
        case .codexQuota: .codexQuota
        case .systemMonitor: .systemMonitor
        default: nil
        }
    }

    /// Pages matching a search, with the keyword that matched when the title didn't.
    @MainActor
    static func search(_ query: String, settings: NanoSettings) -> [(SettingsDestination, String?)] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return [] }
        return available(settings: settings).compactMap { destination in
            if destination.title.lowercased().contains(needle) { return (destination, nil) }
            guard let hit = destination.keywords.first(where: { $0.contains(needle) }) else { return nil }
            return (destination, hit.prefix(1).uppercased() + hit.dropFirst())
        }
    }
}

enum SettingsNavGroup: String, CaseIterable, Identifiable {
    case island
    case work
    case nano

    var id: String { rawValue }

    /// Groups are separated by space. Bits needs no heading: its store page
    /// leads the group.
    var title: String? { nil }

    var destinations: [SettingsDestination] {
        switch self {
        case .island: [.general, .island, .dashboard, .notifications]
        case .work: [.bits, .agents, .voiceDictation, .cue, .mixer, .snap, .storage, .codexQuota, .systemMonitor]
        case .nano: [.permissions, .privacy, .support]
        }
    }

    @MainActor
    func visibleDestinations(settings: NanoSettings) -> [SettingsDestination] {
        let available = SettingsDestination.available(settings: settings)
        return destinations.filter { available.contains($0) }
    }

    @MainActor
    static func visible(settings: NanoSettings) -> [SettingsNavGroup] {
        allCases.filter { !$0.visibleDestinations(settings: settings).isEmpty }
    }
}

enum SettingsChrome {
    /// Hard sRGB blue. `Color.accentColor` follows the Mac accent, which is green here.
    static let accent = Color(red: 10 / 255, green: 132 / 255, blue: 1)
    /// Amber that stays readable on light and dark glass.
    static let warning = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1, green: 0.70, blue: 0.36, alpha: 1)
            : NSColor(srgbRed: 0.65, green: 0.35, blue: 0.03, alpha: 1)
    })
    /// Green for a promise kept or a check that passed.
    static let success = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.18, green: 0.75, blue: 0.44, alpha: 1)
            : NSColor(srgbRed: 0.06, green: 0.47, blue: 0.24, alpha: 1)
    })
    /// The bright amber behind warning chips and their dots.
    static let warningFill = Color(red: 1, green: 0.64, blue: 0.24)
}

enum SettingsMotion {
    static func page(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : NanoMotion.smooth(0.25)
    }

    static func accordion(_ reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : NanoMotion.smooth(0.25)
    }

    /// The new page slides 8 pt in from the right; the old one only fades,
    /// and quickly, so the two never compete. No blur: on a full-height page
    /// it costs an offscreen pass every frame.
    static var pageTransition: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: SettingsPaneTransition(progress: 1),
                identity: SettingsPaneTransition(progress: 0)
            ),
            removal: .opacity.animation(.easeOut(duration: 0.12))
        )
    }
}

private struct SettingsPaneTransition: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(1 - progress)
            .offset(x: progress * 8)
    }
}

struct NanoSettingsView: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel

    @StateObject private var permissions: NanoPermissionMonitor
    @State private var destination: SettingsDestination?
    @State private var iconPlayToken: [SettingsDestination: Int] = [:]
    @State private var query = ""
    @State private var searchSelection = 0
    @State private var hoveredNav: SettingsDestination?
    /// The row a search result pointed at; cleared after a moment.
    @State private var highlight: String?
    @Namespace private var tabNamespace

    private static let paneTop = "settings.pane.top"
    @State private var paneGeneration = 0

    private struct PaneID: Hashable {
        let destination: SettingsDestination
        let generation: Int
    }

    // Update the handle and destination together if the creator's profile changes.
    static let creatorHandle = "@valenxi"
    static let creatorURL = URL(string: "https://x.com/valenxi?s=11&t=zI4V0oRLNb5oulf8uLjCBg")

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        settings: NanoSettings,
        viewModel: IslandViewModel,
        initialDestination: SettingsDestination = .general
    ) {
        self.settings = settings
        self.viewModel = viewModel
        _destination = State(initialValue: initialDestination)
        _permissions = StateObject(wrappedValue: NanoPermissionMonitor(viewModel: viewModel))
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 210)

            ScrollViewReader { proxy in
                ScrollView {
                    // A ZStack, so the outgoing and incoming pages overlap
                    // instead of stacking one above the other for a moment.
                    ZStack(alignment: .topLeading) {
                        selectedPane
                            .id(PaneID(destination: destination ?? .general, generation: paneGeneration))
                            .transition(SettingsMotion.pageTransition)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(30)
                    }
                    .id(Self.paneTop)
                    .animation(SettingsMotion.page(reduceMotion), value: destination)
                    // One switch style everywhere. Checkboxes read as a form to fill in.
                    .toggleStyle(HeroSwitchToggleStyle())
                    .environment(\.settingsHighlight, highlight)
                }
                .scrollIndicators(.never)
                // A new page starts at its top, not at the old page's scroll.
                .onChange(of: destination) { _, _ in
                    proxy.scrollTo(Self.paneTop, anchor: .top)
                }
                .onChange(of: paneGeneration) { _, _ in
                    proxy.scrollTo(Self.paneTop, anchor: .top)
                }
                .task(id: highlight) {
                    guard let target = highlight else { return }
                    // Let the page transition land before scrolling to the row.
                    try? await Task.sleep(for: .milliseconds(320))
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                        proxy.scrollTo(target, anchor: .center)
                    }
                    try? await Task.sleep(for: .seconds(1.6))
                    if highlight == target { highlight = nil }
                }
            }
            .background {
                SettingsContentPaneBackground(
                    reduceTransparency: reduceTransparency,
                    colorScheme: colorScheme
                )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.18 : 0.28), lineWidth: 0.8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.10), radius: 18, y: 8)
            .padding(.top, SettingsWindowChrome.titlebarClearance)
            .padding(.bottom, 8)
            .padding(.trailing, 8)
        }
        .background {
            SettingsWindowSurface(reduceTransparency: reduceTransparency, colorScheme: colorScheme)
                .ignoresSafeArea()
        }
        .ignoresSafeArea(.container, edges: .top)
        .modifier(SettingsWindowClearBackground())
        .modifier(NanoPermissionRefresh(monitor: permissions, viewModel: viewModel))
        .tint(SettingsChrome.accent)
        .frame(width: 920, height: 680)
        .onReceive(NotificationCenter.default.publisher(for: .nanoOpenSettings)) { note in
            if let page = (note.object as? String).flatMap(SettingsDestination.init(rawValue:)) {
                select(page)
            }
        }
        .onChange(of: settings.enabledModules) { _, _ in
            guard let destination, !SettingsDestination.available(settings: settings).contains(destination) else { return }
            select(.general, playIcon: false)
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: SettingsWindowChrome.titlebarClearance)
                .allowsHitTesting(false)

            searchField
                .padding(.horizontal, 12)
                .padding(.bottom, 12)

            ScrollViewReader { proxy in
                ScrollView {
                    Group {
                        if query.trimmingCharacters(in: .whitespaces).isEmpty {
                            navigation
                        } else {
                            searchResults
                        }
                    }
                    .padding(.horizontal, 12)
                    .animation(SettingsMotion.page(reduceMotion), value: destination)
                }
                .scrollIndicators(.never)
                // Arrow keys move the highlight; keep it in view.
                .onChange(of: searchSelection) { _, index in
                    proxy.scrollTo("search.\(index)", anchor: nil)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                brand
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .onSubmit {
                    let results = SettingsSearchItem.search(query, settings: settings)
                    if results.indices.contains(searchSelection) {
                        open(results[searchSelection])
                    } else if let page = SettingsDestination.search(query, settings: settings).first {
                        select(page.0)
                        query = ""
                    }
                }
                .onKeyPress(.downArrow) {
                    let count = SettingsSearchItem.search(query, settings: settings).count
                    guard count > 0 else { return .ignored }
                    searchSelection = min(searchSelection + 1, count - 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    searchSelection = max(searchSelection - 1, 0)
                    return .handled
                }
                .onKeyPress(.escape) {
                    guard !query.isEmpty else { return .ignored }
                    query = ""
                    return .handled
                }
                .onChange(of: query) { _, _ in searchSelection = 0 }
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
        }
    }

    private var navigation: some View {
        let groups = SettingsNavGroup.visible(settings: settings)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(groups) { group in
                if group != groups.first {
                    // Whole points: a half-point line dropped out on some rows.
                    Rectangle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(height: 1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                }
                VStack(alignment: .leading, spacing: 1) {
                    if let title = group.title {
                        Text(title)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 3)
                    }
                    ForEach(group.visibleDestinations(settings: settings)) { item in
                        navItem(item)
                    }
                }
            }
        }
    }

    private func navItem(_ item: SettingsDestination) -> some View {
        let selected = destination == item
        let missing = item == .permissions ? permissions.missing.count : 0

        return Button { select(item) } label: { HStack(spacing: 9) {
            Group {
                if let hoverIcon = item.hoverIcon {
                    SettingsHoverIconView(icon: hoverIcon, playToken: iconPlayToken[item, default: 0], size: 14)
                } else {
                    Image(systemName: item.symbol)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                }
            }
            .frame(width: 18, height: 22)
            .foregroundStyle(selected ? SettingsChrome.accent : Color.secondary)
            Text(item.title)
                .font(.system(size: 13, weight: selected ? .medium : .regular))
                .lineLimit(1)
            Spacer(minLength: 4)
            if item == .privacy {
                UpdateWaitingDot(checker: viewModel.updateChecker)
            }
            if missing > 0 {
                Text("\(missing)")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6)
                    .frame(height: 17)
                    .background(Color.orange, in: Capsule())
                    .help(missing == 1 ? String(localized: "1 permission not granted") : String(localized: "\(missing) permissions not granted"))
            }
        }
        // White on dark glass; white would vanish on light glass, so foreground there.
        .foregroundStyle(selected && colorScheme == .dark ? Color.white : Color.primary)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                    .matchedGeometryEffect(id: "settings-tab-pill", in: tabNamespace)
                    .transition(.opacity)
            } else if hoveredNav == item {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            }
        }
        .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hoveredNav = item } else if hoveredNav == item { hoveredNav = nil }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.title)
        .accessibilityValue(missing > 0 ? String(localized: "\(missing) not granted") : "")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(item) }
    }

    @ViewBuilder
    private var searchResults: some View {
        let results = SettingsSearchItem.search(query, settings: settings)
        let pages = SettingsDestination.search(query, settings: settings)
            .map(\.0)
            .filter { page in !results.contains { $0.destination == page } }
        VStack(alignment: .leading, spacing: 1) {
            if results.isEmpty && pages.isEmpty {
                Text("No settings match “\(query)”.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(8)
            }
            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                if index == 0 || results[index - 1].destination != item.destination {
                    Text(item.destination.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.top, index == 0 ? 0 : 8)
                        .padding(.bottom, 2)
                }
                searchRow(
                    symbol: item.destination.symbol,
                    title: item.title,
                    detail: item.detail,
                    selected: index == searchSelection
                ) { open(item) }
                .id("search.\(index)")
            }
            if !pages.isEmpty {
                Text("Pages")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.top, results.isEmpty ? 0 : 8)
                ForEach(pages) { page in
                    searchRow(symbol: page.symbol, title: page.title, detail: nil, selected: false) {
                        select(page)
                        query = ""
                    }
                }
            }
            if !results.isEmpty {
                Text("↑↓ to move, ↩ to open")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(8)
            }
        }
    }

    private func searchRow(
        symbol: String,
        title: String,
        detail: String?,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(width: 22, height: 22)
                    .background(
                        selected ? Color.white.opacity(0.22) : Color.primary.opacity(0.09),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12.5, weight: .medium))
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(selected ? Color.white.opacity(0.75) : Color.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? SettingsChrome.accent : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ item: SettingsSearchItem) {
        select(item.destination)
        query = ""
        highlight = item.anchor
    }

    private var brand: some View {
        HStack(spacing: 8) {
            NanoMark()
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text("Nano")
                    .font(.system(size: 12, weight: .semibold))
                if let creatorURL = Self.creatorURL {
                    Link("by \(Self.creatorHandle)", destination: creatorURL)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .help("Visit \(Self.creatorHandle) on X")
                }
            }
        }
    }

    private func select(_ item: SettingsDestination, playIcon: Bool = true) {
        // Picking the page you're on rebuilds it, so a drilled-in page
        // goes back to its top level.
        if item == (destination ?? .general) { paneGeneration += 1 }
        withAnimation(SettingsMotion.page(reduceMotion)) {
            destination = item
        }
        if playIcon {
            iconPlayToken[item, default: 0] += 1
        }
    }

    @ViewBuilder
    private var selectedPane: some View {
        switch destination ?? .general {
        case .general:
            GeneralSettingsPane(settings: settings, viewModel: viewModel, permissions: permissions, open: { select($0) })
        case .island:
            IslandSettingsPane(settings: settings, viewModel: viewModel)
        case .dashboard:
            DashboardSettingsPane(settings: settings, viewModel: viewModel)
        case .notifications:
            NotificationSettingsPane(settings: settings, viewModel: viewModel, permissions: permissions)
        case .bits:
            BitsSettingsPane(settings: settings, viewModel: viewModel, open: { select($0) })
        case .agents:
            AgentSettingsPane(settings: settings, viewModel: viewModel)
        case .voiceDictation:
            VoiceDictationSettingsPane(settings: settings, controller: viewModel.voiceDictation)
        case .mixer:
            MixerSettingsPane(settings: settings, store: viewModel.mixerStore, viewModel: viewModel) { viewModel.openModule(.mixer) }
        case .cue:
            CueSettingsPane(settings: settings, store: viewModel.cueStore, viewModel: viewModel)
        case .snap:
            SnapSettingsPane(settings: settings)
        case .storage:
            StorageSettingsPane(settings: settings, viewModel: viewModel, store: viewModel.storageStore) { viewModel.openModule(.storage) }
        case .codexQuota:
            CodexQuotaSettingsPane(store: viewModel.codexQuotaStore) { viewModel.openModule(.codexQuota) }
        case .systemMonitor:
            SystemMonitorSettingsPane(store: viewModel.systemMonitorStore) { viewModel.openModule(.systemMonitor) }
        case .permissions:
            PermissionsSettingsPane(monitor: permissions)
        case .privacy:
            PrivacySettingsPane(settings: settings, updates: viewModel.updateChecker, open: { select($0) })
        case .support:
            SupportSettingsPane()
        }
    }
}

private struct SettingsWindowClearBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.containerBackground(.clear, for: .window)
        } else {
            content
        }
    }
}

/// Island hybrid recipe: liquid glass with a black wash so desktop color does not blow through.
struct SettingsWindowSurface: View {
    var reduceTransparency: Bool
    var colorScheme: ColorScheme

    var body: some View {
        if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            ZStack {
                settingsGlass

                // Full-strength blur and a heavy wash: the desktop's colour
                // comes through, the text of windows behind does not.
                if colorScheme == .dark {
                    Color.black.opacity(0.68)
                } else {
                    Color(red: 0.98, green: 0.976, blue: 0.965).opacity(0.62)
                }
            }
        }
    }

    @ViewBuilder
    private var settingsGlass: some View {
        ZStack {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(.regular, in: .rect(cornerRadius: 0))
            }
            #endif
            Rectangle().fill(.thickMaterial)
        }
    }
}

struct SettingsContentPaneBackground: View {
    var reduceTransparency: Bool
    var colorScheme: ColorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                #if compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    Color.clear.glassEffect(.regular, in: shape)
                } else {
                    shape.fill(.thickMaterial)
                }
                #else
                shape.fill(.thickMaterial)
                #endif
            }

            if !reduceTransparency {
                shape.fill(colorScheme == .dark ? Color.black.opacity(0.3) : Color.white.opacity(0.4))
            }
        }
    }
}

// MARK: - Bits

/// The Bits store: every optional feature, with a switch, a way to its page,
/// and credit for the project it came from.
private struct BitsSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    let open: (SettingsDestination) -> Void

    var body: some View {
        SettingsPage(
            title: "Bits",
            subtitle: "Optional features. Each stays off, and downloads nothing, until you turn it on.",
            trailing: AnyView(
                Text("\(NanoBit.all.filter { settings.isEnabled($0.module) }.count) of \(NanoBit.all.count) on")
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            ),
            plainHeader: true
        ) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(NanoBit.all) { bit in
                    BitCard(bit: bit, settings: settings, viewModel: viewModel, open: open)
                        .settingsAnchor("bit.\(bit.module.rawValue)")
                }
            }

            SettingsSection("Request a Bit") {
                HStack(spacing: 12) {
                    SettingsIconTile(symbol: "plus.square.dashed", size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Suggest an open-source project")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Open an issue on GitHub with the project, what it would do, and how it could look in Nano.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Request a Bit") { NSWorkspace.shared.open(NanoLinks.requestBit) }
                        .buttonStyle(.nano(.quiet))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .settingsAnchor("bits.request")
        }
    }
}

/// A Bit on the Bits page: its live view over its colours, then what it is,
/// who made it, and a way to its page. Off dims the view.
private struct BitCard: View {
    let bit: NanoBit
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    let open: (SettingsDestination) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let module = bit.module
        let on = settings.isEnabled(module)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                SettingsGlow(colors: SettingsStageGlow.bit(module)).opacity(0.45)
                Rectangle().fill(.ultraThinMaterial).opacity(0.6)
                art
                    .padding(.horizontal, 12)
                    .frame(minWidth: 0, maxWidth: .infinity)
                    // Laid out at full width, then drawn a little smaller so
                    // three rows fit the 92 pt strip.
                    .scaleEffect(0.86)
                    .allowsHitTesting(false)
            }
            .frame(height: 92)
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
            .opacity(on ? 1 : 0.4)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1) }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(module.title).font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 8)
                    SettingsModuleSwitch(module: module, settings: settings)
                }
                Text(module.featureDescription)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                HStack(spacing: 8) {
                    if let source = bit.source {
                        credit(source)
                    } else if let author = bit.author {
                        Text("Made by \(author)").font(.system(size: 11.5)).foregroundStyle(.tertiary)
                    } else {
                        Text("Made by Nano").font(.system(size: 11.5)).foregroundStyle(.tertiary)
                    }
                    Spacer(minLength: 8)
                    if let page = SettingsDestination.page(for: module) {
                        Button("Settings") { open(page) }
                            .buttonStyle(.nano(.quiet))
                            .accessibilityLabel("\(module.title) settings")
                    }
                }
            }
            .padding(12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.055 : 0.04), in: shape)
        .background(colorScheme == .dark ? Color.clear : Color.white.opacity(0.45), in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.08), lineWidth: 0.5) }
    }

    @ViewBuilder
    private var art: some View {
        switch bit.module {
        case .agents: AgentStageArt(sessions: viewModel.sessionStore)
        case .voiceDictation: QuillStageArt(settings: settings, history: viewModel.voiceDictation.history)
        case .cue: CueStageArt(store: viewModel.cueStore)
        case .mixer: MixerStageArt(store: viewModel.mixerStore)
        case .storage: StorageStageArt(store: viewModel.storageStore, measures: settings.isEnabled(.storage))
        case .codexQuota:
            CodexQuotaSummary(store: viewModel.codexQuotaStore, layout: .strip, onIsland: false)
                .padding(12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        case .systemMonitor: SystemMonitorStageArt()
        case .snap:
            // Four fit a half-width card; the page shows all of them.
            HStack(spacing: 6) {
                ForEach(SnapLayout.all.prefix(4)) { layout in
                    SnapLayoutTile(layout: layout)
                        .environment(\.colorScheme, .dark)
                        .background(.black, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            .fixedSize()
            .accessibilityHidden(true)
        default: EmptyView()
        }
    }

    private func credit(_ source: NanoBit.Source) -> some View {
        HStack(spacing: 6) {
            Image(source.avatar)
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5) }
                .accessibilityHidden(true)
            Link("\(source.project) (\(source.license))", destination: source.repository)
                .font(.system(size: 11.5))
                .lineLimit(1)
        }
    }
}

// MARK: - General

private struct GeneralSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @ObservedObject var permissions: NanoPermissionMonitor
    let open: (SettingsDestination) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let features: [NanoModuleID] = [.music, .calendar, .weather, .timer, .camera, .tray]

    var body: some View {
        SettingsPage(
            title: "General",
            subtitle: "How Nano opens, and what it shows.",
            trailing: AnyView(
                Button("Replay setup") {
                    NotificationCenter.default.post(name: .nanoReplayOnboarding, object: nil)
                }
                .buttonStyle(.nano(.quiet))
                .help("Walk through features and Bits again. Your settings stay.")
                .settingsAnchor("setup.replay")
            ),
            art: AnyView(GeneralStageArt(
                settings: settings,
                permissions: permissions,
                updates: viewModel.updateChecker,
                loginItem: viewModel.loginItem,
                features: features,
                toggle: toggle
            ))
        ) {
            if !permissions.missing.isEmpty {
                SettingsBanner(
                    title: permissions.missing.count == 1
                        ? LocalizedStringResource("1 permission not granted")
                        : LocalizedStringResource("\(permissions.missing.count) permissions not granted"),
                    detail: "\(permissions.blockedSummary)",
                    action: "Review"
                ) { open(.permissions) }
            }

            UpdateAvailableBanner(checker: viewModel.updateChecker)

            NanoSetupChecklistCard(settings: settings, viewModel: viewModel, open: open)

            SettingsSection("Language") {
                AppLanguageRow()
                    .settingsAnchor("language.interface")
            }

            SettingsSection("Opening") {
                LoginItemRow(loginItem: viewModel.loginItem)
                    .settingsAnchor("open.login")
                SettingsToggleRow(
                    "Require a click to open",
                    subtitle: settings.clickToOpen
                        ? LocalizedStringResource("The dashboard stays closed until you click the island.")
                        : LocalizedStringResource("Hovering opens the island. A click keeps it open."),
                    isOn: $settings.clickToOpen
                )
                .settingsAnchor("open.click")
                SettingsToggleRow(
                    "Follow the active display",
                    subtitle: "Off keeps Nano on the display where you last placed it.",
                    isOn: $settings.followActiveDisplay
                )
                .settingsAnchor("open.display")
                SettingsToggleRow(
                    "Hide in full screen",
                    subtitle: "Nano steps aside while a video or app is full screen, and comes back when it leaves.",
                    isOn: $settings.hidesInFullScreen
                )
                .settingsAnchor("open.fullScreen")
                SettingsToggleRow(
                    "Automatically hide the island",
                    subtitle: "It hides while nothing is happening. Point at its spot to bring it back.",
                    isOn: $settings.autoHide
                )
                .settingsAnchor("open.autoHide")
                SettingsToggleRow(
                    "Show in the menu bar",
                    subtitle: "The Nano icon at the top right. Without it, open Nano again from Finder or Spotlight to reach Settings.",
                    isOn: $settings.showsMenuBarIcon
                )
                .settingsAnchor("open.menuBar")
            }

            if settings.isEnabled(.music) {
                SettingsSection("Music") {
                    SettingsRow("Player", subtitle: "Which app the island's music controls follow.") {
                        Picker("Player", selection: $settings.preferredMediaPlayer) {
                            Text("Automatic").tag(MediaPlayerKind?.none)
                            ForEach(MediaPlayerKind.allCases) { player in
                                Text(player.title).tag(Optional(player))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        .fixedSize()
                    }
                    .settingsAnchor("music.player")
                    if settings.preferredMediaPlayer == .qqMusic, QQMusicBridge.executable == nil {
                        Text("To use QQ Music, install media-control with Homebrew.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }

            SettingsSection {
                SettingsRow("Quit Nano", subtitle: "The island and its alerts stop until you open Nano again.") {
                    Button("Quit") { NSApp.terminate(nil) }
                        .controlSize(.small)
                }
                .settingsAnchor("app.quit")
            }
        }
    }

    private func toggle(_ module: NanoModuleID) {
        withAnimation(SettingsMotion.accordion(reduceMotion)) {
            settings.setEnabled(!settings.isEnabled(module), for: module)
        }
    }
}

/// General's stage art: the island's features as chips to switch, then the
/// version and how Nano opens.
private struct GeneralStageArt: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var permissions: NanoPermissionMonitor
    @ObservedObject var updates: NanoUpdateChecker
    @ObservedObject var loginItem: NanoLoginItem
    let features: [NanoModuleID]
    let toggle: (NanoModuleID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                ForEach(features, id: \.self) { module in
                    chip(module)
                        .settingsAnchor("feature.\(module.rawValue)")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Shown in the island: \(features.filter(settings.isEnabled).count) of \(features.count) on")
            SettingsStageFacts(facts: facts)
        }
    }

    private func chip(_ module: NanoModuleID) -> some View {
        let on = settings.isEnabled(module)
        let blocker = on ? requiredPermission(module).flatMap { permissions.missing.contains($0) ? $0 : nil } : nil
        // A Mac with no camera has nothing to preview. The chip can only turn it off.
        let noCamera = module == .camera && permissions.state(for: .camera) == .unavailable
        let help = noCamera ? String(localized: "No camera is connected to this Mac.")
            : blocker.map { String(localized: "\(module.title) needs \($0.title) access") }
            ?? (on ? String(localized: "\(module.title): on. Click to switch.") : String(localized: "\(module.title): off. Click to switch."))
        return SettingsStageChip(
            title: module.title,
            symbol: module.symbol,
            isOn: on,
            needsAttention: blocker != nil,
            help: help
        ) { toggle(module) }
        .disabled(noCamera && !on)
        .accessibilityLabel(module.title)
        .accessibilityValue(on ? (blocker == nil ? String(localized: "On") : String(localized: "On, needs \(blocker!.title) access")) : String(localized: "Off"))
        .accessibilityAddTraits(.isToggle)
    }

    private var facts: [SettingsStageFact] {
        var facts = [SettingsStageFact(value: "Nano \(NanoAppInfo.version)", verbatim: updateLabel)]
        facts.append(.init(label: loginItem.isEnabled || loginItem.needsApproval ? "Opens at login" : "Opens when you launch it"))
        facts.append(.init(label: settings.followActiveDisplay ? "Follows the active display" : "Stays on one display"))
        return facts
    }

    private var updateLabel: String {
        switch updates.status {
        case .available(let update): "· \(update.version) is out"
        case .checking: "checking for updates"
        case .failed: "couldn't check for updates"
        case .current, .noReleases: "up to date"
        case .idle: ""
        }
    }

    private func requiredPermission(_ module: NanoModuleID) -> NanoPermissionKind? {
        switch module {
        case .calendar: .calendar
        case .weather: .location
        case .camera: .camera
        default: nil
        }
    }
}

// MARK: - Island

private struct IslandSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @State private var focus: IslandPreviewFocus = .surface
    @State private var showsAdvanced = false
    @Environment(\.settingsHighlight) private var highlight

    /// Rows inside Advanced, which search has to open before it can show them.
    private static let advancedAnchors: Set<String> = ["island.width", "island.topOffset", "island.fitsMenuBar", "island.resetSize"]

    var body: some View {
        SettingsPage(
            title: "Island",
            subtitle: "Shape, size and surface. The preview follows what you change.",
            art: AnyView(IslandLivePreview(settings: settings, focus: focus, idleSize: viewModel.idleIslandSize))
        ) {
            VStack(alignment: .leading, spacing: 18) {
                    SettingsSection {
                        SettingsRow("Shape") {
                            Picker("Shape", selection: $settings.placement) {
                                ForEach(IslandPlacement.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        .onHover { if $0 { focus = .shape } }
                        .settingsAnchor("island.shape")

                        SettingsRow("Size") {
                            Picker("Size", selection: $settings.islandGeometry.size) {
                                ForEach(IslandSize.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        .onHover { if $0 { focus = .size } }
                        .settingsAnchor("island.size")

                        SettingsRow("Surface") {
                            Picker("Surface", selection: $settings.appearance) {
                                ForEach(IslandAppearance.allCases) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .fixedSize()
                        }
                        .onHover { if $0 { focus = .surface } }
                        .settingsAnchor("island.surface")
                    }

                    DisclosureGroup("Advanced", isExpanded: $showsAdvanced) {
                        VStack(alignment: .leading, spacing: 10) {
                            SettingsSection {
                                SettingsRow("Width") {
                                    Slider(
                                        value: $settings.islandGeometry.sideZone,
                                        in: settings.islandGeometry.sideZoneRange,
                                        step: 1
                                    ) { editing in
                                        if editing { focus = .width }
                                    }
                                    .labelsHidden()
                                    .controlSize(.small)
                                    .frame(width: 200)
                                    Text("\(Int(viewModel.idleIslandSize.width.rounded())) pt")
                                        .font(.system(size: 12, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                .onHover { if $0 { focus = .width } }
                                .settingsAnchor("island.width")

                                if settings.placement == .floating, settings.islandGeometry.isMini, viewModel.notchWidth == 0 {
                                    SettingsToggleRow(
                                        "Fit inside the menu bar",
                                        subtitle: "Mini shrinks to the menu bar's height, so it never covers a window.",
                                        isOn: $settings.miniFitsMenuBar
                                    )
                                    .settingsAnchor("island.fitsMenuBar")
                                }

                                if settings.placement == .floating, !viewModel.fitsMenuBar {
                                    pointSliderRow(
                                        String(localized: "Distance from top"),
                                        value: $settings.islandGeometry.floatingTopOffset,
                                        range: IslandGeometry.floatingTopOffsetRange,
                                        focus: .topOffset
                                    )
                                    .settingsAnchor("island.topOffset")
                                }
                            }

                            HStack {
                                Spacer()
                                Button("Reset Size and Position") { settings.resetIslandGeometry() }
                                    .controlSize(.small)
                                    .disabled(
                                        settings.islandGeometry.sideZone == IslandGeometry.standard.sideZone(for: settings.islandGeometry.size)
                                            && settings.islandGeometry.floatingTopOffset == IslandGeometry.standard.floatingTopOffset
                                    )
                            }
                            .settingsAnchor("island.resetSize")
                        }
                        .padding(.top, 8)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .settingsAnchor("island.advanced")
                    .onChange(of: highlight, initial: true) { _, target in
                        if let target, Self.advancedAnchors.contains(target) { showsAdvanced = true }
                    }

                    SettingsSection(verbatim: settings.appearance.title) {
                        colorRow(String(localized: "Surface color"), value: $settings.surfaceColor, focus: .surfaceColor)
                            .settingsAnchor("island.surfaceColor")
                        if settings.appearance != .solidBlack {
                            colorRow(
                                settings.appearance == .hybrid ? String(localized: "Lower gradient tint") : String(localized: "Glass tint"),
                                value: $settings.glassTintColor,
                                focus: .tint
                            )
                            .settingsAnchor("island.tint")
                        }
                        sliderRow(String(localized: "Surface opacity"), value: $settings.blackOpacity, range: 0.55...1, focus: .opacity)
                            .settingsAnchor("island.opacity")
                        if settings.appearance != .solidBlack {
                            sliderRow(String(localized: "Glass intensity"), value: $settings.blurIntensity, range: 0...1, focus: .glass)
                                .settingsAnchor("island.glass")
                        }
                        if settings.appearance == .hybrid {
                            sliderRow(String(localized: "Gradient midpoint"), value: $settings.gradientMidpoint, range: 0.25...0.8, focus: .midpoint)
                                .settingsAnchor("island.midpoint")
                        }
                    }

                    HStack {
                        Spacer()
                        Button("Reset Appearance") { settings.resetAppearance() }
                            .controlSize(.small)
                    }
                    .settingsAnchor("island.reset")

            }
            .onChange(of: settings.placement) { focus = .shape }
            .onChange(of: settings.islandGeometry.isMini) { focus = .size }
            .onChange(of: settings.appearance) { focus = .surface }
        }
    }

    private func colorRow(_ title: String, value: Binding<NanoColorValue>, focus target: IslandPreviewFocus) -> some View {
        SettingsRow(verbatim: title) {
            ColorPicker(title, selection: Binding(
                get: { value.wrappedValue.color },
                set: { value.wrappedValue = NanoColorValue(color: $0) }
            ), supportsOpacity: false)
            .labelsHidden()
        }
        .onHover { if $0 { focus = target } }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        focus target: IslandPreviewFocus
    ) -> some View {
        SettingsRow(verbatim: title) {
            Slider(value: value, in: range) { editing in
                if editing { focus = target }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 200)
            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .font(.system(size: 12, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
        .onHover { if $0 { focus = target } }
    }

    /// A slider for a length, labelled in points rather than percent.
    private func pointSliderRow(
        _ title: String,
        value: Binding<CGFloat>,
        range: ClosedRange<CGFloat>,
        focus target: IslandPreviewFocus
    ) -> some View {
        SettingsRow(verbatim: title) {
            Slider(value: value, in: range, step: 1) { editing in
                if editing { focus = target }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 200)
            Text("\(Int(value.wrappedValue.rounded())) pt")
                .font(.system(size: 12, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .onHover { if $0 { focus = target } }
    }
}

private enum IslandPreviewFocus {
    case shape, surface, surfaceColor, tint, opacity, glass, midpoint
    case size, width, topOffset

    /// Size rows preview the closed island, since that is what they change.
    var showsIdleIsland: Bool {
        switch self {
        case .size, .width, .topOffset: true
        default: false
        }
    }

    var title: String {
        switch self {
        case .shape: String(localized: "Shape")
        case .surface: String(localized: "Surface")
        case .surfaceColor: String(localized: "Surface color")
        case .tint: String(localized: "Tint")
        case .opacity: String(localized: "Surface opacity")
        case .glass: String(localized: "Glass intensity")
        case .midpoint: String(localized: "Gradient midpoint")
        case .size: String(localized: "Size")
        case .width: String(localized: "Width")
        case .topOffset: String(localized: "Distance from top")
        }
    }

    var detail: String {
        switch self {
        case .shape: String(localized: "Notch hangs from the top edge. Floating sits just below it.")
        case .surface: String(localized: "Solid Black hides the wallpaper. Glass lets it through. Hybrid is black on top, glass at the bottom.")
        case .surfaceColor: String(localized: "The island's base color. Black matches the notch.")
        case .tint: String(localized: "Colors the glass, and the lower edge of Hybrid.")
        case .opacity: String(localized: "Lower lets more of the wallpaper through.")
        case .glass: String(localized: "How strongly the glass blurs what's behind it.")
        case .midpoint: String(localized: "Where Hybrid's black gives way to glass.")
        case .size: String(localized: "Regular shows icons and words. Mini keeps the icons and drops the words, and plays volume and brightness inside it.")
        case .width: String(localized: "How much room the closed island gives its icons. It never gets too narrow for them.")
        case .topOffset: String(localized: "Nudges a floating island a few points up or down.")
        }
    }
}

/// The island over a wallpaper at the dashboard's real proportions (760 by
/// 300), drawn with the live appearance values.
private struct IslandLivePreview: View {
    @ObservedObject var settings: NanoSettings
    var focus: IslandPreviewFocus = .surface
    /// The closed island's size on this display.
    let idleSize: CGSize

    private var attached: Bool { settings.placement == .attached }
    /// Tall enough for the open island and its bar, plus the floating gap.
    private var sceneHeight: CGFloat {
        let islandHeight = ((attached ? 22 : 0) + DashboardLayout.fullHeight + DashboardLayout.inset * 2) * islandScale
        let top: CGFloat = attached ? 0 : 20 + settings.islandGeometry.floatingTopOffset
        return max(180, top + islandHeight + (IslandChromeMetrics.gap + IslandChromeMetrics.height) * barScale + 22)
    }
    /// The real bar at the island's half scale is too small to read, so the
    /// preview draws it a little larger.
    private let barScale: CGFloat = 0.7
    private let islandWidth: CGFloat = 380
    private var islandScale: CGFloat { islandWidth / 760 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        Color(red: 0.24, green: 0.33, blue: 0.55),
                        Color(red: 0.36, green: 0.22, blue: 0.42),
                        Color(red: 0.12, green: 0.10, blue: 0.16),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "apple.logo")
                        Text("Finder").fontWeight(.semibold)
                        Text("File   Edit   View").foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text("Thu 9:41")
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .frame(height: 22)
                    .background(Color.black.opacity(0.22))
                    Spacer()
                }
                Group {
                    if focus.showsIdleIsland {
                        idleIsland
                    } else {
                        VStack(spacing: IslandChromeMetrics.gap * barScale) {
                            island
                            ChromeBarPreview(settings: settings)
                                .scaleEffect(barScale, anchor: .top)
                                .frame(height: IslandChromeMetrics.height * barScale, alignment: .top)
                        }
                    }
                }
                .padding(.top, attached ? 0 : 20 + settings.islandGeometry.floatingTopOffset)
            }
            .frame(maxWidth: .infinity)
            .frame(height: sceneHeight)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
            }
            .environment(\.colorScheme, .dark)
            .accessibilityLabel("Island preview")
            .animation(.easeOut(duration: 0.25), value: settings.placement)
            .animation(.easeOut(duration: 0.2), value: settings.islandGeometry)
            .animation(.easeOut(duration: 0.25), value: focus.showsIdleIsland)

            VStack(alignment: .leading, spacing: 2) {
                Text(focus.title)
                    .font(.system(size: 12, weight: .semibold))
                Text(focus.detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .animation(nil, value: focus)
        }
    }

    /// Drawn at full size, then scaled, so corner radii and spacing keep the
    /// real island's proportions.
    private var island: some View {
        // The real island's geometry: the same inset on every side, its corner
        // radius, and room for the notch only when it hangs from one.
        let inset = DashboardLayout.inset
        let notchRoom: CGFloat = attached ? 22 : 0
        let radius = IslandHitGeometry.cornerRadius(expanded: true)
        let size = CGSize(width: 760, height: notchRoom + DashboardLayout.fullHeight + inset * 2)
        let shape = attached
            ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
            : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        let filled = DashboardLayout.filledAreas(settings)
        return ZStack(alignment: .topLeading) {
            IslandSurfaceBackground(
                appearance: settings.appearance,
                blackOpacity: settings.blackOpacity,
                glassIntensity: settings.blurIntensity,
                gradientMidpoint: settings.gradientMidpoint,
                surfaceColor: settings.surfaceColor,
                glassTintColor: settings.glassTintColor,
                cornerRadius: radius
            )
            // The dashboard's slots as plain wells, where they really sit.
            let placements = DashboardLayout.placements(
                width: size.width - inset * 2,
                filled: filled.isEmpty ? Set(DashboardArea.allCases) : filled
            )
            ForEach(DashboardArea.allCases) { area in
                if let frame = placements[area]?.frame {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(Color.white.opacity(settings.appearance == .glass ? 0.12 : 0.07))
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX + inset, y: frame.minY + inset + notchRoom)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay { shape.stroke(Color.white.opacity(settings.appearance == .solidBlack ? 0.08 : 0.2), lineWidth: 1.2) }
        .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
        .scaleEffect(islandScale, anchor: .top)
        .frame(width: islandWidth, height: size.height * islandScale, alignment: .top)
    }

    /// The closed island at its chosen size. Drawn larger than the dashboard
    /// preview so a few points of width or height are still visible.
    private var idleIsland: some View {
        let scale: CGFloat = 0.75
        let radius = IslandHitGeometry.cornerRadius(expanded: false, mini: settings.islandGeometry.isMini)
        let shape = attached
            ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
            : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        return IslandSurfaceBackground(
            appearance: settings.appearance,
            blackOpacity: settings.blackOpacity,
            glassIntensity: settings.blurIntensity,
            gradientMidpoint: settings.gradientMidpoint,
            surfaceColor: settings.surfaceColor,
            glassTintColor: settings.glassTintColor,
            cornerRadius: radius
        )
        .frame(width: idleSize.width, height: idleSize.height)
        .overlay {
            // What the closed island shows while music plays: art on the
            // left, levels on the right, the middle left for the notch.
            HStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: idleSize.height * 0.55, height: idleSize.height * 0.55)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    ForEach([0.5, 0.9, 0.65, 0.8], id: \.self) { level in
                        Capsule().fill(Color.white.opacity(0.85)).frame(width: 2.5, height: idleSize.height * 0.45 * level)
                    }
                }
            }
            .padding(.horizontal, idleSize.height * 0.3)
            .padding(.top, attached ? idleSize.height * 0.1 : 0)
        }
        .clipShape(shape)
        .overlay { shape.stroke(Color.white.opacity(settings.appearance == .solidBlack ? 0.08 : 0.2), lineWidth: 1.2) }
        .shadow(color: .black.opacity(0.34), radius: 9, y: 4)
        .scaleEffect(scale, anchor: .top)
        .frame(width: idleSize.width * scale, height: idleSize.height * scale, alignment: .top)
    }
}

/// The pill under the open island as it is now: Home, then the saved buttons
/// whose features are on, beside Settings and Pin. Drawn only, never pressed.
private struct ChromeBarPreview: View {
    @ObservedObject var settings: NanoSettings

    var body: some View {
        let modules = settings.visibleChromeButtons
        HStack(spacing: IslandChromeMetrics.clusterGap) {
            IslandChromeBar(homeSelected: true, homeEnabled: false, modules: modules, onHome: {})
                .frame(width: IslandChromeMetrics.pillWidth(items: 1 + modules.count), height: IslandChromeMetrics.height)
                .background { surface }
            HStack(spacing: 8) {
                Image(systemName: "gearshape")
                Image(systemName: "pin")
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: IslandChromeMetrics.utilityWidth, height: IslandChromeMetrics.height)
            .background { surface }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: modules)
        .accessibilityElement()
        .accessibilityLabel("Buttons under the island: " + (["Home"] + modules.map(\.title)).joined(separator: ", "))
    }

    private var surface: some View {
        IslandSurfaceBackground(
            appearance: settings.appearance,
            blackOpacity: settings.blackOpacity,
            glassIntensity: settings.blurIntensity,
            gradientMidpoint: settings.gradientMidpoint,
            surfaceColor: settings.surfaceColor,
            glassTintColor: settings.glassTintColor,
            cornerRadius: IslandChromeMetrics.height / 2
        )
        .clipShape(Capsule())
        .overlay { Capsule().strokeBorder(Color.white.opacity(settings.appearance == .solidBlack ? 0.08 : 0.2), lineWidth: 1) }
    }
}

// MARK: - Dashboard

private struct DashboardSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @State private var confirmingRestore = false

    var body: some View {
        SettingsPage(
            title: "Dashboard",
            subtitle: "What the open island shows. Drag features into slots, or click a slot to choose.",
            trailing: AnyView(HStack(spacing: 8) {
                Button("Restore default") { confirmingRestore = true }
                    .buttonStyle(.nano(.quiet))
                    .confirmationDialog("Restore the default dashboard?", isPresented: $confirmingRestore) {
                        Button("Restore default", role: .destructive) { settings.resetDashboardLayout() }
                    } message: {
                        Text("Your current layout is replaced. Buttons under the island stay as they are.")
                    }
                Button(viewModel.phase == .pinnedDashboard ? String(localized: "Close Dashboard") : String(localized: "Open Dashboard")) {
                    viewModel.togglePinnedDashboard()
                }
                .buttonStyle(.nano(.primary))
            })
        ) {
            SettingsSection("Slots") {
                DashboardEditor(settings: settings, viewModel: viewModel)
                    .padding(SettingsRowMetrics.horizontalPadding)
            }
            .settingsAnchor("dashboard.editor")

            ChromeButtonsEditor(settings: settings)
                .settingsAnchor("dashboard.buttons")
        }
    }
}

/// "Buttons under the island": Home first and fixed, then the saved buttons,
/// reordered by dragging or from each row's menu.
private struct ChromeButtonsEditor: View {
    @ObservedObject var settings: NanoSettings
    @State private var dragging: NanoModuleID?

    private var count: Int { 1 + settings.chromeButtons.count }
    private var total: Int { 1 + NanoSettings.maxChromeButtons }
    private var hidden: Int { settings.chromeButtons.count - settings.visibleChromeButtons.count }

    var body: some View {
        SettingsSection(
            "Buttons under the island",
            trailing: settings.chromeButtons.count > 1 ? "Drag to reorder" : nil,
            footer: "Up to \(total) fit under the island. A feature that's off can't be added until you turn it on. With a row selected, ⌥↑ and ⌥↓ move it."
        ) {
            SettingsRow(
                "Home",
                symbol: "house.fill",
                subtitle: "Back to the dashboard",
                leading: AnyView(handle(locked: true))
            ) {
                Text("Always first")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(settings.chromeButtons.enumerated()), id: \.element) { index, module in
                row(module, index: index)
            }

            HStack(spacing: 10) {
                addMenu
                Spacer()
                Text(hidden > 0 ? "\(count) of \(total), \(hidden) hidden" : "\(count) of \(total)")
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, SettingsRowMetrics.horizontalPadding)
            .frame(minHeight: 44)
        }
    }

    private func row(_ module: NanoModuleID, index: Int) -> some View {
        let on = settings.isEnabled(module)
        let isBit = [NanoModuleID.cue, .mixer, .storage, .codexQuota, .systemMonitor].contains(module)
        return SettingsRow(
            verbatim: module.title,
            symbol: module.symbol,
            subtitle: on ? module.featureDescription
                : isBit ? String(localized: "Off in Bits, so it's hidden for now.")
                : String(localized: "Off in General, so it's hidden for now."),
            leading: AnyView(handle(locked: false))
        ) {
            Button {
                withAnimation(.easeOut(duration: 0.18)) { settings.removeChromeButton(module) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 22, height: 22)
                    .background(Color.primary.opacity(0.08), in: Circle())
            }
            .buttonStyle(.nanoPress)
            .foregroundStyle(.secondary)
            .help("Remove \(module.title)")
            .accessibilityLabel("Remove \(module.title)")
        }
        .opacity(on ? 1 : 0.6)
        .opacity(dragging == module ? 0.4 : 1)
        .background(Color.primary.opacity(0.001))
        .onDrag {
            dragging = module
            return NSItemProvider(object: module.rawValue as NSString)
        }
        .onDrop(of: [.text], delegate: ChromeButtonDrop(target: module, settings: settings, dragging: $dragging))
        .task(id: dragging == module) {
            // A drag that's cancelled or dropped off the rows never calls
            // performDrop, so clear it once the button is up.
            guard dragging == module else { return }
            while !Task.isCancelled, dragging == module {
                try? await Task.sleep(for: .milliseconds(150))
                if NSEvent.pressedMouseButtons & 1 == 0 { dragging = nil }
            }
        }
        .contextMenu {
            Button("Move up") { move(module, by: -1) }.disabled(index == 0)
            Button("Move down") { move(module, by: 1) }.disabled(index == settings.chromeButtons.count - 1)
            Divider()
            Button("Remove \(module.title)") {
                withAnimation(.easeOut(duration: 0.18)) { settings.removeChromeButton(module) }
            }
        }
        .focusable()
        .onKeyPress(keys: [.upArrow, .downArrow], phases: .down) { press in
            guard press.modifiers.contains(.option) else { return .ignored }
            move(module, by: press.key == .upArrow ? -1 : 1)
            return .handled
        }
        .accessibilityAction(named: "Move up") { move(module, by: -1) }
        .accessibilityAction(named: "Move down") { move(module, by: 1) }
    }

    private func move(_ module: NanoModuleID, by offset: Int) {
        guard let index = settings.chromeButtons.firstIndex(of: module) else { return }
        withAnimation(.easeOut(duration: 0.18)) { settings.moveChromeButton(module, to: index + offset) }
    }

    private func handle(locked: Bool) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.tertiary)
            .opacity(locked ? 0.35 : 1)
            .accessibilityHidden(true)
    }

    private var addMenu: some View {
        let free = NanoSettings.chromeButtonChoices.filter { !settings.chromeButtons.contains($0) }
        let bits: [NanoModuleID] = [.cue, .mixer, .storage, .codexQuota, .systemMonitor]
        return Menu {
            Section("Features") {
                ForEach(free.filter { !bits.contains($0) }, id: \.self) { menuItem($0, offIn: "General") }
            }
            Section("Bits") {
                ForEach(free.filter(bits.contains), id: \.self) { menuItem($0, offIn: "Bits") }
            }
        } label: {
            Label("Add button", systemImage: "plus")
        }
        .menuStyle(.button)
        .buttonStyle(.nano(.quiet))
        .fixedSize()
        .disabled(settings.chromeButtons.count >= NanoSettings.maxChromeButtons || free.isEmpty)
        .help(settings.chromeButtons.count >= NanoSettings.maxChromeButtons ? "All \(total) places are taken. Remove one to add another." : "Add a button under the island")
    }

    @ViewBuilder
    private func menuItem(_ module: NanoModuleID, offIn page: String) -> some View {
        let on = settings.isEnabled(module)
        Button {
            withAnimation(.easeOut(duration: 0.18)) { settings.addChromeButton(module) }
        } label: {
            Label(on ? module.title : "\(module.title), off in \(page)", systemImage: module.symbol)
        }
        .disabled(!on)
    }
}

/// Moves the dragged button to the row it's over, live, so the list shows
/// where it will land.
private struct ChromeButtonDrop: DropDelegate {
    let target: NanoModuleID
    let settings: NanoSettings
    @Binding var dragging: NanoModuleID?

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != target,
              let index = settings.chromeButtons.firstIndex(of: target) else { return }
        withAnimation(.easeOut(duration: 0.18)) { settings.moveChromeButton(dragging, to: index) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

// MARK: - Notifications

/// The pages Notifications drills into, for events with their own settings.
private enum NotificationDrill {
    case system, mediaKeys
}

private struct NotificationSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @ObservedObject var permissions: NanoPermissionMonitor
    @State private var drill: NotificationDrill?
    /// Into a page slides left, back out slides right.
    @State private var drillingIn = true
    @Environment(\.settingsHighlight) private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: 0).id(Self.top)
                drillContent
            }
            .onChange(of: drill) { _, _ in proxy.scrollTo(Self.top, anchor: .top) }
        }
    }

    private static let top = "notif.top"

    private var drillContent: some View {
        Group {
            switch drill {
            case .system:
                SystemNotificationSettingsPage(settings: settings, viewModel: viewModel) { go(nil) }
            case .mediaKeys:
                MediaKeySettingsPage(settings: settings, viewModel: viewModel) { go(nil) }
            case nil:
                eventList
            }
        }
        .id(drill)
        .transition(drillTransition)
        // Search for a drilled setting opens its page; anything else on
        // Notifications comes back to the list.
        .onChange(of: highlight, initial: true) { _, target in
            guard let target, target.hasPrefix("notif.") else { return }
            drill = target == "notif.mediaKeys" ? .mediaKeys
                : target.hasPrefix("notif.system.") ? .system : nil
        }
    }

    private var drillTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let lead: Edge = drillingIn ? .trailing : .leading
        let trail: Edge = drillingIn ? .leading : .trailing
        return .asymmetric(insertion: .move(edge: lead), removal: .move(edge: trail))
    }

    private func go(_ page: NotificationDrill?) {
        // The page leaving keeps the transition it last drew with, so the
        // direction has to land a frame before the page changes.
        drillingIn = page != nil
        Task { @MainActor in
            withAnimation(NanoMotion.smooth(0.32)) { drill = page }
        }
    }

    private var eventList: some View {
        let sources = visibleSources
        let on = sources.filter(settings.isNotificationEnabled).count
        var facts = [SettingsStageFact(value: "\(on) of \(sources.count)", label: "on")]
        if settings.isEnabled(.agents) {
            facts.append(.init(label: "Agent updates stay six seconds. Approvals and questions stay until you answer."))
        }
        return SettingsPage(
            title: "Notifications",
            subtitle: "Events that open the island on their own. Click a preview to see it live.",
            glow: SettingsStageGlow.notifications,
            art: AnyView(NotificationStageCard(center: viewModel.notificationCenter)),
            facts: facts
        ) {
            SettingsSection("Events") {
                ForEach(sources, id: \.self) { source in
                    let needsAccess = source == .system && permissions.missing.contains(.fullDisk)
                    SettingsRow(
                        verbatim: source.title,
                        symbol: source.symbol,
                        subtitle: needsAccess ? String(localized: "Needs Full Disk Access") : summary(source),
                        subtitleIsWarning: needsAccess
                    ) {
                        previewButton(source)
                        Toggle(source.title, isOn: Binding(
                            get: { settings.isNotificationEnabled(source) },
                            set: { settings.setNotificationEnabled($0, for: source) }
                        ))
                        .labelsHidden()
                        .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
                        chevron(source)
                    }
                    .settingsAnchor("notif.\(source.rawValue)")
                }
            }

            if settings.isNotificationEnabled(.agent) {
                SettingsSection("Agent cards") {
                    SettingsToggleRow(
                        "Outline cards that need you",
                        subtitle: "A moving outline in the agent's color around approvals and questions. Off keeps the cards quieter.",
                        isOn: $settings.agentCardOutline
                    )
                    .settingsAnchor("notif.agentOutline")
                }
            }
        }
    }

    /// Every row keeps the slot, so the switches line up.
    @ViewBuilder
    private func chevron(_ source: IslandNotificationSource) -> some View {
        if let page = drillPage(source) {
            Button { go(page) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.nanoPress)
            .help("\(drillTitle(page)) settings")
            .accessibilityLabel("\(drillTitle(page)) settings")
        } else {
            Color.clear.frame(width: 20, height: 28).accessibilityHidden(true)
        }
    }

    private func drillPage(_ source: IslandNotificationSource) -> NotificationDrill? {
        switch source {
        case .system: .system
        case .volume, .brightness: .mediaKeys
        default: nil
        }
    }

    private func drillTitle(_ page: NotificationDrill) -> String {
        page == .system ? "macOS notifications" : "Media keys"
    }

    private func summary(_ source: IslandNotificationSource) -> String {
        switch source {
        case .volume: String(localized: "When the volume keys change")
        case .brightness: String(localized: "When the brightness keys change")
        case .bluetooth: String(localized: "AirPods, mice, and keyboards connecting")
        case .battery: String(localized: "When a laptop starts charging")
        case .timer: String(localized: "When a timer finishes")
        case .agent: String(localized: "Finished, needs approval, or has a question")
        case .system: String(localized: "iMessage, calls, Mail, and every other app")
        }
    }

    /// The pill is the preview button. Sources with variants list them on
    /// right-click; a plain click shows the most common one.
    private func previewButton(_ source: IslandNotificationSource) -> some View {
        Button {
            previewDefault(source)
        } label: {
            NotificationPreviewPill(source: source, isOn: settings.isNotificationEnabled(source))
        }
        .buttonStyle(.plain)
        .help(hasVariants(source) ? String(localized: "Show on the island. Right-click for more.") : String(localized: "Show on the island"))
        .contextMenu { variants(source) }
        .accessibilityLabel("Preview \(source.title)")
    }

    private func hasVariants(_ source: IslandNotificationSource) -> Bool {
        source == .agent || source == .bluetooth || source == .system
    }

    private func previewDefault(_ source: IslandNotificationSource) {
        switch source {
        case .agent:
            viewModel.previewNotification(.agentPreview(provider: .claude, kind: .completion))
        case .bluetooth:
            previewBluetooth(name: "AirPods Pro", category: .headphones)
        case .system:
            if let first = IslandNotification.SystemPreviewKind.allCases.first {
                viewModel.previewNotification(.systemPreview(kind: first))
            }
        default:
            viewModel.previewNotification(source)
        }
    }

    @ViewBuilder
    private func variants(_ source: IslandNotificationSource) -> some View {
        switch source {
        case .agent:
            Button("New agent found") {
                viewModel.previewNotification(.agentSetup(provider: .gemini))
            }
            Divider()
            ForEach(AgentProviderID.supported) { provider in
                Menu(provider.title) {
                    Button("Approval") {
                        viewModel.previewNotification(.agentPreview(provider: provider, kind: .permission))
                    }
                    Button("Question") {
                        viewModel.previewNotification(.agentPreview(provider: provider, kind: .question))
                    }
                    Button("Completed") {
                        viewModel.previewNotification(.agentPreview(provider: provider, kind: .completion))
                    }
                    if provider == .claude {
                        Button("Plan") {
                            viewModel.previewNotification(.agentPlanPreview(provider: provider))
                        }
                    }
                }
            }
        case .bluetooth:
            Button("AirPods Pro") { previewBluetooth(name: "AirPods Pro", category: .headphones) }
            Button("AirPods Max") { previewBluetooth(name: "AirPods Max", category: .headphones) }
            Button("Magic Keyboard") { previewBluetooth(name: "Magic Keyboard with Touch ID", category: .keyboard) }
            Button("Magic Mouse") { previewBluetooth(name: "Magic Mouse", category: .mouse) }
        case .system:
            ForEach(IslandNotification.SystemPreviewKind.allCases) { kind in
                Button(kind.title) { viewModel.previewNotification(.systemPreview(kind: kind)) }
            }
        default:
            Button("Show on the island") { viewModel.previewNotification(source) }
        }
    }

    private func previewBluetooth(name: String, category: BluetoothAccessoryCategory) {
        viewModel.previewNotification(
            .bluetooth(
                name: name,
                category: category,
                connected: true,
                address: "settings-preview:\(category.rawValue):\(name)"
            )
        )
    }

    private var visibleSources: [IslandNotificationSource] {
        IslandNotificationSource.allCases.filter(settings.isNotificationSourceAvailable)
    }
}

/// The newest real notification, drawn as it lands on the island. Message
/// text stays out of Settings: a macOS notification shows only its app.
private struct NotificationStageCard: View {
    @ObservedObject var center: IslandNotificationCenter

    var body: some View {
        let latest = center.recents.first
        HStack(spacing: 11) {
            Group {
                if let latest {
                    NotificationHistoryIcon(notification: latest)
                } else {
                    Image(systemName: "bell.badge")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(latest.map(headline) ?? "Nothing has landed yet")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text(detail(latest))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(width: 380, height: 58)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(latest.map { "Latest notification: \(headline($0)), \(detail($0))" } ?? "No notifications yet")
    }

    private func headline(_ item: IslandNotification) -> String {
        item.systemContent?.appName ?? item.title
    }

    private func detail(_ item: IslandNotification?) -> String {
        guard let item else { return "Events you turn on below land here. Click a preview to try one." }
        if item.systemContent != nil { return "macOS notification" }
        return item.subtitle ?? item.source.title
    }
}

/// "‹ Notifications" above a drilled page's own title.
private struct NotificationDrillPage<Trailing: View, Content: View>: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    let back: () -> Void
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: back) {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("Notifications")
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(SettingsChrome.accent)
                .contentShape(Rectangle())
            }
            .buttonStyle(.nanoPress)
            .keyboardShortcut("[", modifiers: .command)
            .help("Back to Notifications")
            .accessibilityLabel("Back to Notifications")
            SettingsPage(title: title, subtitle: subtitle, trailing: AnyView(trailing), plainHeader: true) {
                content
            }
        }
    }
}

private struct MediaKeySettingsPage: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @ObservedObject private var interceptor: MediaKeyInterceptor
    let back: () -> Void

    init(settings: NanoSettings, viewModel: IslandViewModel, back: @escaping () -> Void) {
        self.settings = settings
        self.viewModel = viewModel
        self.back = back
        _interceptor = ObservedObject(wrappedValue: viewModel.mediaKeyInterceptor)
    }

    var body: some View {
        NotificationDrillPage(
            title: "Media keys",
            subtitle: "Volume and brightness share these. Nano can take the keys so only its HUD appears.",
            back: back
        ) {
            EmptyView()
        } content: {
            SettingsSection("Events") {
                eventToggle(.volume)
                eventToggle(.brightness)
            }

            SettingsSection("Keys") {
                SettingsRow(
                    verbatim: String(localized: "Replace the macOS HUD"),
                    subtitle: replaceDetail,
                    subtitleIsWarning: interceptor.status == .needsAccessibility || interceptor.status == .failed
                ) {
                    if interceptor.status == .needsAccessibility {
                        Button("Grant") { NanoAccessibilityPermission.requestIfNeeded() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                    switchFor($settings.hudReplacesSystemHUD, "Replace the macOS HUD")
                }
                .onChange(of: settings.hudReplacesSystemHUD) { _, on in
                    if on { NanoAccessibilityPermission.requestIfNeeded() }
                }
                .settingsAnchor("notif.mediaKeys")

                if settings.hudReplacesSystemHUD {
                    let noAdjustableDisplay = DisplayBrightnessService.controllableDisplay == nil
                    SettingsToggleRow(
                        "Volume keys",
                        subtitle: "Including mute. Option-Shift steps in quarter increments, like macOS.",
                        isOn: $settings.hudReplacesVolumeKeys
                    )
                    SettingsToggleRow(
                        "Brightness keys",
                        subtitle: noAdjustableDisplay
                            ? "No adjustable display found, so macOS keeps handling these keys."
                            : "Adjusts the built-in display.",
                        isOn: $settings.hudReplacesBrightnessKeys
                    )
                    .disabled(noAdjustableDisplay)
                    .opacity(noAdjustableDisplay ? 0.45 : 1)
                    SettingsToggleRow(
                        "Play feedback sound",
                        subtitle: "The macOS tick when the volume changes.",
                        isOn: $settings.hudVolumeFeedbackSound
                    )
                }
            }
        }
    }

    private func eventToggle(_ source: IslandNotificationSource) -> some View {
        SettingsToggleRow(
            verbatim: source.title,
            symbol: source.symbol,
            subtitle: source == .volume
                ? String(localized: "Show the island when the volume keys change.")
                : String(localized: "Show the island when the brightness keys change."),
            isOn: Binding(
                get: { settings.isNotificationEnabled(source) },
                set: { settings.setNotificationEnabled($0, for: source) }
            )
        )
    }

    private func switchFor(_ value: Binding<Bool>, _ label: String) -> some View {
        Toggle(label, isOn: value)
            .labelsHidden()
            .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
    }

    private var replaceDetail: String {
        switch interceptor.status {
        case .needsAccessibility:
            String(localized: "Needs Accessibility. Nano takes over the keys only after it is allowed to control your Mac.")
        case .failed:
            String(localized: "The key intercept could not start. Try turning it off and on.")
        default:
            String(localized: "Volume and brightness keys go to Nano first. Sliders in Control Center still show the Apple HUD.")
        }
    }
}

/// macOS notifications: access, how cards look, calls, iMessage, and the
/// per-app mute list.
private struct SystemNotificationSettingsPage: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @ObservedObject private var store: NotificationCenterStore
    @ObservedObject private var contacts: ContactPhotoProvider
    @ObservedObject private var suppressor: NativeBannerSuppressor
    @State private var tick = 0
    let back: () -> Void

    init(settings: NanoSettings, viewModel: IslandViewModel, back: @escaping () -> Void) {
        self.settings = settings
        self.viewModel = viewModel
        self.back = back
        _store = ObservedObject(wrappedValue: viewModel.notificationStore)
        _contacts = ObservedObject(wrappedValue: viewModel.contactPhotos)
        _suppressor = ObservedObject(wrappedValue: viewModel.bannerSuppressor)
    }

    var body: some View {
        let _ = tick
        NotificationDrillPage(
            title: "macOS notifications",
            subtitle: "iMessage, calls, Mail and every other app, shown on the island as they arrive.",
            back: back
        ) {
            Toggle("macOS notifications", isOn: Binding(
                get: { settings.isNotificationEnabled(.system) },
                set: { settings.setNotificationEnabled($0, for: .system) }
            ))
            .labelsHidden()
            .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
        } content: {
            SettingsSection {
                SettingsRow(
                    verbatim: accessTitle,
                    symbol: accessSymbol,
                    subtitle: accessDetail,
                    subtitleIsWarning: store.access == .needsFullDiskAccess || store.access == .unavailable
                ) {
                    if store.access == .needsFullDiskAccess {
                        Button("Grant") { openPrivacySettings(NanoPermissionKind.fullDisk.settingsAnchor) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .accessibilityLabel("Grant Full Disk Access")
                    }
                }
                .settingsAnchor("notif.system.access")
            }

            SettingsSection("Cards") {
                SettingsToggleRow(
                    "Show message text",
                    subtitle: "Display the body of each notification, not only its title.",
                    isOn: $settings.systemNotificationsShowBody
                )
                .settingsAnchor("notif.system.body")
                SettingsToggleRow(
                    "Show app buttons",
                    subtitle: "Complete, Archive, Snooze and the other buttons an app registered. They press the matching macOS banner button, so they work best with the banner visible.",
                    isOn: $settings.systemNotificationsShowActions
                )
                .settingsAnchor("notif.system.actions")
                SettingsToggleRow(
                    "Hide previews while the camera is on",
                    subtitle: "On a FaceTime or Zoom call, cards show only the app name. Sharing your screen without the camera isn't covered.",
                    isOn: $settings.systemNotificationsHidePreviewsOnCamera
                )
                .settingsAnchor("notif.system.camera")
                .onChange(of: settings.systemNotificationsHidePreviewsOnCamera) { _, on in
                    if on { viewModel.cameraMonitor.start() } else { viewModel.cameraMonitor.stop() }
                }
                SettingsToggleRow(
                    "Catch up after sleep or lock",
                    subtitle: "One \"While you were away\" card sums up what arrived. Click it to open the history.",
                    isOn: $settings.systemNotificationsCatchUp
                )
                .settingsAnchor("notif.system.catchUp")
                SettingsToggleRow(
                    "Handle notifications with Nano",
                    subtitle: NanoAccessibilityPermission.isTrusted
                        ? "Keep agent actions in Nano and dismiss matching macOS banners when macOS allows it."
                        : "Close the matching macOS banner once the island shows it. Needs Accessibility, which Nano already asks for.",
                    isOn: $settings.systemNotificationsHideNativeBanner
                )
                .settingsAnchor("notif.system.banners")
                if settings.systemNotificationsHideNativeBanner {
                    if let status = suppressor.setupStatus {
                        SettingsRow(verbatim: status)
                    }
                    ForEach(suppressor.issues) { issue in
                        SettingsRow(
                            "Banner setup needed for \(issue.appName)",
                            subtitle: issue.outcome == .grouped
                                ? "macOS only offers a group-wide dismissal. Set up for me turns off this app's Desktop banners and keeps Notification Center on."
                                : "Nano couldn't confirm the banner closed. Check Accessibility, or turn off this app's Desktop banners and keep Allow Notifications on.",
                            subtitleIsWarning: true
                        ) {
                            Button("Open settings") { suppressor.openSettings(for: issue) }
                                .controlSize(.small)
                            Button("Set up for me") {
                                Task { await suppressor.configureDesktopBanners(for: issue, storeReady: store.access == .ready) }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(suppressor.setupInProgress || store.access != .ready)
                        }
                    }
                }
            }

            SettingsSection(
                "Calls",
                footer: "Answer or decline on the macOS banner; macOS gives no other way. Mute FaceTime or Phone below to turn this off."
            ) {
                SettingsRow(
                    "Who's calling",
                    symbol: "phone.fill",
                    subtitle: "FaceTime and iPhone calls show the caller while the macOS banner is up. Click the card to open FaceTime."
                )
                .settingsAnchor("notif.system.calls")
                CallWatcherDiagnosticsRow(watcher: viewModel.callWatcher)
                    .padding(.horizontal, SettingsRowMetrics.horizontalPadding)
                    .frame(minHeight: 40)
            }

            SettingsSection("iMessage") {
                SettingsToggleRow(
                    "Reply from the island",
                    subtitle: "Type a reply inside the card. macOS asks once to let Nano control Messages.",
                    isOn: $settings.systemNotificationsInlineReply
                )
                .settingsAnchor("notif.system.reply")
                SettingsRow(
                    "Sender photos",
                    subtitle: "\(contactsDetail)",
                    subtitleIsWarning: settings.systemNotificationsContactPhotos && contacts.authorization != .authorized
                        && contacts.authorization != .notDetermined
                ) {
                    if settings.systemNotificationsContactPhotos, contacts.authorization != .authorized {
                        Button(contacts.authorization == .notDetermined ? "Allow" : "Grant") {
                            if contacts.authorization == .notDetermined {
                                contacts.requestAccess()
                            } else {
                                openPrivacySettings("Privacy_Contacts")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    Toggle("Sender photos", isOn: $settings.systemNotificationsContactPhotos)
                        .labelsHidden()
                        .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
                }
                .onChange(of: settings.systemNotificationsContactPhotos) { _, on in
                    if on { contacts.requestAccess() }
                }
                .settingsAnchor("notif.system.photos")
                SettingsToggleRow(
                    "Mark read after replying",
                    subtitle: "Opens the conversation in Messages behind your windows so the unread badge clears. Messages may show its window.",
                    isOn: $settings.systemNotificationsMarkReadAfterReply
                )
                .settingsAnchor("notif.system.markRead")
            }

            mutedApps
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            contacts.refreshAuthorization()
            viewModel.notificationStore.refresh()
            tick += 1
        }
    }

    @ViewBuilder
    private var mutedApps: some View {
        let excluded = settings.systemNotificationExcludedApps.sorted {
            SystemNotificationAppInfo.name(for: $0).localizedCaseInsensitiveCompare(
                SystemNotificationAppInfo.name(for: $1)
            ) == .orderedAscending
        }
        SettingsSection(
            "Muted apps",
            trailing: excluded.isEmpty ? nil : "\(excluded.count) muted",
            footer: "Tip: in System Settings, set an app's alert style to None but keep Allow Notifications on. It still reaches the island, without a second banner."
        ) {
            SettingsRow(
                "Mute an app",
                subtitle: excluded.isEmpty ? "Every app comes through. Mute one here or from a card in the history." : nil
            ) {
                Button("Add app…") { pickApp() }
                    .controlSize(.small)
            }
            .settingsAnchor("notif.system.mute")
            ForEach(excluded, id: \.self) { bundleID in
                appRow(bundleID, action: "Unmute") {
                    settings.setSystemNotificationExcluded(false, bundleID: bundleID)
                    viewModel.syncNotificationSources()
                }
            }
        }

        let recentApps = recentSystemApps.filter { !settings.isSystemNotificationExcluded(bundleID: $0) }
        if !recentApps.isEmpty {
            SettingsSection("Recently seen") {
                ForEach(recentApps, id: \.self) { bundleID in
                    appRow(bundleID, action: "Mute") {
                        settings.setSystemNotificationExcluded(true, bundleID: bundleID)
                        viewModel.syncNotificationSources()
                    }
                }
            }
        }
    }

    private func appRow(_ bundleID: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: SettingsRowMetrics.iconSpacing) {
            Group {
                if let icon = SystemNotificationAppInfo.icon(for: bundleID) {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: "app.dashed")
                }
            }
            .frame(width: SettingsRowMetrics.iconSize, height: SettingsRowMetrics.iconSize)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(SystemNotificationAppInfo.name(for: bundleID)).font(.system(size: 13, weight: .medium))
                Text(bundleID).font(.system(size: 11)).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action, action: perform).controlSize(.small)
        }
        .padding(.horizontal, SettingsRowMetrics.horizontalPadding)
        .padding(.vertical, 8)
        .frame(minHeight: 46)
        ._trait(SettingsRowTextInset.self, SettingsRowMetrics.textInsetWithIcon)
    }

    private var contactsDetail: String {
        switch contacts.authorization {
        case .authorized: String(localized: "Show the sender's contact photo on iMessage cards.")
        case .notDetermined: String(localized: "Show the sender's contact photo on iMessage cards. Asks for Contacts access.")
        default: String(localized: "Contacts access is off for Nano. Allow it in System Settings to show sender photos.")
        }
    }

    private var accessTitle: String {
        switch store.access {
        case .ready: String(localized: "Capturing macOS notifications")
        case .needsFullDiskAccess: String(localized: "Needs Full Disk Access")
        case .unavailable: String(localized: "Notification store unavailable")
        case .idle: String(localized: "Not running")
        }
    }

    private var accessDetail: String {
        switch store.access {
        case .ready:
            String(localized: "New notifications from any app appear in the island as they arrive.")
        case .needsFullDiskAccess:
            String(localized: "Add Nano under System Settings → Privacy & Security → Full Disk Access. If Nano is already listed, turn it off and on again, then relaunch Nano.")
        case .unavailable:
            String(localized: "macOS did not expose a readable notification store. Nano keeps retrying.")
        case .idle:
            String(localized: "Turn on macOS notifications above to start.")
        }
    }

    private var accessSymbol: String {
        store.access == .ready ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
    }

    private var recentSystemApps: [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for item in viewModel.notificationCenter.recents {
            guard let content = item.systemContent, content.recordID >= 0 else { continue }
            if seen.insert(content.bundleID).inserted { ordered.append(content.bundleID) }
        }
        return Array(ordered.prefix(6))
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = String(localized: "Mute")
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let bundleID = Bundle(url: url)?.bundleIdentifier else { continue }
            settings.setSystemNotificationExcluded(true, bundleID: bundleID)
        }
        viewModel.syncNotificationSources()
    }

}

/// The sessions Nano sees right now, the ones that need you first.
private struct AgentStageArt: View {
    @ObservedObject var sessions: AgentSessionStore

    var body: some View {
        let shown = Array(sessions.sessions
            .filter(\.hasVisibleWork)
            .sorted { rank($0) < rank($1) || (rank($0) == rank($1) && $0.lastActivityAt > $1.lastActivityAt) }
            .prefix(3))
        SettingsStageWell {
            if shown.isEmpty {
                Text("No sessions right now. Start Claude Code, Codex or another agent and it shows up here.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(shown, id: \.id) { session in
                        HStack(spacing: 8) {
                            AgentLogoTile(provider: session.provider, size: 20)
                            Text(session.project?.name ?? session.projectName)
                                .font(.system(size: 12.5, weight: .medium))
                                .lineLimit(1)
                            if session.phase != .needsYou {
                                Text(session.statusWord())
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if session.phase == .needsYou {
                                SettingsStageTag(text: "Waiting for you", tint: SettingsChrome.warning)
                            } else if session.subagentsWorking > 0 {
                                SettingsStageTag(
                                    text: "\(session.subagentsWorking) subagent\(session.subagentsWorking == 1 ? "" : "s")",
                                    tint: SettingsChrome.accent
                                )
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func rank(_ session: AgentSession) -> Int {
        switch session.phase {
        case .needsYou: 0
        case .working: 1
        case .done: 2
        case .idle: 3
        }
    }
}

private struct AgentSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @State private var showsHooks = false
    @State private var installedHookCount = 0

    var body: some View {
        SettingsPage(
            title: "Agents",
            subtitle: "Which coding agents Nano watches, and how usage reads.",
            trailing: AnyView(SettingsModuleSwitch(module: .agents, settings: settings)),
            glow: SettingsStageGlow.bit(.agents),
            art: AnyView(AgentStageArt(sessions: viewModel.sessionStore)),
            facts: [
                SettingsStageFact(value: "\(AgentProviderID.supported.filter(settings.isAgentProviderEnabled).count)", label: "tracked"),
                SettingsStageFact(label: installedHookCount == 0 ? "Live hooks off" : "Live hooks on"),
            ]
        ) {
            if installedHookCount == 0, !AgentHookBridge.installationProviders(AgentHookReviewSheet.hookable).isEmpty {
                SettingsBanner(
                    title: "Live approvals are off",
                    detail: "Without hooks, Nano sees sessions but can't show approvals or questions.",
                    action: "Review…"
                ) { showsHooks = true }
            }

            SettingsSection("Display") {
                SettingsRow("Show quota as") {
                    Picker("Show quota as", selection: $settings.usageDisplayMode) {
                        ForEach(UsageDisplayMode.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                .settingsAnchor("agents.quota")
                SettingsRow(
                    "Live hooks",
                    subtitle: installedHookCount == 0
                        ? LocalizedStringResource("Not installed. Sessions are still found without them.")
                        : installedHookCount == 1
                            ? LocalizedStringResource("Installed in 1 config file")
                            : LocalizedStringResource("Installed in \(installedHookCount) config files")
                ) {
                    Button("Manage…") { showsHooks = true }
                        .controlSize(.small)
                }
                .settingsAnchor("agents.hooks")
                SettingsRow(
                    "Answer Codex approvals in Nano",
                    subtitle: "Off: Codex asks in its own window and Nano shows that it's waiting. Codex's auto-review always decides on its own."
                ) {
                    Toggle("Answer Codex approvals in Nano", isOn: $settings.answersCodexApprovals)
                        .labelsHidden()
                        .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
                }
                .settingsAnchor("agents.codexApprovals")
                SettingsToggleRow(
                    "Hold to allow risky commands",
                    subtitle: "Commands that can destroy work, like rm -rf or git reset --hard, need a press and hold to allow. Off, Allow is one click.",
                    isOn: $settings.holdToAllowDestructive
                )
                .settingsAnchor("agents.holdToAllow")
                SettingsToggleRow(
                    "Open sessions in cmux",
                    subtitle: CmuxSessionJump.isInstalled
                        ? LocalizedStringResource("Jumps to the exact cmux tab running the session. In cmux, set Settings › Automation › Socket Control to Automation so Nano can reach it.")
                        : LocalizedStringResource("cmux isn't installed."),
                    isOn: $settings.opensSessionsInCmux
                )
                .disabled(!CmuxSessionJump.isInstalled)
                .settingsAnchor("agents.cmux")
            }

            AgentAlertSettingsSections(settings: settings)

            SettingsCard {
                ClaudeLocalUsageRow(settings: settings, service: viewModel.agentService)
            }
            .settingsAnchor("agents.claudeUsage")

            SettingsSection(
                "Agents",
                trailing: "\(AgentProviderID.supported.filter(settings.isAgentProviderEnabled).count) tracked",
                footer: "Sessions shows an agent's sessions, approvals and token counts. Usage checks each plan's remaining quota after an agent finishes a turn, and about every 12 minutes otherwise. Cline, Qwen Code, Kilo Code, and Goose show while they run, but can't be answered from the island yet."
            ) {
                ForEach(AgentProviderID.supported) { provider in
                    providerRow(provider)
                }
            }
            .settingsAnchor("agents.providers")
        }
        .onAppear(perform: refreshHooks)
        .sheet(isPresented: $showsHooks, onDismiss: refreshHooks) {
            AgentHookReviewSheet(
                bridge: viewModel.hookBridge,
                settings: settings,
                agentService: viewModel.agentService
            ) { showsHooks = false }
        }
        .onAppear {
            if viewModel.requestsHookReview {
                viewModel.requestsHookReview = false
                showsHooks = true
            }
        }
        .onChange(of: viewModel.requestsHookReview) { _, requested in
            guard requested else { return }
            viewModel.requestsHookReview = false
            showsHooks = true
        }
    }

    private func providerRow(_ provider: AgentProviderID) -> some View {
        HStack(spacing: 11) {
            AgentLogoTile(provider: provider)
            Text(provider.title)
                .font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
            SettingsChipToggle(title: "Sessions", isOn: Binding(
                get: { settings.isAgentProviderEnabled(provider) },
                set: { enabled in
                    settings.setAgentProviderEnabled(enabled, provider: provider)
                    viewModel.agentService.activate(
                        providers: settings.enabledAgentProviders,
                        usage: settings.usageProviders
                    )
                    if enabled {
                        viewModel.scanTokenLedger()
                    }
                }
            ))
            .help("Show this agent's sessions, approvals and token counts.")
            SettingsChipToggle(
                title: "Usage",
                isOn: Binding(
                    get: { settings.isUsageEnabled(provider) },
                    set: { enabled in
                        settings.setUsageEnabled(enabled, provider: provider)
                        viewModel.agentService.updateUsageProviders(settings.usageProviders)
                    }
                ),
                isEnabled: provider.supportsUsage
            )
            .help(provider.supportsUsage ? String(localized: "Read remaining quota from \(provider.title)") : provider.usageUnavailableHelp)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 42)
    }

    private func refreshHooks() {
        installedHookCount = AgentHookBridge.installedHookConfigURLs().count
    }
}

/// Review sheet for Nano's agent hooks: which agents are on this Mac, the
/// exact files Nano edits for each, and what it adds. Nothing is written until
/// the user confirms, and the same sheet removes everything again.
///
/// macOS offers no uninstall hook, so the undo has to live here, next to the
/// agents it concerns, naming the files rather than describing them.
struct AgentHookReviewSheet: View {
    @ObservedObject var bridge: AgentHookBridge
    @ObservedObject var settings: NanoSettings
    @ObservedObject var agentService: AgentStatusService
    let done: () -> Void

    @State private var selected: Set<AgentProviderID> = []
    @State private var installed: Set<URL> = []
    @State private var confirmsRemoval = false
    /// The one agent a row's Remove button asked about.
    @State private var removing: AgentProviderID?

    static let hookable = Set(AgentHookBridge.hookableProviders)

    /// Files Nano creates outright, rather than adding entries to the user's own.
    private static let ownedFiles: Set<AgentProviderID> = [.grok, .opencode]

    private var providers: [AgentProviderID] {
        AgentHookBridge.installationProviders(Self.hookable)
    }

    private func files(_ provider: AgentProviderID) -> [URL] {
        AgentHookBridge.installationConfigURLs(for: [provider]).map(\.standardizedFileURL)
    }

    private func isConnected(_ provider: AgentProviderID) -> Bool {
        let urls = files(provider)
        return !urls.isEmpty && urls.allSatisfy(installed.contains)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connect agents to Nano")
                    .font(.system(size: 15, weight: .semibold))
                Text("Nano adds a small hook to each agent's settings so approvals, questions, and finished turns reach the island. Nothing else in these files changes, and shared files are backed up first.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if providers.isEmpty {
                SettingsCard {
                    Text("None of the agents Nano supports are installed on this Mac yet.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            } else {
                ScrollView {
                    SettingsSection {
                        ForEach(providers) { provider in
                            row(provider)
                        }
                    }
                }
                .scrollIndicators(.never)
                .frame(maxHeight: 360)
            }

            Text("Agents Nano didn't find on this Mac aren't listed. Codex may ask you to approve new hooks with /hooks before it sends events.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if !installed.isEmpty {
                    Button("Remove All…", role: .destructive) { confirmsRemoval = true }
                }
                Spacer()
                Button(selected.isEmpty ? String(localized: "Done") : String(localized: "Not Now"), action: done)
                    .keyboardShortcut(.cancelAction)
                Button(connectTitle) {
                    bridge.installHooks(for: selected)
                    for provider in selected {
                        settings.setAgentProviderEnabled(true, provider: provider)
                    }
                    agentService.activate(providers: settings.enabledAgentProviders, usage: settings.usageProviders)
                    refresh()
                    selected = []
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(selected.isEmpty || !settings.isEnabled(.agents))
            }
        }
        .padding(20)
        .frame(width: 600)
        .onAppear {
            refresh()
            // Suggest the agents Nano already tracks that aren't connected yet.
            selected = Set(providers.filter { settings.isAgentProviderEnabled($0) && !isConnected($0) })
        }
        .confirmationDialog(
            installed.count == 1
                ? String(localized: "Remove Nano's hooks from 1 file?")
                : String(localized: "Remove Nano's hooks from \(installed.count) files?"),
            isPresented: $confirmsRemoval,
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                bridge.uninstallHooks()
                refresh()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nano removes only its own entries and plugins. Running agents may need restarting. Sessions are still found without hooks.")
        }
        .confirmationDialog(
            "Disconnect \(removing?.title ?? "")?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove", role: .destructive) {
                if let removing { bridge.uninstallHooks(for: [removing]) }
                refresh()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nano removes only its own hook for \(removing?.title ?? String(localized: "this agent")). A running session may need restarting. It's still found without the hook.")
        }
    }

    private var connectTitle: String {
        selected.count == 1 ? String(localized: "Connect 1 Agent") : String(localized: "Connect \(selected.count) Agents")
    }

    private func row(_ provider: AgentProviderID) -> some View {
        let connected = isConnected(provider)
        return HStack(alignment: .top, spacing: 11) {
            if connected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .frame(width: 16)
                    .padding(.top, 4)
            } else {
                Toggle(provider.title, isOn: Binding(
                    get: { selected.contains(provider) },
                    set: { on in
                        if on { selected.insert(provider) } else { selected.remove(provider) }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .padding(.top, 4)
            }
            AgentBrandMark(provider: provider, size: 18)
                .frame(width: 26, height: 26)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(provider.title).font(.system(size: 13, weight: .medium))
                    if connected {
                        Text("Connected")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.green)
                    }
                }
                ForEach(files(provider), id: \.self) { url in
                    Text(Self.display(url))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Label(
                    Self.ownedFiles.contains(provider)
                        ? String(localized: "A new file that belongs to Nano")
                        : String(localized: "Adds Nano's hooks next to yours. Backup: .nano-bak"),
                    systemImage: Self.ownedFiles.contains(provider) ? "doc.badge.plus" : "plus.circle"
                )
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if connected {
                Button("Remove") { removing = provider }
                    .controlSize(.small)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func refresh() {
        installed = Set(AgentHookBridge.installedHookConfigURLs().map(\.standardizedFileURL))
    }

    /// Shown relative to home: the absolute path is mostly the user's own name
    /// repeated, and `~/.claude/settings.json` is the form they would recognise.
    static func display(_ url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return url.path.hasPrefix(home)
            ? "~" + url.path.dropFirst(home.count)
            : url.path
    }
}

/// Tips are optional and unlock nothing; the page says so first.
struct SupportSettingsPane: View {
    var body: some View {
        SettingsPage(
            title: "Support & projects",
            subtitle: "Nano is free and open source, with no paywall, trial or account. A one-time tip on Ko-fi keeps it going, and Nano works the same either way.",
            trailing: AnyView(
                Link(destination: NanoLinks.tip) {
                    Label("Support on Ko-fi", systemImage: "cup.and.saucer.fill")
                }
                .buttonStyle(.nano(.primary))
                .help("Opens ko-fi.com/valenxi in your browser")
                .settingsAnchor("support.tip")
            ),
            glow: SettingsStageGlow.support
        ) {
            SettingsSection(verbatim: String(localized: "More apps I make"), trailing: NanoSettingsView.creatorHandle) {
                HStack(alignment: .top, spacing: 12) {
                    ProjectCard(
                        title: "Quill for Windows",
                        detail: "Nano's dictation as its own Windows app. Free and open source.",
                        platform: "Windows",
                        symbol: "waveform",
                        glow: SettingsStageGlow.bit(.voiceDictation),
                        action: ("View on GitHub", URL(string: "https://github.com/valenxi0/Quill")!)
                    )
                    ProjectCard(
                        title: "Screenie",
                        detail: "Screenshots and screen recordings for Windows.",
                        platform: "Windows",
                        tag: "Beta, looking for testers",
                        symbol: "camera.viewfinder",
                        glow: SettingsStageGlow.support,
                        action: NanoSettingsView.creatorURL.map { ("DM \(NanoSettingsView.creatorHandle) on X", $0) }
                    )
                }
                .padding(12)
            }
            .settingsAnchor("support.projects")

            SettingsSection("Other ways to help", footer: "Both are free.") {
                SettingsRow("Star Nano on GitHub", symbol: "star", subtitle: "Helps other people find it") {
                    Button("Open…") { NSWorkspace.shared.open(NanoLinks.sourceCode) }
                        .controlSize(.small)
                }
                if let creator = NanoSettingsView.creatorURL {
                    SettingsRow("Follow \(NanoSettingsView.creatorHandle)", symbol: "at", subtitle: "Updates and what I'm working on") {
                        Button("Open…") { NSWorkspace.shared.open(creator) }
                            .controlSize(.small)
                    }
                }
            }
        }
    }
}

/// Another app of mine: its art over its colours, where it runs, and one way in.
private struct ProjectCard: View {
    let title: String
    let detail: String
    let platform: String
    var tag: String?
    let symbol: String
    let glow: [Color]
    let action: (title: String, url: URL)?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                SettingsGlow(colors: glow).opacity(0.45)
                Rectangle().fill(.ultraThinMaterial).opacity(0.6)
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.8))
                    .accessibilityHidden(true)
            }
            .frame(height: 72)
            .frame(maxWidth: .infinity)
            .clipped()

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(platform)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                if let tag {
                    SettingsStageTag(text: tag, tint: SettingsChrome.warning)
                }
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if let action {
                    Link(destination: action.url) { Text(action.title) }
                        .buttonStyle(.nano(.quiet))
                }
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(0.04), in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.08), lineWidth: 0.5) }
    }
}

private struct PrivacySettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var updates: NanoUpdateChecker
    let open: (SettingsDestination) -> Void

    private static let promises = [
        "No account, no analytics, no ads",
        "Agents, cues, and dictation stay on this Mac",
        "Usage checks go straight to each provider",
        "Weather sends only your saved location",
    ]

    var body: some View {
        SettingsPage(
            glow: SettingsStageGlow.privacy,
            art: AnyView(stage)
        ) {
            SettingsSection("Updates") {
                SettingsToggleRow(
                    "Check for updates automatically",
                    subtitle: "Once a day Nano asks GitHub for the latest release. Nothing about you is sent.",
                    isOn: $settings.checksForUpdates
                )
                .settingsAnchor("updates.automatic")
                if showsStatusRow {
                    UpdateStatusRow(checker: updates)
                }
                SettingsRow("What's new", subtitle: "The changelog for every release") {
                    Button("Open…") { NSWorkspace.shared.open(NanoLinks.changelog) }
                        .controlSize(.small)
                }
            }
            .onChange(of: settings.checksForUpdates) { _, isOn in
                if isOn { updates.checkIfDue() }
            }

            SettingsSection("Feedback", footer: "Opens a GitHub issue in your browser, with your Nano and macOS versions filled in.") {
                SettingsRow("Report a bug", symbol: "ant.fill") {
                    Button("Report…") { NSWorkspace.shared.open(NanoLinks.reportBug) }
                        .controlSize(.small)
                }
                .settingsAnchor("feedback.bug")
                SettingsRow("Request a feature", symbol: "lightbulb.fill") {
                    Button("Request…") { NSWorkspace.shared.open(NanoLinks.requestFeature) }
                        .controlSize(.small)
                }
            }

            SettingsSection("Related") {
                relatedRow("Permissions", symbol: "hand.raised.fill", subtitle: "Calendar, camera, microphone, and the rest", page: .permissions)
                if settings.isEnabled(.agents) {
                    relatedRow("Agent hooks", symbol: "terminal.fill", subtitle: "Review or remove the files Nano edits", page: .agents)
                }
            }
        }
    }

    /// The stage carries the version and check, so the row shows only when
    /// there's more to say: an update to download, or a failure.
    private var showsStatusRow: Bool {
        switch updates.status {
        case .available, .failed: true
        default: false
        }
    }

    private var stage: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                FilledNanoMark().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nano")
                        .font(.system(size: 20, weight: .semibold))
                        .accessibilityLabel("Nano & Privacy")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("settings.page.title")
                        .testProbe("settings.page.title.Nano & Privacy")
                    HStack(spacing: 0) {
                        Text("Version \(NanoAppInfo.version) (\(NanoAppInfo.build)). ")
                        if let url = NanoSettingsView.creatorURL {
                            Text("Made by ")
                            Link(NanoSettingsView.creatorHandle, destination: url).underline()
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
                Spacer(minLength: 12)
                statusBadge
                Button(updates.available == nil ? "Check now" : "Download") {
                    if updates.available == nil { updates.checkNow() } else { updates.download() }
                }
                .buttonStyle(.nano(updates.available == nil ? .quiet : .primary))
                .disabled(updates.status == .checking)
                .settingsAnchor("updates.check")
            }
            .settingsAnchor("privacy.about")

            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                ForEach(Self.promises, id: \.self) { promise in
                    Label {
                        Text(promise).font(.system(size: 12))
                    } icon: {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(SettingsChrome.success)
                    }
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("What Nano stores, and what it never sends")
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        let (text, tint): (String?, Color) = switch updates.status {
        case .current: ("Up to date", SettingsChrome.success)
        case .checking: ("Checking…", .secondary)
        case .available(let update): ("\(update.version) is out", SettingsChrome.accent)
        case .failed: ("Couldn't check", SettingsChrome.warning)
        case .idle, .noReleases: (nil, .secondary)
        }
        if let text {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(text).font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(tint.opacity(0.14), in: Capsule())
        }
    }

    private func relatedRow(_ title: LocalizedStringResource, symbol: String, subtitle: LocalizedStringResource, page: SettingsDestination) -> some View {
        RelatedRow(title: String(localized: title), symbol: symbol, subtitle: String(localized: subtitle)) { open(page) }
    }
}

/// A row that opens another page: a chevron, and a faint fill on hover.
private struct RelatedRow: View {
    let title: String
    let symbol: String
    let subtitle: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            SettingsRow(verbatim: title, symbol: symbol, subtitle: subtitle) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .background(Color.primary.opacity(hovered ? 0.05 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel("Open \(title)")
    }
}

/// The Nano mark, white in both themes, with a black backing so its eyes
/// and notch read filled on any glass.
struct FilledNanoMark: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.21, style: .continuous)
                    .fill(Color.black)
                    .padding(side * 0.05)
                NanoMark(color: .white)
                    .shadow(color: .black.opacity(colorScheme == .light ? 0.45 : 0), radius: 0.5)
                    .shadow(color: .black.opacity(colorScheme == .light ? 0.16 : 0), radius: 5, y: 2)
            }
            .frame(width: side, height: side)
        }
        .accessibilityHidden(true)
    }
}

/// Open at login, read live from the system's Login Items.
private struct LoginItemRow: View {
    @ObservedObject var loginItem: NanoLoginItem

    var body: some View {
        SettingsRow(
            "Open at login",
            subtitle: "\(subtitle)",
            subtitleIsWarning: loginItem.needsApproval || loginItem.errorMessage != nil
        ) {
            if loginItem.needsApproval {
                Button("Login Items…", action: loginItem.openLoginItemsSettings)
                    .controlSize(.small)
            }
            Toggle("Open at login", isOn: Binding(
                get: { loginItem.isEnabled || loginItem.needsApproval },
                set: { loginItem.setEnabled($0) }
            ))
            .labelsHidden()
            .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
        }
        .onAppear(perform: loginItem.refresh)
        // Login Items can change in System Settings while this page is open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
    }

    private var subtitle: String {
        if let error = loginItem.errorMessage { return error }
        if loginItem.needsApproval { return String(localized: "Blocked in System Settings → General → Login Items. Allow Nano there.") }
        return loginItem.isEnabled ? String(localized: "Nano starts when you log in.") : String(localized: "You open Nano yourself after each restart.")
    }
}

/// Beside Nano & Privacy while an update is waiting. Blue, so it doesn't
/// read as a problem the way the orange permissions count does.
private struct UpdateWaitingDot: View {
    @ObservedObject var checker: NanoUpdateChecker

    var body: some View {
        if let update = checker.available {
            Circle()
                .fill(SettingsChrome.accent)
                .frame(width: 8, height: 8)
                .help("Nano \(update.version) is available")
        }
    }
}

private struct UpdateAvailableBanner: View {
    @ObservedObject var checker: NanoUpdateChecker

    var body: some View {
        if let update = checker.available {
            SettingsBanner(
                title: "Nano \(update.version) is available",
                detail: "You have \(NanoAppInfo.version). The download opens in your browser.",
                action: "Download",
                perform: checker.download
            )
        }
    }
}

private struct UpdateStatusRow: View {
    @ObservedObject var checker: NanoUpdateChecker

    var body: some View {
        SettingsRow(verbatim: title, subtitle: subtitle, subtitleIsWarning: isFailure) {
            if checker.available != nil {
                Button("Read more", action: checker.openChangelog)
                    .controlSize(.small)
                Button("Download", action: checker.download)
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Check Now", action: checker.checkNow)
                    .controlSize(.small)
                    .disabled(checker.status == .checking)
            }
        }
    }

    private var isFailure: Bool {
        if case .failed = checker.status { return true }
        return false
    }

    private var title: String {
        switch checker.status {
        case .idle: "Nano \(NanoAppInfo.version)"
        case .checking: String(localized: "Checking for updates…")
        case .current: String(localized: "Nano \(NanoAppInfo.version) is up to date")
        case .noReleases: String(localized: "No updates published yet")
        case let .available(update): String(localized: "Nano \(update.version) is available")
        case .failed: String(localized: "Couldn't check for updates")
        }
    }

    private var subtitle: String? {
        switch checker.status {
        case let .failed(message): message
        case let .available(update): [String(localized: "You have \(NanoAppInfo.version)"), update.summary.map { String(localized: "What's new: \($0)") }]
            .compactMap { $0 }.joined(separator: " · ")
        case let .current(date), let .noReleases(date): String(localized: "Checked \(Self.relative(date))")
        case .idle, .checking: checker.lastCheckedAt.map { String(localized: "Last checked \(Self.relative($0))") }
        }
    }

    private static func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return date.timeIntervalSinceNow > -60 ? String(localized: "just now") : formatter.localizedString(for: date, relativeTo: .now)
    }
}

/// HeroUI-style switch: capsule track, white thumb, spring travel.
struct HeroSwitchToggleStyle: ToggleStyle {
    var showsLabel: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            if showsLabel {
                configuration.label
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(thumbAnimation) {
                            configuration.isOn.toggle()
                        }
                    }
                    // The switch below carries this label for VoiceOver.
                    .accessibilityHidden(true)
                Spacer(minLength: 8)
            }
            Button {
                withAnimation(thumbAnimation) {
                    configuration.isOn.toggle()
                }
            } label: {
                HeroSwitchTrack(isOn: configuration.isOn)
            }
            .buttonStyle(.plain)
            // A real switch for VoiceOver, named by the toggle's own label
            // (the row title), even where the label is not drawn.
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) {
                    configuration.label
                }
                .toggleStyle(.switch)
            }
        }
    }

    private var thumbAnimation: Animation? {
        reduceMotion ? nil : .interpolatingSpring(stiffness: 380, damping: 28)
    }
}

/// A view of its own so it reads `isEnabled` where the row disables it; a
/// disabled switch that is on goes grey instead of keeping the accent.
private struct HeroSwitchTrack: View {
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Capsule()
            .fill(isOn && isEnabled ? SettingsChrome.accent : Color.primary.opacity(isOn ? 0.3 : 0.18))
            .frame(width: 34, height: 20)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                    .padding(2)
            }
            .opacity(isEnabled ? 1 : 0.5)
    }
}

private struct ClaudeLocalUsageRow: View {
    private enum Choice {
        case local
        case none
    }

    @ObservedObject var settings: NanoSettings
    @ObservedObject var service: AgentStatusService
    @State private var confirmingStatusInstallation = false
    @State private var choice: Choice = .none
    @State private var errorMessage: String?

    private var bridge: ClaudeStatusBridge {
        ClaudeStatusBridge(settingsURL: settings.claudeSettingsURL)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Claude usage")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Shows your 5-hour and weekly limits. Nano reads them from Claude Code's status line, or signs in with your Claude Code credentials and asks Anthropic. It stores only the percentages and reset times.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Toggle("Claude usage", isOn: Binding(
                    get: { choice == .local },
                    set: { on in
                        if on { confirmingStatusInstallation = true }
                        else { apply(.none) }
                    }
                ))
                .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if choice == .local {
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    Text(bridge.status().cachedAt.map { ClaudeLocalUsageCache.ageLabel(since: $0) }
                        ?? String(localized: "Waiting for the next Claude Code response"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            DisclosureGroup("Advanced") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Claude configuration folder")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(ClaudeStatusBridge.defaultConfigDirectory.path, text: $settings.claudeConfigDirectoryPath)
                        .textFieldStyle(.roundedBorder)
                        .disabled(choice == .local)
                    Text(choice == .local
                        ? String(localized: "Turn Claude usage off before changing the folder.")
                        : String(localized: "Leave empty to use Claude Code's default, or CLAUDE_CONFIG_DIR when it's set."))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("A project's own Claude settings can replace this status line.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
            .font(.caption)
        }
        .onAppear(perform: refreshStatus)
        .confirmationDialog("Install Claude usage status line?", isPresented: $confirmingStatusInstallation, titleVisibility: .visible) {
            Button("Install Status Line") { apply(.local) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nano adds a status line to \(bridge.settingsURL.path). If you already have one, it keeps running. Turn Claude usage off to remove Nano's.")
        }
    }

    private func apply(_ newChoice: Choice) {
        let bridge = bridge
        do {
            switch newChoice {
            case .local:
                try bridge.install()
                settings.setUsageEnabled(true, provider: .claude)
            case .none:
                try bridge.uninstall()
                settings.setUsageEnabled(false, provider: .claude)
            }
            choice = newChoice
            errorMessage = nil
            service.updateUsageProviders(settings.usageProviders)
        } catch {
            errorMessage = error.localizedDescription
            refreshStatus()
        }
    }

    private func refreshStatus() {
        let bridge = bridge
        let status = bridge.status()
        choice = status.isInstalled ? .local : .none
    }
}


/// Shows whether the call watcher is attached and the last banner it saw.
private struct CallWatcherDiagnosticsRow: View {
    @ObservedObject var watcher: IncomingCallWatcher

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(watcher.isAttached ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(watcher.isAttached ? String(localized: "Watching Notification Center") : String(localized: "Waiting for Accessibility"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            if let last = watcher.lastSeen {
                Text("Last call: \(last.banner.caller) · \(last.banner.kind.label) · \(last.at.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("No call banner seen yet")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

private struct AppLanguageRow: View {
    @State private var choice = AppLanguage.current()

    private var resolved: AppLanguage {
        if choice != .system { return choice }
        let global = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[AppLanguage.defaultsKey] as? [String]
        let match = Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: global ?? []).first
        return AppLanguage.choice(for: match ?? "en")
    }

    private var needsRelaunch: Bool { resolved != AppLanguage.running }

    var body: some View {
        SettingsRow(
            "Interface language",
            subtitle: needsRelaunch
                ? LocalizedStringResource("Restart Nano to switch the language.")
                : LocalizedStringResource("System follows the macOS language.")
        ) {
            HStack(spacing: 8) {
                if needsRelaunch {
                    Button("Restart Nano") { AppLanguage.relaunch() }
                }
                Picker("Interface language", selection: $choice) {
                    ForEach(AppLanguage.allCases) { Text(verbatim: $0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .onChange(of: choice) { _, newValue in newValue.store() }
    }
}
