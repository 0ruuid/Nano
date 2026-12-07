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

    private var secondary: Color { onIsland ? .white.opacity(0.58) : .secondary }
    private var track: Color { (onIsland ? Color.white : .primary).opacity(0.09) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .top, spacing: 8) {
                    metric("CPU", symbol: "cpu", value: store.sample?.cpu, tint: MonitorColor.cpu,
                               detail: String(localized: "All cores"))
                    metric("Memory", symbol: "memorychip", value: store.sample?.memory?.fraction, tint: MonitorColor.memory,
                               detail: store.sample?.memory.map { "\(Self.bytes(Int64($0.used))) / \(Self.bytes(Int64($0.total)))" } ?? "—")
                    network
                }
                storage
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .samplesSystem(store, id: watcher)
    }

    private func metric(_ title: LocalizedStringKey, symbol: String, value: Double?, tint: Color, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(secondary)
            Text(Self.percent(value))
                .font(DashboardStyle.digits(24))
                .lineLimit(1)
            MonitorDots(fraction: value, tint: tint, track: track)
                .frame(height: 9)
                .accessibilityHidden(true)
            Text(detail)
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(secondary)
                .lineLimit(1)
        }
        .frame(height: 89, alignment: .topLeading)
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
            NetworkTrace(history: store.history, grid: track)
                .frame(height: 25)
                .accessibilityHidden(true)
        }
        .frame(height: 89, alignment: .topLeading)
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

    private var storage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Storage", systemImage: "internaldrive")
                .font(.system(size: 12, weight: .semibold))
            if let volumes = store.volumes {
                if let startup = volumes.first(where: \.isStartup) {
                    volumeRow(startup, tint: MonitorColor.disk)
                } else {
                    Text("Startup disk unavailable").font(.system(size: 11)).foregroundStyle(secondary)
                }
                let external = volumes.filter { !$0.isStartup }
                Divider()
                Label("External drives", systemImage: "externaldrive")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(secondary)
                if external.isEmpty {
                    Text("No external drives connected")
                        .font(.system(size: 11)).foregroundStyle(secondary)
                } else {
                    ForEach(external) { volumeRow($0, tint: MonitorColor.external) }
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
            MonitorDots(fraction: volume.fraction, tint: tint, track: track)
                .frame(height: 12)
                .accessibilityHidden(true)
        }
    }

    static func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—"
    }

    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .decimal)
    }

    private static func rate(_ value: Double?) -> String {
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
            HStack(spacing: 12) {
                reading("CPU", fraction: store.sample?.cpu, tint: MonitorColor.cpu)
                reading("Memory", fraction: store.sample?.memory?.fraction, tint: MonitorColor.memory)
            }
            if slot != .strip {
                HStack {
                    Label("Storage", systemImage: "internaldrive")
                        .foregroundStyle(DashboardStyle.secondary)
                    Spacer(minLength: 4)
                    if let disk = store.volumes?.first(where: \.isStartup) {
                        Text("\(SystemMonitorOverview.bytes(disk.available)) free")
                            .font(DashboardStyle.digits(12))
                    } else {
                        Text("—")
                    }
                }
                .font(.system(size: 11))
                .lineLimit(1)
            }
        }
        .samplesSystem(store, id: watcher)
    }

    private func reading(_ label: LocalizedStringKey, fraction: Double?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(label).foregroundStyle(DashboardStyle.secondary)
                Spacer(minLength: 0)
                Text(SystemMonitorOverview.percent(fraction)).font(DashboardStyle.digits(11))
            }
            .font(.system(size: 10))
            .lineLimit(1)
            MonitorDots(fraction: fraction, tint: tint, track: .white.opacity(0.12))
                .frame(height: 4)
                .accessibilityHidden(true)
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
