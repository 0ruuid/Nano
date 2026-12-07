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

    func sample() -> MonitorSample {
        let port = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        let ticks = Self.readCPU(port)
        let network = Self.readNetwork()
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
    private var watchers: Set<UUID> = []
    private var liveTask: Task<Void, Never>?
    private var volumeTask: Task<Void, Never>?

    func appear(_ id: UUID) {
        guard watchers.insert(id).inserted, watchers.count == 1 else { return }
        let reader = SystemMonitorReader()
        liveTask = Task { [weak self] in
            while !Task.isCancelled {
                let sample = await reader.sample()
                guard !Task.isCancelled, let self else { return }
                self.sample = sample
                if let traffic = sample.traffic {
                    history.append(traffic)
                    if history.count > Self.historyLimit { history.removeFirst() }
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
        let diskReader = MonitorVolumeReader()
        volumeTask = Task { [weak self] in
            while !Task.isCancelled {
                let volumes = await diskReader.read()
                guard !Task.isCancelled, let self else { return }
                self.volumes = volumes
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
