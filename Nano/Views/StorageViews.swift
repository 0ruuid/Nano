import AppKit
import SwiftUI

/// The startup disk, the caches that could go, and the agent that clears
/// them. Nano only measures and reveals; the agent asks before it removes.
struct StorageModuleView: View {
    @ObservedObject var store: StorageStore
    @ObservedObject var scan: StorageAgentScan
    @ObservedObject var viewModel: IslandViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lookingPulse = false
    /// The row whose trash button was pressed once and waits for a second press.
    @State private var confirmingTrash: String?

    static let rowHeight: CGFloat = 44
    static let visibleRows = 4
    private static let barHeight: CGFloat = 16
    private static let legendHeight: CGFloat = 14
    private static let usageHeight: CGFloat = barHeight + 8 + legendHeight + 6 + 28
    private static let footerHeight: CGFloat = 28
    private static let spacing: CGFloat = 12
    /// 15pt module padding, the 30pt header and its 11pt gap, then this view.
    static var size: CGSize {
        CGSize(
            width: 640,
            height: 15 + 30 + 11 + usageHeight + spacing + CGFloat(visibleRows) * rowHeight + spacing + footerHeight + 15
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            usage
            suggestions
                .frame(height: CGFloat(Self.visibleRows) * Self.rowHeight)
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var usage: some View {
        VStack(alignment: .leading, spacing: 0) {
            StorageDotBar(disk: store.disk, categories: store.categories)
                .frame(height: Self.barHeight)
                .animation(.easeOut(duration: 0.35), value: store.categories)
            legend
                .frame(height: Self.legendHeight)
                .padding(.top, 8)
            HStack(spacing: 8) {
                if scan.isScanning {
                    ProgressView().controlSize(.mini)
                    if scan.foundCount == 0 {
                        Text("\(agentTitle) is looking through your Mac")
                    } else {
                        Text("\(agentTitle) found \(scan.foundCount) so far · \(Self.bytes(store.agentFindingBytes))")
                    }
                } else if store.isScanning {
                    ProgressView().controlSize(.mini)
                    Text("Measuring the disk…")
                } else if scan.phase == .finished, scan.foundCount > 0 {
                    Text("\(agentTitle) found \(scan.foundCount) more. \(Self.bytes(store.suggestedBytes)) you can clear in all.")
                } else if store.suggestions.isEmpty {
                    Text("Nothing big to clear. Anything under 50 MB is left out.")
                } else {
                    Text("Suggested: \(Self.bytes(store.suggestedBytes)) that rebuilds or downloads again")
                }
                Spacer(minLength: 0)
                Button("Rescan") { store.rescan() }
                    .islandButton(.ghost)
                    .disabled(store.isScanning || scan.isScanning)
                if !store.isScanning, !scan.isScanning, trashable.count > 1 {
                    trashAllButton
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.6))
            .frame(height: 28)
            .padding(.top, 6)
        }
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            legendRow(sizes: true)
            legendRow(sizes: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.system(size: 11, weight: .medium))
    }

    private func legendRow(sizes: Bool) -> some View {
        HStack(spacing: 10) {
            ForEach(StorageCategory.allCases, id: \.self) { category in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(category.tint)
                        .frame(width: 7, height: 7)
                    Text(category.title)
                        .foregroundStyle(.white.opacity(0.75))
                    if sizes, let bytes = store.categories[category] {
                        Text(Self.shortBytes(bytes))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                            .monospacedDigit()
                    }
                }
                .fixedSize()
            }
        }
    }

    private var suggestions: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(Array(shownSuggestions.enumerated()), id: \.element.id) { index, suggestion in
                    if index > 0 {
                        Rectangle().fill(.white.opacity(0.07)).frame(height: 1)
                    }
                    row(suggestion)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if scan.isScanning {
                    if !shownSuggestions.isEmpty {
                        Rectangle().fill(.white.opacity(0.07)).frame(height: 1)
                    }
                    lookingRow
                }
            }
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: shownSuggestions.map(\.id))
        }
        .overlay {
            if shownSuggestions.isEmpty, !scan.isScanning {
                Text(store.isScanning ? "Looking for caches and old projects…" : "Nothing to suggest right now.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .scrollIndicators(.never)
        .scrollDisabled(shownSuggestions.count + (scan.isScanning ? 1 : 0) <= Self.visibleRows)
        .padding(.horizontal, 12)
        // Solid enough to read on the hybrid appearance, like the update
        // card's changes box.
        .background(Color(white: 0.09).opacity(0.94), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 0.5)
        }
    }

    private func row(_ suggestion: StorageSuggestion) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(suggestion.name)
                        .font(.system(size: 13, weight: .semibold))
                    if let agent = suggestion.foundBy {
                        Text(verbatim: agent)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.horizontal, 5)
                            .frame(height: 15)
                            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .help("Found by \(agent)")
                    }
                }
                Text(suggestion.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Text(Self.bytes(suggestion.bytes))
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
            // Docker's cache lives in its own disk image; only Docker clears it.
            if !suggestion.urls.isEmpty {
                Button { store.reveal(suggestion) } label: {
                    Image(systemName: "magnifyingglass")
                }
                .islandButton(.quiet)
                .help("Show in Finder")
                .accessibilityLabel("Show \(suggestion.name) in Finder")
                if suggestion.canTrash { trashButton(suggestion) }
            }
        }
        .frame(height: Self.rowHeight - 1)
    }

    /// Press once to arm, again within three seconds to move it to the Trash.
    private func trashButton(_ suggestion: StorageSuggestion) -> some View {
        let armed = confirmingTrash == suggestion.id
        return Button {
            if armed {
                confirmingTrash = nil
                withAnimation(.easeOut(duration: 0.2)) { store.trash(suggestion) }
            } else {
                confirmingTrash = suggestion.id
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    if confirmingTrash == suggestion.id { confirmingTrash = nil }
                }
            }
        } label: {
            if armed {
                Text("Move to Trash")
            } else {
                Image(systemName: "trash")
            }
        }
        .islandButton(armed ? .danger : .quiet)
        .help(armed ? "Click again to move it to the Trash" : "Move to the Trash. You can put it back from there.")
        .accessibilityLabel(armed ? "Confirm moving \(suggestion.name) to the Trash" : "Move \(suggestion.name) to the Trash")
    }

    private var trashable: [StorageSuggestion] {
        store.suggestions.filter(\.canTrash)
    }

    private static let allID = "storage.trashAll"

    /// Every suggestion at once, armed and confirmed like a row's button.
    private var trashAllButton: some View {
        let armed = confirmingTrash == Self.allID
        let items = trashable
        return Button {
            if armed {
                confirmingTrash = nil
                withAnimation(.easeOut(duration: 0.2)) { items.forEach(store.trash) }
            } else {
                confirmingTrash = Self.allID
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    if confirmingTrash == Self.allID { confirmingTrash = nil }
                }
            }
        } label: {
            if armed {
                Text("Move \(items.count) to Trash")
            } else {
                Label("Trash all", systemImage: "trash")
            }
        }
        .islandButton(armed ? .danger : .ghost)
        .help(armed
            ? "Click again to move all \(items.count) to the Trash"
            : "Move every suggestion with a trash button, \(Self.bytes(items.reduce(0) { $0 + $1.bytes })), to the Trash. You can put them back from there.")
        .accessibilityLabel(armed ? "Confirm moving all \(items.count) suggestions to the Trash" : "Move all suggestions to the Trash")
    }

    private var footer: some View {
        let agent = viewModel.storageCleanupAgent
        return HStack(spacing: 10) {
            Group {
                if let error = viewModel.storageSkillError {
                    Text(error).foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                } else if case let .failed(message) = scan.phase {
                    Text(message).foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                } else if scan.isScanning {
                    Text("\(agentTitle) only reads. Nothing is removed until you press trash.")
                } else if agent == nil {
                    Text("Install an agent Nano supports, like Claude Code or Codex, to clean up with it.")
                } else {
                    Text(cleanupNote(agent))
                }
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.white.opacity(0.5))
            .lineLimit(1)
            Spacer(minLength: 0)
            if scan.isScanning {
                Button("Stop") { scan.stop() }
                    .islandButton(.secondary)
            } else if let agent {
                Button {
                    viewModel.startStorageCleanup()
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.storageSkillInstalling {
                            ProgressView().controlSize(.mini)
                        }
                        Text(scan.phase == .finished && scan.agent == agent
                             ? "Scan again with \(agent.title)" : "Clean up with \(agent.title)")
                    }
                }
                .islandButton(.primary)
                .disabled(viewModel.storageSkillInstalling)
            }
        }
        .frame(height: Self.footerHeight)
    }

    private func cleanupNote(_ agent: StorageCleanupAgent?) -> String {
        let reads = agent.map(StorageAgentScan.supports) == true
        guard let agent, let model = viewModel.settings.storageCleanupModel(for: agent) else {
            return reads ? "Your agent only reads. You choose what goes." : "Your agent asks before it removes anything."
        }
        let title = agent.models.first { $0.id == model }?.title ?? model
        return reads ? "Runs on \(title) and only reads. You choose what goes." : "Runs on \(title) and asks before it removes anything."
    }

    private var agentTitle: String {
        (scan.agent ?? viewModel.storageCleanupAgent)?.title ?? String(localized: "The agent")
    }

    /// While the agent scans, the list is its finds; the quick scan's rows
    /// come back with them when it's done.
    private var shownSuggestions: [StorageSuggestion] {
        scan.isScanning ? store.suggestions.filter { $0.foundBy != nil } : store.suggestions
    }

    /// Where the agent is looking, under a placeholder for the next find.
    private var lookingRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 3).frame(width: 150, height: 9)
                RoundedRectangle(cornerRadius: 3).frame(width: 230, height: 7)
            }
            .foregroundStyle(.white.opacity(lookingPulse ? 0.14 : 0.06))
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            if let looking = scan.looking {
                Text("Looking in \(looking)")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(height: Self.rowHeight - 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { lookingPulse = true }
        }
        .onDisappear { lookingPulse = false }
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    /// "137 GB", "4.1 GB": short enough for six in the legend.
    static func shortBytes(_ count: Int64) -> String {
        var value = Double(count)
        var unit = 0
        let units = ["bytes", "KB", "MB", "GB", "TB"]
        while value >= 1000, unit < units.count - 1 {
            value /= 1000
            unit += 1
        }
        let number = value >= 10 || unit == 0 ? String(format: "%.0f", value) : String(format: "%.1f", value)
        return "\(number) \(units[unit])"
    }
}

