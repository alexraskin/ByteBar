import Foundation

let old = Traffic(down: 40, up: 20)
let change = Traffic(down: 50, up: 22).delta(from: old)
assert(change == Traffic(down: 10, up: 2))
assert(Traffic().delta(from: old) == Traffic())
let calendar = Calendar.current
let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
let tomorrow = calendar.date(byAdding: .day, value: 1, to: start)!
let nextMonth = calendar.date(byAdding: .month, value: 1, to: start)!

var usage = Usage(date: start)
usage.record([.hotspot: old, .wifi: Traffic()], now: start)
assert(usage.sources == [.hotspot: old])
usage.record([.wifi: change, .ethernet: change], now: tomorrow)
assert(usage.today.total == 24 && usage.month.total == 84)
assert(usage.sources == [.hotspot: old, .wifi: change, .ethernet: change])
usage.record([.wifi: change], now: nextMonth)
assert(usage.month == change && usage.sources == [.wifi: change])
print("Usage checks passed. Interfaces:", Source.interfaces().mapValues(\.rawValue))

var clock = Usage(date: start)
clock.record([.wifi: old], now: start)
let earlier = calendar.date(byAdding: .day, value: -1, to: start)!
clock.record([.wifi: change], now: earlier)
assert(clock.today.total == 72 && clock.month.total == 72 && clock.date == earlier)
clock.record([.wifi: change], now: start)
assert(clock.today == change && clock.month == change)
print("Clock checks passed.")

var undo = Totals(usage: Usage(date: start))
undo.reset()
assert(!undo.canUndo)
undo.usage.record([.hotspot: old], now: start)
undo.reset()
undo = try JSONDecoder().decode(Totals.self, from: JSONEncoder().encode(undo))
assert(undo.canUndo && undo.usage.month.total == 0)
undo.usage.record([.wifi: change], now: start)
undo.undoReset()
assert(!undo.canUndo && undo.usage.today.total == 72)
assert(undo.usage.sources == [.hotspot: old, .wifi: change])
undo.reset()
undo.usage.record([.wifi: change], now: tomorrow)
undo.undoReset()
assert(undo.usage.today == change && undo.usage.month.total == 84)
undo.reset()
undo.usage.record([:], now: nextMonth)
assert(!undo.canUndo)
print("Undo checks passed.")

let suite = "bytebar-check-\(UUID().uuidString)"
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
assert(Totals.load(from: defaults).usage.month.total == 0)

// Each version's saved data must carry over.
typealias Counter = LegacyNetworks.Counter
defaults.set(try JSONEncoder().encode(Counter(date: start, today: old, month: old)), forKey: "usage")
var loaded = Totals.load(from: defaults, now: start)
assert(loaded.usage.sources == [.earlier: old] && loaded.usage.today == old && !loaded.canUndo)

let month = Traffic(down: 50, up: 22)
let legacy = LegacyNetworks(
    totals: ["Wi-Fi": Counter(date: start, today: old, month: month, metered: change),
             "Ethernet": Counter(date: tomorrow, today: change, month: change),
             "Old": Counter(date: earlier, today: old, month: old)],
    backups: ["Wi-Fi": Counter(date: start, today: old, month: old)])
let legacyData = try JSONEncoder().encode(legacy)
defaults.set(legacyData, forKey: "networks")
loaded = Totals.load(from: defaults, now: tomorrow)
assert(loaded.usage.sources == [.hotspot: change, .earlier: month])
assert(loaded.usage.today == change && loaded.canUndo)
loaded.undoReset()
assert(loaded.usage.month.total == 144 && loaded.usage.today == change)
assert(Totals.load(from: defaults, now: nextMonth).usage.month.total == 0)
print("Migration checks passed.")

defaults.set(try JSONEncoder().encode(undo), forKey: "totals")
assert(Totals.load(from: defaults).usage.date == nextMonth)
assert(defaults.data(forKey: "totals.corrupt") == nil)
let unreadable = Data("not json".utf8)
defaults.set(unreadable, forKey: "totals")
assert(Totals.load(from: defaults).usage.month.total == 0)
assert(defaults.data(forKey: "totals.corrupt") == unreadable)
assert(defaults.data(forKey: "networks") == legacyData)
print("Storage checks passed.")
