import Combine
import Darwin
import DiskArbitration
import Foundation

struct MonitorMemory: Sendable {
    let used: UInt64
    let total: UInt64

    var fraction: Double { Double(used) / Double(total) }
}

struct MonitorTraffic: Equatable, Sendable {
    let received: Double
    let sent: Double
}

struct MonitorSample: Sendable {
    let cpu: Double?
    let memory: MonitorMemory?
    let traffic: MonitorTraffic?
}

struct MonitorVolume: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let total: Int64
    let available: Int64
    let isStartup: Bool

    var fraction: Double { Double(total - available) / Double(total) }
}

/// Poll aggregate counters, never processes. Each visible session gets fresh baselines.
actor SystemMonitorReader {
    struct NetworkCounters: Equatable, Sendable {
        let received: UInt64
        let sent: UInt64

        func rate(since previous: Self, seconds: Double) -> MonitorTraffic? {
            guard seconds > 0, received >= previous.received, sent >= previous.sent else { return nil }
            return MonitorTraffic(received: Double(received - previous.received) / seconds,
                                  sent: Double(sent - previous.sent) / seconds)
        }
    }

    private var lastCPU: [UInt32]?
    private var lastNetwork: ([String: NetworkCounters], ContinuousClock.Instant)?

    func sample(includeNetwork: Bool = true) -> MonitorSample {
        let port = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        let ticks = Self.readCPU(port)
        let network = includeNetwork ? Self.readNetwork() : nil
        let now = ContinuousClock.now
        let cpu = lastCPU.flatMap { previous in ticks.flatMap { Self.cpuFraction(from: previous, to: $0) } }
        let traffic = network.flatMap { current in
            lastNetwork.flatMap { previous, sampledAt in
                let elapsed = sampledAt.duration(to: now).components
                return Self.traffic(current, since: previous,
                                    seconds: Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18)
            }
        }
        lastCPU = ticks
        lastNetwork = network.map { ($0, now) }
        return MonitorSample(cpu: cpu, memory: Self.readMemory(port), traffic: traffic)
    }

    static func cpuFraction(from previous: [UInt32], to current: [UInt32]) -> Double? {
        guard previous.count == Int(CPU_STATE_MAX), current.count == previous.count else { return nil }
        let changes = zip(current, previous).map { UInt64($0 &- $1) }
        let total = changes.reduce(0, +)
        guard total > 0 else { return nil }
        return Double(total - changes[Int(CPU_STATE_IDLE)]) / Double(total)
    }

    static func traffic(_ current: [String: NetworkCounters], since previous: [String: NetworkCounters],
                        seconds: Double) -> MonitorTraffic? {
        guard seconds > 0 else { return nil }
        let rates = current.compactMap { name, counters in
            previous[name].flatMap { counters.rate(since: $0, seconds: seconds) }
        }
        // New, vanished, and reset interfaces cannot create a traffic spike.
        guard !rates.isEmpty || (current.isEmpty && previous.isEmpty) else { return nil }
        return MonitorTraffic(received: rates.reduce(0) { $0 + $1.received }, sent: rates.reduce(0) { $0 + $1.sent })
    }

    private static func readCPU(_ port: host_t) -> [UInt32]? {
        var load = host_cpu_load_info()
        let capacity = MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(port, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return withUnsafeBytes(of: load.cpu_ticks) { Array($0.bindMemory(to: UInt32.self)) }
    }

    private static func readMemory(_ port: host_t) -> MonitorMemory? {
        var stats = vm_statistics64()
        let capacity = MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(port, HOST_VM_INFO64, $0, &count)
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        var pageSize: vm_size_t = 0
        guard result == KERN_SUCCESS, total > 0, host_page_size(port, &pageSize) == KERN_SUCCESS else { return nil }
        // Anonymous pages excluding reclaimable purgeable pages, plus wired and compressed RAM.
        let appPages = Int64(stats.internal_page_count) - Int64(stats.purgeable_count)
        let pages = UInt64(max(0, appPages)) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return MonitorMemory(used: min(total, pages * UInt64(pageSize)), total: total)
    }

    private static func readNetwork() -> [String: NetworkCounters]? {
        // The shorter if_data counters are UInt32 and can wrap in minutes on a fast link.
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        let count = u_int(mib.count)
        var length = 0
        guard sysctl(&mib, count, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard buffer.withUnsafeMutableBytes({ sysctl(&mib, count, $0.baseAddress, &length, nil, 0) }) == 0
        else { return nil }
        return buffer.withUnsafeBytes { bytes in
            var result: [String: NetworkCounters] = [:]
            var offset = 0
            while offset + 4 <= length {
                let size = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard size >= 4, offset + size <= length else { return nil }
                if bytes[offset + 3] == UInt8(RTM_IFINFO2), size >= MemoryLayout<if_msghdr2>.size {
                    let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var nameBuffer = [CChar](repeating: 0, count: Int(IFNAMSIZ))
                    if header.ifm_flags & IFF_UP != 0, if_indextoname(UInt32(header.ifm_index), &nameBuffer) != nil {
                        let name = String(decoding: nameBuffer.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)), as: UTF8.self)
                        // Count Ethernet/Wi-Fi interfaces, not their VPN or bridge copies.
                        if name.hasPrefix("en") {
                            result[name] = NetworkCounters(received: header.ifm_data.ifi_ibytes, sent: header.ifm_data.ifi_obytes)
                        }
                    }
                }
                offset += size
            }
            return result
        }
    }
}

