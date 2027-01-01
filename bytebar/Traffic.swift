import Foundation
import Darwin
import SystemConfiguration

struct Traffic: Codable, Equatable {
    var down: UInt64 = 0
    var up: UInt64 = 0
    var total: UInt64 { down + up }

    mutating func add(_ other: Traffic) {
        down += other.down
        up += other.up
    }

    func delta(from previous: Traffic) -> Traffic {
        guard down >= previous.down, up >= previous.up else { return Traffic() }
        return Traffic(down: down - previous.down, up: up - previous.up)
    }

    static func counters() -> [String: Traffic]? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return nil }
        defer { freeifaddrs(head) }
        var result = [String: Traffic]()
        var cursor = head
        while let entry = cursor?.pointee {
            cursor = entry.ifa_next
            guard entry.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                  let data = entry.ifa_data else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") else { continue }
            // Prefer 64-bit counters because getifaddrs wraps every 4 GiB.
            var mib = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA,
                       Int32(if_nametoindex(entry.ifa_name)), IFDATA_GENERAL]
            var info = ifmibdata()
            var size = MemoryLayout.size(ofValue: info)
            if sysctl(&mib, 6, &info, &size, nil, 0) == 0 {
                result[name] = Traffic(down: info.ifmd_data.ifi_ibytes, up: info.ifmd_data.ifi_obytes)
                continue
            }
            let stats = data.load(as: if_data.self)
            result[name] = Traffic(down: UInt64(stats.ifi_ibytes), up: UInt64(stats.ifi_obytes))
        }
        return result
    }
}

enum Source: String, Codable, CaseIterable {
    case wifi = "Wi-Fi"
    case ethernet = "Ethernet"
    case hotspot = "Hotspot"
    /// Usage from before ByteBar sorted traffic by connection.
    case earlier = "Earlier"

    /// Maps interface names such as "en0" to their connection type.
    static func interfaces() -> [String: Source] {
        var result = [String: Source]()
        for interface in SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? [] {
            guard let name = SCNetworkInterfaceGetBSDName(interface) as String? else { continue }
            let isWiFi = SCNetworkInterfaceGetInterfaceType(interface) == kSCNetworkInterfaceTypeIEEE80211
            result[name] = isWiFi ? .wifi : .ethernet
        }
        return result
    }
}

struct Usage: Codable {
    var date = Date()
    var today = Traffic()
    private(set) var sources: [Source: Traffic] = [:]

    var month: Traffic {
        sources.values.reduce(into: Traffic()) { $0.add($1) }
    }

    mutating func record(_ changes: [Source: Traffic], now: Date) {
        let calendar = Calendar.current
        // A clock corrected backwards must not clear totals.
        if now > date {
            if !calendar.isDate(date, equalTo: now, toGranularity: .month) { sources = [:] }
            if !calendar.isDate(date, inSameDayAs: now) { today = Traffic() }
        }
        date = now
        for (source, change) in changes where change.total > 0 {
            today.add(change)
            sources[source, default: Traffic()].add(change)
        }
    }

    /// Adds another counter's usage from the same month.
    mutating func merge(_ other: Usage) {
        if Calendar.current.isDate(other.date, inSameDayAs: date) { today.add(other.today) }
        for (source, traffic) in other.sources {
            sources[source, default: Traffic()].add(traffic)
        }
    }
}

struct Totals: Codable {
    var usage = Usage()
    private var backup: Usage?

    init(usage: Usage = Usage(), backup: Usage? = nil) {
        self.usage = usage
        self.backup = backup
    }

    static func load(from defaults: UserDefaults, now: Date = Date()) -> Totals {
        if let data = defaults.data(forKey: "totals") {
            if let totals = try? JSONDecoder().decode(Totals.self, from: data) { return totals }
            // The next save replaces "totals", so keep the unreadable original.
            defaults.set(data, forKey: "totals.corrupt")
            return Totals()
        }
        return LegacyNetworks.load(from: defaults)?.totals(now: now) ?? Totals()
    }

    var canUndo: Bool {
        guard let backup else { return false }
        return Calendar.current.isDate(backup.date, equalTo: usage.date, toGranularity: .month)
    }

    mutating func reset() {
        guard usage.month.total > 0 else { return }
        backup = usage
        usage = Usage(date: usage.date)
    }

    mutating func undoReset() {
        guard canUndo, let backup else { return }
        usage.merge(backup)
        self.backup = nil
    }
}

/// Counters saved by version 0.0.4 and earlier, which split networks by hand.
struct LegacyNetworks: Codable {
    struct Counter: Codable {
        var date: Date
        var today = Traffic()
        var month = Traffic()
        var metered = Traffic()

        var usage: Usage {
            var usage = Usage(date: date)
            usage.record([.hotspot: metered, .earlier: month.delta(from: metered)], now: date)
            usage.today = today
            return usage
        }
    }

    var totals: [String: Counter]
    var backups: [String: Counter]?

    static func load(from defaults: UserDefaults) -> LegacyNetworks? {
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: "networks"),
           let networks = try? decoder.decode(LegacyNetworks.self, from: data) { return networks }
        guard let data = defaults.data(forKey: "usage"),
              let counter = try? decoder.decode(Counter.self, from: data) else { return nil }
        return LegacyNetworks(totals: ["Default": counter])
    }

    func totals(now: Date) -> Totals {
        func combined(_ counters: [String: Counter]) -> Usage {
            var result = Usage(date: now)
            for counter in counters.values {
                var usage = counter.usage
                usage.record([:], now: now)
                result.merge(usage)
            }
            return result
        }
        let backup = combined(backups ?? [:])
        return Totals(usage: combined(totals), backup: backup.month.total > 0 ? backup : nil)
    }
}
