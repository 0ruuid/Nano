import AppKit
import SwiftUI

private enum MonitorColor {
    static let cpu = Color(red: 0.41, green: 0.61, blue: 1)
    static let memory = Color(red: 0.65, green: 0.49, blue: 0.98)
    static let disk = Color(red: 0.32, green: 0.75, blue: 0.56)
    static let external = Color(red: 0.93, green: 0.66, blue: 0.35)
    static let download = Color(red: 0.29, green: 0.77, blue: 0.84)
    static let upload = Color(red: 0.57, green: 0.66, blue: 1)
}

private extension View {
    @MainActor func samplesSystem(_ store: SystemMonitorStore, id: UUID) -> some View {
        onAppear { store.appear(id) }.onDisappear { store.disappear(id) }
    }
}

/// Read-only overview shared by the island and the settings pane.
struct SystemMonitorOverview: View {
    @ObservedObject var store: SystemMonitorStore
    var onIsland = true
    @State private var watcher = UUID()
    @State private var detail: MonitorPanel?

    private var secondary: Color { onIsland ? .white.opacity(0.58) : .secondary }
    private var track: Color { (onIsland ? Color.white : .primary).opacity(0.09) }

    var body: some View {
        Group {
            if let detail {
                MonitorProcessList(panel: detail, onIsland: onIsland) { self.detail = nil }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(store.rows, id: \.self) { row in
                            HStack(alignment: .top, spacing: 8) {
                                ForEach(row) { panel in card(panel) }
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .samplesSystem(store, id: watcher)
    }

    @ViewBuilder
    private func card(_ panel: MonitorPanel) -> some View {
        switch panel {
        case .cpu, .memory:
            let cpu = panel == .cpu
            Button { detail = panel } label: {
                metric(panel, value: cpu ? store.sample?.cpu : store.sample?.memory?.fraction,
                       tint: cpu ? MonitorColor.cpu : MonitorColor.memory,
                       detail: cpu ? String(localized: "All cores")
                         : store.sample?.memory.map { String(localized: "Estimated: \(Self.bytes(Int64($0.used))) / \(Self.bytes(Int64($0.total)))") } ?? "—")
            }
            .buttonStyle(.nanoPress)
            .help("Show app usage")
        case .network: network
        case .storage, .external: disks(panel)
        }
    }

    private func metric(_ panel: MonitorPanel, value: Double?, tint: Color, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Label { Text(panel.title) } icon: { Image(systemName: panel.symbol) }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(secondary)
            Text(Self.percent(value))
                .font(DashboardStyle.digits(24))
                .lineLimit(1)
            MonitorMeter(fraction: value, tint: tint, track: track, style: store.style, height: 9)
            Text(detail)
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(secondary)
                .lineLimit(1)
        }
        .frame(height: store.style == .numbers ? 61 : 78, alignment: .topLeading)
        .monitorWell(track)
    }

    private var network: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Network", systemImage: "arrow.up.arrow.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(secondary)
            HStack(spacing: 8) {
                speed("Download", symbol: "arrow.down", value: store.sample?.traffic?.received, tint: MonitorColor.download)
                speed("Upload", symbol: "arrow.up", value: store.sample?.traffic?.sent, tint: MonitorColor.upload)
            }
            if store.style != .numbers {
                NetworkTrace(history: store.history, grid: track)
                    .frame(height: 25)
                    .accessibilityHidden(true)
            }
        }
        .frame(height: store.style == .numbers ? 61 : 78, alignment: .topLeading)
        .monitorWell(track)
    }

    private func speed(_ title: LocalizedStringKey, symbol: String, value: Double?, tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).foregroundStyle(tint).accessibilityHidden(true)
            Text(Self.rate(value))
                .font(DashboardStyle.digits(12))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Self.rate(value))
    }

    private func disks(_ panel: MonitorPanel) -> some View {
        let startup = panel == .storage
        let disks = store.volumes?.filter { $0.isStartup == startup }
        return VStack(alignment: .leading, spacing: 8) {
            Label { Text(panel.title) } icon: { Image(systemName: panel.symbol) }
                .font(.system(size: 12, weight: .semibold))
            if let disks {
                if disks.isEmpty {
                    Text(startup ? "Startup disk unavailable" : "No external drives connected")
                        .font(.system(size: 11)).foregroundStyle(secondary)
                } else {
                    ForEach(disks) { volumeRow($0, tint: startup ? MonitorColor.disk : MonitorColor.external) }
                }
            } else {
                Text("Reading disk capacity…").font(.system(size: 11)).foregroundStyle(secondary)
            }
        }
        .monitorWell(track)
    }

    private func volumeRow(_ volume: MonitorVolume, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(volume.name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                Text("\(Self.bytes(volume.available)) free of \(Self.bytes(volume.total))")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            MonitorMeter(fraction: volume.fraction, tint: tint, track: track, style: store.style, height: 12)
        }
    }

    static func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—"
    }

    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .decimal)
    }

    static func rate(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(localized: "\(bytes(Int64(min(value.rounded(), 1e15))))/s")
    }
}

