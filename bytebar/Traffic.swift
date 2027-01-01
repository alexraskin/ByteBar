import Foundation
import Darwin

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

struct Usage: Codable {
    var date = Date()
    var today = Traffic()
    var month = Traffic()
    var metered = Traffic()

    mutating func record(_ change: Traffic, expensive: Bool, now: Date) {
        let calendar = Calendar.current
        // A clock corrected backwards must not clear totals.
        if now > date {
            if !calendar.isDate(date, equalTo: now, toGranularity: .month) {
                month = Traffic()
                metered = Traffic()
            }
            if !calendar.isDate(date, inSameDayAs: now) { today = Traffic() }
        }
        date = now
        today.add(change)
        month.add(change)
        if expensive { metered.add(change) }
    }
}

struct Networks: Codable {
    private(set) var active = "Default"
    private var totals: [String: Usage]
    private var backups: [String: Usage]?

    static func load(from defaults: UserDefaults) -> Networks {
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: "networks") {
            if let networks = try? decoder.decode(Networks.self, from: data) { return networks }
            // The next save replaces "networks", so keep the unreadable original.
            defaults.set(data, forKey: "networks.corrupt")
        }
        let previous = defaults.data(forKey: "usage").flatMap { try? decoder.decode(Usage.self, from: $0) }
        return Networks(previous: previous ?? Usage())
    }

    var canUndo: Bool {
        guard let backup = backups?[active] else { return false }
        return Calendar.current.isDate(backup.date, equalTo: usage.date, toGranularity: .month)
    }

    mutating func reset() {
        guard usage.month.total > 0 else { return }
        if backups == nil { backups = [:] }
        backups?[active] = totals[active]
        usage = Usage(date: usage.date)
    }

    mutating func undoReset() {
        guard canUndo, let backup = backups?.removeValue(forKey: active) else { return }
        if Calendar.current.isDate(backup.date, inSameDayAs: usage.date) {
            usage.today.add(backup.today)
        }
        usage.month.add(backup.month)
        usage.metered.add(backup.metered)
    }

    mutating func removeSplit(into target: String? = nil, now: Date) {
        guard totals.count > 1 else { return }
        func combined(_ counters: [String: Usage]) -> Usage {
            var result = Usage(date: now)
            for var counter in counters.values {
                counter.record(Traffic(), expensive: false, now: now)
                result.today.add(counter.today)
                result.month.add(counter.month)
                result.metered.add(counter.metered)
            }
            return result
        }

        if let target, totals.count > 2 {
            guard target != active, totals[target] != nil else { return }
            let source = active
            totals[target] = combined(totals.filter { $0.key == source || $0.key == target })
            totals[source] = nil
            let backup = combined(backups?.filter { $0.key == source || $0.key == target } ?? [:])
            backups?[source] = nil
            backups?[target] = backup.month.total > 0 ? backup : nil
            active = target
        } else {
            active = "All"
            totals = [active: combined(totals)]
            let backup = combined(backups ?? [:])
            backups = backup.month.total > 0 ? [active: backup] : nil
        }
    }

    mutating func labelDefault(_ name: String) {
        guard active == "Default", totals.count == 1 else { return }
        totals[name] = totals.removeValue(forKey: active)
        let backup = backups?.removeValue(forKey: active)
        backups?[name] = backup
        active = name
    }

    init(previous: Usage, name: String = "Default") {
        active = name
        totals = [active: previous]
    }

    var names: [String] { totals.keys.sorted() }

    var usage: Usage {
        get { totals[active] ?? Usage() }
        set { totals[active] = newValue }
    }

    mutating func split(on connection: String, now: Date) {
        var name = connection
        var number = 2
        while totals[name] != nil {
            name = "\(connection) \(number)"
            number += 1
        }
        select(name, now: now)
    }

    mutating func select(_ name: String, now: Date) {
        active = name
        usage.record(Traffic(), expensive: false, now: now)
    }
}