extension StorageCategory {
    var tint: Color {
        switch self {
        case .apps: Color(red: 0.31, green: 0.49, blue: 1)
        case .developer: Color(red: 0.18, green: 0.75, blue: 0.44)
        case .media: Color(red: 1, green: 0.30, blue: 0.43)
        case .documents: Color(red: 1, green: 0.69, blue: 0.18)
        case .caches: Color(red: 0.63, green: 0.40, blue: 1)
        case .system: .white.opacity(0.85)
        }
    }
}

/// The disk as a strip of dots, each category in its colour and free space
/// left dim. Used space nobody has measured yet shows grey while scanning.
struct StorageDotBar: View {
    let disk: StorageDisk?
    let categories: [StorageCategory: Int64]
    /// Light glass: free space and System draw in dark ink instead of white.
    var onLight = false

    private var ink: Color { onLight ? .black : .white }

    private static let pitch: CGFloat = 3
    private static let dot: CGFloat = 1.8

    var body: some View {
        Canvas { context, size in
            guard let disk, disk.total > 0 else { return }
            let scale = size.width / CGFloat(disk.total)
            var spans: [(Color, CGFloat)] = []
            var counted: Int64 = 0
            for category in StorageCategory.allCases {
                guard let bytes = categories[category], bytes > 0 else { continue }
                spans.append((category == .system ? ink.opacity(0.85) : category.tint, CGFloat(bytes) * scale))
                counted += bytes
            }
            if categories[.system] == nil, disk.used > counted {
                spans.append((ink.opacity(0.28), CGFloat(disk.used - counted) * scale))
            }
            var x: CGFloat = 0
            var bounds: [(Color, ClosedRange<CGFloat>)] = []
            for (color, width) in spans {
                bounds.append((color, x...(x + width)))
                x += width
            }
            let rows = Int(size.height / Self.pitch)
            let columns = Int(size.width / Self.pitch)
            let top = (size.height - CGFloat(rows) * Self.pitch) / 2
            for column in 0..<columns {
                let centerX = (CGFloat(column) + 0.5) * Self.pitch
                let color = bounds.first { $0.1.contains(centerX) }?.0 ?? ink.opacity(onLight ? 0.13 : 0.1)
                var path = Path()
                for row in 0..<rows {
                    let centerY = top + (CGFloat(row) + 0.5) * Self.pitch
                    path.addEllipse(in: CGRect(
                        x: centerX - Self.dot / 2, y: centerY - Self.dot / 2,
                        width: Self.dot, height: Self.dot
                    ))
                }
                context.fill(path, with: .color(color))
            }
        }
        .background(ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        StorageCategory.allCases.compactMap { category in
            categories[category].map { "\(category.title) \(StorageModuleView.bytes($0))" }
        }
        .joined(separator: ", ")
    }
}

struct StorageSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @ObservedObject var viewModel: IslandViewModel
    @ObservedObject var store: StorageStore
    let openStorage: () -> Void
    @State private var choosingCustomModel = false
    @State private var customModel = ""

