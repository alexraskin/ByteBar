import ServiceManagement
import SwiftUI

struct ContentView: View {
    let monitor: Monitor
    @State private var showingPreferences = false
    @State private var hoveringPreferences = false
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?
    @State private var confirming = false
    @State private var confirmingMerge = false
    @State private var mergeTarget: String?

    private var hasSplits: Bool { monitor.networks.names.count > 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if hasSplits {
                    Picker("Network", selection: Binding(
                        get: { monitor.networks.active },
                        set: monitor.select
                    )) {
                        ForEach(monitor.networks.names, id: \.self) { Text(verbatim: $0) }
                    }
                    .labelsHidden()
                    if monitor.networks.names.count == 2 {
                        Button("Remove Split…") { confirmMerge(into: nil) }
                    } else {
                        Menu("Remove Split") {
                            ForEach(monitor.networks.names.filter { $0 != monitor.networks.active }, id: \.self) { name in
                                Button("Merge into \(name)…") { confirmMerge(into: name) }
                            }
                            Divider()
                            Button("Combine All Networks…") { confirmMerge(into: nil) }
                        }
                        .fixedSize()
                    }
                } else {
                    Text("All networks")
                    Spacer()
                }
                Button("Split", action: monitor.split)
            }
            .alert(mergeTarget.map { "Merge \(monitor.networks.active) into \($0)?" } ?? "Combine all networks?",
                   isPresented: $confirmingMerge) {
                Button("Cancel", role: .cancel) {}
                Button("Merge", role: .destructive) { monitor.removeSplit(into: mergeTarget) }
            } message: {
                Text("Usage is kept, but the separate totals can’t be restored.")
            }
            Text("This month").foregroundStyle(.secondary)
            Text(bytes(monitor.usage.month.total)).font(.largeTitle.bold())
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text("")
                    Label("Download", systemImage: "arrow.down").foregroundStyle(.teal)
                    Label("Upload", systemImage: "arrow.up").foregroundStyle(.orange)
                }.font(.callout.bold())
                row("Today", monitor.usage.today)
                row("Month", monitor.usage.month)
                row("Metered", monitor.usage.metered)
            }
            Divider()
            if monitor.countersUnavailable {
                Label("Counters unavailable", systemImage: "exclamationmark.triangle")
            }
            let highlighted = hoveringPreferences || showingPreferences
            Button {
                showingPreferences.toggle()
            } label: {
                HStack {
                    Label("Preferences", systemImage: "gearshape")
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .foregroundStyle(highlighted ? Color(nsColor: .selectedMenuItemTextColor) : .primary)
                .background(highlighted ? Color(nsColor: .selectedContentBackgroundColor) : .clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hoveringPreferences = $0 }
            .padding(.horizontal, -8)
            .popover(isPresented: $showingPreferences, arrowEdge: .trailing) {
                preferences
            }
            if monitor.networks.canUndo {
                Button(action: monitor.undoReset) {
                    Label("Undo Reset", systemImage: "arrow.uturn.backward")
                }
            }
            HStack {
                Button("Reset totals…") { confirming = true }
                    .disabled(monitor.usage.month.total == 0)
                    .alert("Clear totals for \(hasSplits ? monitor.networks.active : "all networks")?", isPresented: $confirming) {
                        Button("Cancel", role: .cancel) {}
                        Button("Reset", role: .destructive, action: monitor.reset)
                    }
                Spacer()
                Button("Quit ByteBar") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .monospacedDigit()
        .padding(18)
        .frame(width: 350)
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Launch at Login", isOn: Binding(
                get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                set: setLaunchAtLogin
            ))
            if loginStatus == .requiresApproval {
                Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let loginError {
                Text(loginError).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Button("About ByteBar") {
                showingPreferences = false
                NSApp.activate()
                NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "ByteBar"])
            }
        }
        .padding(14)
        .frame(width: 230)
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    private func row(_ title: String, _ traffic: Traffic) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(bytes(traffic.down))
            Text(bytes(traffic.up))
        }
    }

    private func confirmMerge(into target: String?) {
        mergeTarget = target
        confirmingMerge = true
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        loginError = nil
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = service.status
    }
}