private extension View {
    func monitorWell(_ track: Color) -> some View {
        self.padding(11)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(track, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MonitorMeter: View {
    let fraction: Double?
    let tint: Color
    let track: Color
    let style: MonitorStyle
    let height: CGFloat

    var body: some View {
        switch style {
        case .dots:
            MonitorDots(fraction: fraction, tint: tint, track: track)
                .frame(height: height).accessibilityHidden(true)
        case .bars:
            DashboardBar(value: fraction ?? 0, height: min(5, height), tint: tint, track: track)
                .accessibilityHidden(true)
        case .numbers:
            EmptyView()
        }
    }
}

/// Dots share the visual vocabulary of Nano’s Storage Bit, without a disk scan.
private struct MonitorDots: View {
    let fraction: Double?
    let tint: Color
    let track: Color

    var body: some View {
        Canvas { context, size in
            let pitch: CGFloat = 3.2
            let columns = Int(size.width / pitch)
            let rows = Int(size.height / pitch)
            guard columns > 0, rows > 0 else { return }
            let filled = Int((Double(columns) * min(1, max(0, fraction ?? 0))).rounded())
            let insetX = (size.width - CGFloat(columns) * pitch) / 2
            let insetY = (size.height - CGFloat(rows) * pitch) / 2
            var on = Path(), off = Path()
            for col in 0..<columns {
                for row in 0..<rows {
                    let rect = CGRect(x: insetX + CGFloat(col) * pitch + 0.55,
                                      y: insetY + CGFloat(row) * pitch + 0.55, width: 2.1, height: 2.1)
                    if col < filled { on.addEllipse(in: rect) } else { off.addEllipse(in: rect) }
                }
            }
            context.fill(on, with: .color(tint))
            context.fill(off, with: .color(track))
        }
    }
}

private struct NetworkTrace: View {
    let history: [MonitorTraffic]
    let grid: Color

    var body: some View {
        Canvas { context, size in
            var guides = Path()
            for level in [0.0, 0.5, 1.0] {
                let y = size.height * level
                guides.move(to: CGPoint(x: 0, y: y))
                guides.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(guides, with: .color(grid), lineWidth: 1)
            guard history.count > 1 else { return }
            // Keep idle links flat and use a shared scale for both directions.
            let peak = max(1_000, history.map { max($0.received, $0.sent) }.max() ?? 0)
            let step = size.width / CGFloat(SystemMonitorStore.historyLimit - 1)
            let startX = size.width - CGFloat(history.count - 1) * step
            for (key, color) in [(\MonitorTraffic.sent, MonitorColor.upload), (\MonitorTraffic.received, MonitorColor.download)] {
                var line = Path()
                for (index, sample) in history.enumerated() {
                    let point = CGPoint(x: startX + CGFloat(index) * step,
                                        y: (size.height - 2) * (1 - sample[keyPath: key] / peak) + 1)
                    if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct SystemMonitorWidget: View {
    @ObservedObject var store: SystemMonitorStore
    var slot: DashboardSlot
    @State private var watcher = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: slot == .strip ? 5 : 10) {
            DashboardStyle.label(String(localized: "System Monitor"), symbol: "waveform.path.ecg")
            if slot == .strip {
                HStack(spacing: 10) { ForEach(store.visiblePanels.prefix(2)) { reading($0) } }
            } else {
                ForEach(store.visiblePanels) { reading($0) }
            }
        }
        .samplesSystem(store, id: watcher)
    }

    private func reading(_ panel: MonitorPanel) -> some View {
        let fraction = switch panel {
        case .cpu: store.sample?.cpu
        case .memory: store.sample?.memory?.fraction
        default: nil as Double?
        }
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if slot != .strip { Image(systemName: panel.symbol).foregroundStyle(DashboardStyle.secondary) }
                Text(panel.title).foregroundStyle(DashboardStyle.secondary)
                Spacer(minLength: 0)
                Text(value(panel, fraction: fraction))
                    .font(DashboardStyle.digits(11)).lineLimit(1).minimumScaleFactor(0.72)
            }
            .font(.system(size: 10))
            .lineLimit(1)
            if panel == .cpu || panel == .memory {
                MonitorMeter(fraction: fraction, tint: panel == .cpu ? MonitorColor.cpu : MonitorColor.memory,
                             track: .white.opacity(0.12), style: store.style, height: 4)
            }
        }
    }

    private func value(_ panel: MonitorPanel, fraction: Double?) -> String {
        switch panel {
        case .cpu, .memory: return SystemMonitorOverview.percent(fraction)
        case .network:
            guard let traffic = store.sample?.traffic else { return "—" }
            return "↓ \(SystemMonitorOverview.rate(traffic.received))"
        case .storage:
            guard let disk = store.volumes?.first(where: \.isStartup) else { return "—" }
            return String(localized: "\(SystemMonitorOverview.bytes(disk.available)) free")
        case .external:
            guard let volumes = store.volumes else { return "—" }
            return volumes.filter { !$0.isStartup }.count.formatted()
        }
    }
}

struct SystemMonitorSettingsPane: View {
    @ObservedObject var store: SystemMonitorStore
    let openIsland: () -> Void

    var body: some View {
        SettingsPage(title: "System Monitor", subtitle: "See CPU, memory, storage, and live network activity.") {
            SettingsCard {
                SystemMonitorOverview(store: store, onIsland: false)
                    .frame(height: 302)
                HStack {
                    Button("Open on the island", action: openIsland)
                    Button("Edit Dashboard…") {
                        NotificationCenter.default.post(name: .nanoOpenSettings, object: SettingsDestination.dashboard.rawValue)
                    }
                }
                .controlSize(.small)
            }
            SettingsSection("Layout and appearance") {
                SettingsRow("Layout") {
                    Picker("Layout", selection: $store.layout) {
                        ForEach(MonitorLayout.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().fixedSize()
                }
                SettingsRow("Meter style") {
                    Picker("Meter style", selection: $store.style) {
                        ForEach(MonitorStyle.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
            SettingsSection("Monitor cards", footer: "Hide the cards you don’t need. The status strip shows the first two visible cards.") {
                ForEach(Array(store.panels.enumerated()), id: \.element) { index, panel in
                    SettingsRow(panel.title, symbol: panel.symbol) {
                        Button { store.move(panel, by: -1) } label: { Image(systemName: "chevron.up") }
                            .help("Move Up").accessibilityLabel("Move Up").disabled(index == 0)
                        Button { store.move(panel, by: 1) } label: { Image(systemName: "chevron.down") }
                            .help("Move Down").accessibilityLabel("Move Down").disabled(index == store.panels.count - 1)
                        Toggle(isOn: Binding(get: { !store.hidden.contains(panel) },
                                             set: { store.setVisible(panel, shown: $0) })) { Text(panel.title) }
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                            .disabled(store.visiblePanels == [panel])
                    }
                }
                SettingsRow("Reset layout") { Button("Reset layout") { store.resetLayout() } }
            }
        }
    }
}

struct SystemMonitorStageArt: View {
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 9) {
                Label("CPU", systemImage: "cpu")
                    .foregroundStyle(MonitorColor.cpu)
                Label("Memory", systemImage: "memorychip")
                    .foregroundStyle(MonitorColor.memory)
                Spacer()
                Image(systemName: "arrow.down.arrow.up").foregroundStyle(MonitorColor.download)
            }
            MonitorDots(fraction: 0.62, tint: MonitorColor.disk, track: .white.opacity(0.2))
                .frame(height: 12)
        }
        .font(.system(size: 11, weight: .semibold))
        .padding(12)
        .background(.black.opacity(0.77), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

private struct MonitorProcessList: View {
    let panel: MonitorPanel
    let onIsland: Bool
    let back: () -> Void
    @State private var samples: [MonitorProcess]?
    @State private var groupApps = true
    @State private var icons: [String: NSImage] = [:]

    private var secondary: Color { onIsland ? .white.opacity(0.58) : .secondary }

    var body: some View {
        let rows = rows
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: back) { Label("Back to overview", systemImage: "chevron.left") }
                    .buttonStyle(.nanoPress)
                Spacer()
                Text(panel.title).font(.system(size: 13, weight: .semibold))
            }
            .font(.system(size: 11, weight: .medium))
            Picker("Usage view", selection: $groupApps) {
                Text("By app").tag(true)
                Text("By process").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            if let rows, !rows.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(rows) { row in
                            HStack(spacing: 8) {
                                if let path = row.appPath, let icon = icons[path] {
                                    Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                                } else {
                                    Image(systemName: "terminal").frame(width: 20).foregroundStyle(secondary)
                                }
                                Text(row.name).lineLimit(1).truncationMode(.middle)
                                if !groupApps, let pid = row.pid {
                                    Text("PID \(pid)").font(.system(size: 10).monospacedDigit()).foregroundStyle(secondary)
                                } else if row.processCount > 1 {
                                    Text("\(row.processCount) processes").font(.system(size: 10)).foregroundStyle(secondary)
                                }
                                Spacer(minLength: 6)
                                Text(panel == .cpu ? row.cpu.formatted(.percent.precision(.fractionLength(1)))
                                     : SystemMonitorOverview.bytes(Int64(clamping: row.memory)))
                                    .font(DashboardStyle.digits(12))
                            }
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background((onIsland ? Color.white : .primary).opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                            .onAppear {
                                if let path = row.appPath, icons[path] == nil {
                                    icons[path] = NSWorkspace.shared.icon(forFile: path)
                                }
                            }
                        }
                    }
                }
                Text(footnote)
                    .font(.system(size: 10)).foregroundStyle(secondary)
            } else {
                Text(samples == nil ? "Sampling app usage…" : "No app usage available")
                    .font(.system(size: 12)).foregroundStyle(secondary)
                Spacer()
            }
        }
        .task(id: panel) {
            let reader = MonitorProcessReader()
            // CPU requires two distinct counter samples; memory can show immediately.
            if panel == .cpu {
                _ = await reader.sample()
                try? await Task.sleep(for: .seconds(1))
            }
            while !Task.isCancelled {
                let sample = await reader.sample()
                guard !Task.isCancelled else { return }
                samples = sample
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var rows: [MonitorUsageRow]? {
        samples.map {
            let sorted = MonitorUsageRow.make($0, groupApps: groupApps).sorted { a, b in
                if panel == .cpu, a.cpu != b.cpu { return a.cpu > b.cpu }
                if a.memory != b.memory { return a.memory > b.memory }
                return a.id < b.id
            }
            return groupApps ? Array(sorted.prefix(16)) : sorted
        }
    }

    private var footnote: LocalizedStringKey {
        if panel == .cpu { return "100% equals one logical core." }
        return groupApps ? "Sum of process memory footprints, not system memory used." : "Process memory footprint. Unavailable processes are omitted."
    }
}