    private static let agentDefault = "nano.agent-default"
    private static let custom = "nano.custom"

    var body: some View {
        let installed = StorageCleanupAgent.installed()
        let agent = viewModel.storageCleanupAgent
        SettingsPage(
            title: "Storage",
            subtitle: "See which caches fill your disk, and let an agent clean up, asking first.",
            link: NanoBit.all.first { $0.module == .storage }?.source?.credit,
            trailing: AnyView(SettingsModuleSwitch(module: .storage, settings: settings)),
            glow: SettingsStageGlow.bit(.storage),
            art: AnyView(StorageStageArt(store: store, measures: settings.isEnabled(.storage))),
            facts: StorageStageArt.facts(store)
        ) {
            SettingsSection("Storage", footer: "Nano measures and suggests. It only moves a folder to the Trash when you press its trash button, so you can put it back.") {
                SettingsRow("Open Storage", subtitle: "Measure the disk and see what could go.") {
                    Button("Open", action: openStorage)
                        .controlSize(.small)
                }
                SettingsRow("Low space alert", subtitle: "Suggests a cleanup once a day while free space is under this.") {
                    Picker("Low space alert", selection: Binding(
                        get: { settings.storageLowSpaceGB },
                        set: { settings.storageLowSpaceGB = $0; viewModel.alertIfStorageLow() }
                    )) {
                        Text("Off").tag(0)
                        ForEach([10, 20, 50, 100], id: \.self) { Text("\($0) GB").tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            SettingsSection(
                "Cleanup",
                footer: "Storage Rescue by Da7-Tech (MIT) runs the cleanup. It asks before every move or deletion, and its questions arrive as agent cards."
            ) {
                if let agent {
                    SettingsRow("Cleanup agent", subtitle: "Runs Storage Rescue when you choose Clean up.") {
                        Picker("Cleanup agent", selection: Binding(
                            get: { agent },
                            set: { settings.storageCleanupAgent = $0; choosingCustomModel = false; viewModel.syncStorageSkill() }
                        )) {
                            ForEach(installed) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    SettingsRow("Model", subtitle: "A smaller model is plenty: the cleanup mostly measures folders and asks you.") {
                        Picker("Model", selection: modelSelection(agent)) {
                            ForEach(agent.models, id: \.id) { Text($0.title).tag($0.id) }
                            Divider()
                            Text("\(agent.title)'s default").tag(Self.agentDefault)
                            Text("Custom…").tag(Self.custom)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    if modelSelection(agent).wrappedValue == Self.custom {
                        SettingsRow("Custom model", subtitle: "Passed to \(agent.executable) as \(agent.modelFlag) <model>.") {
                            TextField(agent.models.first?.id ?? "model", text: $customModel)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 200)
                                .onSubmit { saveCustomModel(agent) }
                                .onChange(of: customModel) { _, _ in saveCustomModel(agent) }
                        }
                    }
                    skillRow(agent)
                } else {
                    SettingsRow(
                        "No cleanup agent",
                        symbol: "exclamationmark.triangle",
                        subtitle: "Install an agent Nano supports, like Claude Code or Codex, to clean up with it.",
                        subtitleIsWarning: true
                    )
                }
            }
        }
    }

    private func modelSelection(_ agent: StorageCleanupAgent) -> Binding<String> {
        Binding(
            get: {
                if choosingCustomModel { return Self.custom }
                guard let model = settings.storageCleanupModel(for: agent) else { return Self.agentDefault }
                return agent.models.contains { $0.id == model } ? model : Self.custom
            },
            set: { value in
                switch value {
                case Self.custom:
                    customModel = settings.storageCleanupModel(for: agent) ?? ""
                    choosingCustomModel = true
                case Self.agentDefault:
                    choosingCustomModel = false
                    settings.storageCleanupModels[agent.rawValue] = ""
                default:
                    choosingCustomModel = false
                    settings.storageCleanupModels[agent.rawValue] = value
                }
            }
        )
    }

    private func saveCustomModel(_ agent: StorageCleanupAgent) {
        let model = customModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { return }
        settings.storageCleanupModels[agent.rawValue] = model
    }

    @ViewBuilder
    private func skillRow(_ agent: StorageCleanupAgent) -> some View {
        let folder = StorageRescueSkill.folder(for: agent)
        if viewModel.storageSkillInstalling {
            SettingsRow("Skill", subtitle: "Downloading Storage Rescue…")
        } else if StorageRescueSkill.isInstalled(for: agent) {
            SettingsRow("Skill", subtitle: "Installed in \((folder.path as NSString).abbreviatingWithTildeInPath)") {
                Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .controlSize(.small)
            }
        } else {
            SettingsRow(
                verbatim: String(localized: "Skill"),
                subtitle: viewModel.storageSkillError ?? String(localized: "Installed when you turn Storage on."),
                subtitleIsWarning: viewModel.storageSkillError != nil
            ) {
                if settings.isEnabled(.storage) {
                    Button("Install") { viewModel.syncStorageSkill() }
                        .controlSize(.small)
                }
            }
        }
    }
}

/// The disk as dots, in its own well so the header's glow can't wash it out.
struct StorageStageArt: View {
    @ObservedObject var store: StorageStore
    /// Off, the art shows the last measurement and never starts a scan.
    var measures = true
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Group {
            if store.disk == nil {
                Text(store.isScanning ? "Measuring the disk…" : "Open Storage to measure the disk.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .padding(.horizontal, 12)
            } else {
                StorageDotBar(disk: store.disk, categories: store.categories, onLight: colorScheme == .light)
                    .frame(height: 30)
                    .padding(.horizontal, 10)
            }
        }
        .padding(.vertical, 6)
        .background(colorScheme == .dark ? Color.black.opacity(0.5) : Color.white.opacity(0.78), in: shape)
        .overlay { shape.strokeBorder(Color.black.opacity(colorScheme == .dark ? 0.4 : 0.08), lineWidth: 1).blur(radius: 1).clipShape(shape) }
        .onAppear { if measures { store.refreshIfStale() } }
    }

    @MainActor
    static func facts(_ store: StorageStore) -> [SettingsStageFact] {
        guard let disk = store.disk else { return [] }
        let format = { (bytes: Int64) in ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        var facts = [SettingsStageFact(value: format(disk.free), label: "free of \(format(disk.total))")]
        if let scanned = store.scannedAt {
            facts.append(.init(label: "Measured \(scanned.formatted(.relative(presentation: .named)))"))
        }
        return facts
    }
}
