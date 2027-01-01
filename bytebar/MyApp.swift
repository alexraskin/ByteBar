import SwiftUI
import Network

func bytes(_ count: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .decimal)
}

@Observable final class Monitor {
    private(set) var networks: Networks
    var usage: Usage { networks.usage }
    var countersUnavailable = false
    private var connection: String {
        let path = self.path.currentPath
        if path.usesInterfaceType(.wiredEthernet) { return "Ethernet" }
        if path.usesInterfaceType(.wifi) { return "Wi-Fi" }
        return "Network"
    }
    private let path = NWPathMonitor()
    private var previous = Traffic.counters()

    private var unsaved = false
    private var lastSave = Date()

    init() {
        networks = Networks.load(from: .standard)
        path.start(queue: .main)
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sample()
                self?.save()
            }
        }
        sample()
    }

    private func tick() {
        sample()
        // abs() keeps saves going if the clock moves backwards.
        if unsaved, abs(lastSave.timeIntervalSinceNow) >= 30 { save() }
    }

    func split() {
        sample()
        networks.split(on: connection, now: Date())
        save()
    }

    func removeSplit(into target: String? = nil) {
        sample()
        networks.removeSplit(into: target, now: Date())
        save()
    }

    func select(_ name: String) {
        sample()
        networks.select(name, now: Date())
        save()
    }

    func reset() {
        sample()
        networks.reset()
        save()
    }

    func undoReset() {
        sample()
        networks.undoReset()
        save()
    }

    private func sample() {
        let current = Traffic.counters()
        if countersUnavailable != (current == nil) { countersUnavailable = current == nil }
        if networks.active == "Default", networks.names.count == 1, connection != "Network" {
            networks.labelDefault(connection)
            unsaved = true
        }
        var change = Traffic()
        for (name, value) in current ?? [:] {
            if let old = previous?[name] { change.add(value.delta(from: old)) }
        }
        previous = current
        let now = Date()
        // Idle samples only matter when the day rolls over.
        guard change.total > 0 || !Calendar.current.isDate(usage.date, inSameDayAs: now) else { return }
        networks.usage.record(change, expensive: path.currentPath.isExpensive, now: now)
        unsaved = true
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(networks) else { return }
        UserDefaults.standard.set(data, forKey: "networks")
        unsaved = false
        lastSave = Date()
    }
}

@main struct ByteBarApp: App {
    @State private var monitor = Monitor()

    var body: some Scene {
        MenuBarExtra {
            ContentView(monitor: monitor)
        } label: {
            Text("⇅ \(bytes(monitor.usage.month.total))")
                .monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}
