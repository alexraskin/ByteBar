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

    init() {
        let defaults = UserDefaults.standard
        let decoder = JSONDecoder()
        networks = defaults.data(forKey: "networks")
            .flatMap { try? decoder.decode(Networks.self, from: $0) }
            ?? Networks(previous: defaults.data(forKey: "usage")
                .flatMap { try? decoder.decode(Usage.self, from: $0) } ?? Usage())
        path.start(queue: .main)
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        sample()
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
        let network = path.currentPath
        countersUnavailable = current == nil
        if connection != "Network" { networks.labelDefault(connection) }
        var change = Traffic()
        for (name, value) in current ?? [:] {
            if let old = previous?[name] { change.add(value.delta(from: old)) }
        }
        previous = current
        networks.usage.record(change, expensive: network.isExpensive, now: Date())
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(networks) {
            UserDefaults.standard.set(data, forKey: "networks")
        }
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