/// Disk metadata can block, so keep it off both the main actor and the live sampler.
private actor MonitorVolumeReader {
    func read() -> [MonitorVolume] {
        // On APFS the sealed root volume is read-only; /System/Volumes/Data
        // reports available space for files the user can actually write.
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        let data = URL(fileURLWithPath: "/System/Volumes/Data", isDirectory: true)
        let disks = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) ?? []
        let session = DASessionCreate(kCFAllocatorDefault)
        let keys: Set<URLResourceKey> = [.volumeIsLocalKey, .volumeIsInternalKey, .volumeIsRemovableKey,
                                        .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                        .volumeAvailableCapacityForImportantUsageKey]
        return ([root] + disks.filter { $0.path != "/" }).compactMap { url -> MonitorVolume? in
            guard !Task.isCancelled, let info = try? url.resourceValues(forKeys: keys) else { return nil }
            let startup = url.path == "/"
            if !startup {
                guard info.volumeIsLocal == true, info.volumeIsInternal == false || info.volumeIsRemovable == true,
                      let session, let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
                      let description = DADiskCopyDescription(disk) as NSDictionary?,
                      let transport = description[kDADiskDescriptionDeviceProtocolKey] as? String,
                      transport != "Disk Image", transport != "Virtual Interface" else { return nil }
            }
            let capacity = startup ? (try? data.resourceValues(forKeys: keys)) ?? info : info
            guard let total = capacity.volumeTotalCapacity, total > 0,
                  let available = capacity.volumeAvailableCapacityForImportantUsage ?? capacity.volumeAvailableCapacity.map(Int64.init)
            else { return nil }
            return MonitorVolume(id: url.path, name: info.volumeName ?? url.lastPathComponent,
                                 total: Int64(total), available: min(Int64(total), max(0, available)), isStartup: startup)
        }.sorted {
            if $0.isStartup != $1.isStartup { return $0.isStartup }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

@MainActor
final class SystemMonitorStore: ObservableObject {
    @Published private(set) var sample: MonitorSample?
    @Published private(set) var history: [MonitorTraffic] = []
    @Published private(set) var volumes: [MonitorVolume]?

    static let historyLimit = 30
    @Published var style: MonitorStyle { didSet { defaults.set(style.rawValue, forKey: "systemMonitor.style") } }
    @Published var layout: MonitorLayout { didSet { defaults.set(layout.rawValue, forKey: "systemMonitor.layout") } }
    @Published private(set) var panels: [MonitorPanel] {
        didSet { defaults.set(panels.map(\.rawValue), forKey: "systemMonitor.panels") }
    }
    @Published private(set) var hidden: Set<MonitorPanel> {
        didSet { defaults.set(hidden.map(\.rawValue), forKey: "systemMonitor.hidden") }
    }
    private let defaults: UserDefaults
    var visiblePanels: [MonitorPanel] { panels.filter { !hidden.contains($0) } }
    var rows: [[MonitorPanel]] {
        guard layout == .grid else { return visiblePanels.map { [$0] } }
        var rows: [[MonitorPanel]] = []
        for panel in visiblePanels {
            if !panel.isDisk, let last = rows.last, last.count < 3, last.first?.isDisk == false {
                rows[rows.count - 1].append(panel)
            } else {
                rows.append([panel])
            }
        }
        return rows
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        style = defaults.string(forKey: "systemMonitor.style").flatMap(MonitorStyle.init(rawValue:)) ?? .dots
        layout = defaults.string(forKey: "systemMonitor.layout").flatMap(MonitorLayout.init(rawValue:)) ?? .grid
        var seen: Set<MonitorPanel> = []
        panels = ((defaults.stringArray(forKey: "systemMonitor.panels") ?? []).compactMap(MonitorPanel.init(rawValue:))
                  + MonitorPanel.allCases).filter { seen.insert($0).inserted }
        let saved = Set((defaults.stringArray(forKey: "systemMonitor.hidden") ?? []).compactMap(MonitorPanel.init(rawValue:)))
        hidden = saved.count == MonitorPanel.allCases.count ? [] : saved
    }

    func setVisible(_ panel: MonitorPanel, shown: Bool) {
        if shown { hidden.remove(panel) }
        else if visiblePanels.count > 1 {
            hidden.insert(panel)
            if panel == .network { history = [] }
        }
    }

    func move(_ panel: MonitorPanel, by offset: Int) {
        guard let index = panels.firstIndex(of: panel), panels.indices.contains(index + offset) else { return }
        panels.swapAt(index, index + offset)
    }

    func resetLayout() {
        panels = MonitorPanel.allCases
        hidden = []
        style = .dots
        layout = .grid
    }
    private var watchers: Set<UUID> = []
    private var liveTask: Task<Void, Never>?
    private var volumeTask: Task<Void, Never>?

    func appear(_ id: UUID) {
        guard watchers.insert(id).inserted, watchers.count == 1 else { return }
        let reader = SystemMonitorReader()
        liveTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let includeNetwork = self?.visiblePanels.contains(.network) else { return }
                let sample = await reader.sample(includeNetwork: includeNetwork)
                guard !Task.isCancelled, let self else { return }
                self.sample = sample
                if !hidden.contains(.network), let traffic = sample.traffic {
                    history.append(traffic)
                    if history.count > Self.historyLimit { history.removeFirst() }
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
        let diskReader = MonitorVolumeReader()
        volumeTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let needsVolumes = self?.visiblePanels.contains(where: \.isDisk) else { return }
                if needsVolumes {
                    let volumes = await diskReader.read()
                    guard !Task.isCancelled else { return }
                    self?.volumes = volumes
                }
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func disappear(_ id: UUID) {
        if watchers.remove(id) != nil, watchers.isEmpty { stop() }
    }

    func stop() {
        watchers.removeAll()
        liveTask?.cancel()
        volumeTask?.cancel()
        liveTask = nil
        volumeTask = nil
        sample = nil
        history = []
        volumes = nil
    }
}

// Saved independently of the dashboard slot assignments.
enum MonitorPanel: String, CaseIterable, Identifiable, Sendable {
    case cpu, memory, network, storage, external
    var id: Self { self }
    var title: LocalizedStringResource {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .network: "Network"
        case .storage: "Startup disk"
        case .external: "External drives"
        }
    }
    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .network: "arrow.up.arrow.down"
        case .storage: "internaldrive"
        case .external: "externaldrive"
        }
    }
    var isDisk: Bool { self == .storage || self == .external }
}

enum MonitorStyle: String, CaseIterable, Identifiable {
    case dots, bars, numbers
    var id: Self { self }
    var title: LocalizedStringResource {
        switch self {
        case .dots: "Dot matrix"
        case .bars: "Solid bars"
        case .numbers: "Numbers only"
        }
    }
}

enum MonitorLayout: String, CaseIterable, Identifiable {
    case grid, list
    var id: Self { self }
    var title: LocalizedStringResource {
        switch self {
        case .grid: "Grid layout"
        case .list: "List layout"
        }
    }
}

struct MonitorProcess: Identifiable, Sendable {
    let id: Int32
    let name: String
    let appPath: String?
    let appName: String?
    let cpu: Double
    let memory: UInt64
}

struct MonitorUsageRow: Identifiable {
    let id: String
    let name: String
    let appPath: String?
    var cpu: Double
    var memory: UInt64
    var processCount: Int
    let pid: Int32?

    static func make(_ samples: [MonitorProcess], groupApps: Bool) -> [Self] {
        var rows: [String: Self] = [:]
        for sample in samples {
            let app = groupApps ? sample.appPath : nil
            let key = app ?? "pid:\(sample.id)"
            var row = rows[key] ?? Self(id: key, name: app == nil ? sample.name : (sample.appName ?? sample.name),
                                        appPath: sample.appPath, cpu: 0, memory: 0,
                                        processCount: 0, pid: app == nil ? sample.id : nil)
            row.cpu += sample.cpu
            row.memory += sample.memory
            row.processCount += 1
            rows[key] = row
        }
        return Array(rows.values)
    }
}

/// Sample only while the ranking is open, without a subprocess or privileged helper.
actor MonitorProcessReader {
    private struct Counter {
        let start: UInt64
        let work: UInt64
        let time: ContinuousClock.Instant
        let identity: Identity
    }
    private struct Identity {
        let name: String
        var appPath: String? = nil
        var appName: String? = nil
    }
    private var previous: [Int32: Counter] = [:]

    func sample() -> [MonitorProcess] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(count) + 64)
        let found = pids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        var next: [Int32: Counter] = [:]
        var rows: [MonitorProcess] = []
        for pid in pids.prefix(max(0, Int(found))) where pid > 0 {
            guard !Task.isCancelled else { return [] }
            var usage = rusage_info_v2()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
                }
            }
            guard status == 0 else { continue }
            let old = previous[pid].flatMap { $0.start == usage.ri_proc_start_abstime ? $0 : nil }
            let identity = old?.identity ?? Self.identity(pid)
            let now = ContinuousClock.now
            let work = usage.ri_user_time + usage.ri_system_time
            let cpu = old.map { Self.cpu(previous: $0.work, current: work, elapsed: $0.time.duration(to: now)) } ?? 0
            next[pid] = Counter(start: usage.ri_proc_start_abstime, work: work, time: now, identity: identity)
            rows.append(MonitorProcess(id: pid, name: identity.name, appPath: identity.appPath,
                                       appName: identity.appName, cpu: cpu, memory: usage.ri_phys_footprint))
        }
        previous = next
        return rows
    }

    static func cpu(previous: UInt64, current: UInt64, elapsed: Duration) -> Double {
        let parts = elapsed.components
        let seconds = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        guard current >= previous, seconds > 0 else { return 0 }
        return Double(current - previous) / 1e9 / seconds
    }

    static func enclosingApp(_ path: String) -> String? {
        guard let range = path.range(of: ".app/", options: .caseInsensitive) else { return nil }
        return String(path[..<range.upperBound].dropLast())
    }

    private static func identity(_ pid: Int32) -> Identity {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = buffer.withUnsafeMutableBytes { proc_pidpath(pid, $0.baseAddress, UInt32($0.count)) }
        let path = length > 0 ? String(decoding: buffer.prefix(while: { $0 != 0 }), as: UTF8.self) : ""
        if let app = enclosingApp(path) {
            let url = URL(fileURLWithPath: app)
            let bundle = Bundle(url: url)
            let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String ?? url.deletingPathExtension().lastPathComponent
            return Identity(name: URL(fileURLWithPath: path).lastPathComponent, appPath: app, appName: name)
        }
        if !path.isEmpty { return Identity(name: URL(fileURLWithPath: path).lastPathComponent) }
        let named = buffer.withUnsafeMutableBytes { proc_name(pid, $0.baseAddress, UInt32($0.count)) }
        let name = named > 0 ? String(decoding: buffer.prefix(while: { $0 != 0 }), as: UTF8.self) : "\(pid)"
        return Identity(name: name)
    }
}
