import SwiftUI
import Network

func bytes(_ count: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .decimal)
}

@Observable final class Monitor {
    private(set) var totals: Totals
    var usage: Usage { totals.usage }
    var countersUnavailable = false
    private let path = NWPathMonitor()
    private var previous = Traffic.counters()
    private var knownNames = Set<String>()
    private var interfaces = [String: Source]()

    private var unsaved = false
    private var lastSave = Date()

    init() {
        totals = Totals.load(from: .standard)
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

    func reset() {
        sample()
        totals.reset()
        save()
    }

    func undoReset() {
        sample()
        totals.undoReset()
        save()
    }

    private func sample() {
        let current = Traffic.counters()
        if countersUnavailable != (current == nil) { countersUnavailable = current == nil }
        if let current, Set(current.keys) != knownNames {
            knownNames = Set(current.keys)
            interfaces = Source.interfaces()
        }
        let expensive = path.currentPath.isExpensive
        var changes = [Source: Traffic]()
        for (name, value) in current ?? [:] {
            guard let old = previous?[name] else { continue }
            let source = expensive ? .hotspot : interfaces[name] ?? .ethernet
            changes[source, default: Traffic()].add(value.delta(from: old))
        }
        previous = current
        let now = Date()
        // Idle samples only matter when the day rolls over.
        guard changes.values.contains(where: { $0.total > 0 })
                || !Calendar.current.isDate(usage.date, inSameDayAs: now) else { return }
        totals.usage.record(changes, now: now)
        unsaved = true
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(totals) else { return }
        UserDefaults.standard.set(data, forKey: "totals")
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
