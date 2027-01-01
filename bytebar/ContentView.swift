import ServiceManagement
import SwiftUI

struct ContentView: View {
    let monitor: Monitor
    @State private var showingSettings = false
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("This month").foregroundStyle(.secondary)
            Text(bytes(monitor.usage.month.total)).font(.largeTitle.bold())
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text("")
                    Label("Download", systemImage: "arrow.down").foregroundStyle(.teal)
                    Label("Upload", systemImage: "arrow.up").foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.font(.callout.bold())
                row("Today", monitor.usage.today)
                row("Month", monitor.usage.month)
                let sources = Source.allCases.filter { monitor.usage.sources[$0] != nil }
                if !sources.isEmpty {
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(sources, id: \.self) { source in
                        row(source.rawValue, monitor.usage.sources[source] ?? Traffic())
                    }
                }
            }
            Divider()
            if monitor.countersUnavailable {
                Label("Counters unavailable", systemImage: "exclamationmark.triangle")
            }
            Button {
                showingSettings.toggle()
            } label: {
                HStack {
                    Label("Settings", systemImage: "gearshape")
                    Spacer()
                    Image(systemName: "chevron.right")
                }
            }
            .buttonStyle(MenuRowStyle(selected: showingSettings))
            .padding(.horizontal, -8)
            .popover(isPresented: $showingSettings, arrowEdge: .trailing) {
                settings
            }
            .alert("Clear all totals?", isPresented: $confirming) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive, action: monitor.reset)
            }
        }
        .monospacedDigit()
        .padding(18)
        .frame(width: 350)
        .background {
            // Keeps Command-Q working while Settings is closed.
            Button("Quit ByteBar", action: quit)
                .keyboardShortcut("q")
                .hidden()
        }
        // Keyboard navigation would otherwise highlight the first control on opening.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            let window = note.object as? NSWindow
            DispatchQueue.main.async { window?.makeFirstResponder(nil) }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: Binding(
                get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                set: setLaunchAtLogin
            )) {
                Text("Launch at Login").frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            if loginStatus == .requiresApproval {
                Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let loginError {
                Text(loginError).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }
            Button("Reset totals…") {
                showingSettings = false
                confirming = true
            }
            .disabled(monitor.usage.month.total == 0)
            if monitor.totals.canUndo {
                Button("Undo Reset", action: monitor.undoReset)
            }
            Button("About ByteBar") {
                showingSettings = false
                NSApp.activate()
                NSApp.orderFrontStandardAboutPanel(options: [
                    .applicationName: "ByteBar",
                    .credits: aboutCredits,
                    NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2027 Alex Raskin",
                ])
            }
            Button("Quit ByteBar", action: quit)
                .keyboardShortcut("q")
        }
        .buttonStyle(MenuRowStyle())
        .padding(6)
        .frame(width: 220)
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    private var aboutCredits: NSAttributedString {
        let repo = "https://github.com/alexraskin/ByteBar"
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = 6
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style,
        ]
        let credits = NSMutableAttributedString(
            string: "See how much data your Mac has used this month, right in the menu bar.\n", attributes: base)
        let links = [
            ("GitHub", repo),
            ("Changelog", "\(repo)/blob/main/CHANGELOG.md"),
            ("MIT License", "\(repo)/blob/main/LICENSE"),
        ]
        for (index, (title, url)) in links.enumerated() {
            if index > 0 { credits.append(NSAttributedString(string: "  ·  ", attributes: base)) }
            credits.append(NSAttributedString(
                string: title, attributes: base.merging([.link: url]) { $1 }))
        }
        return credits
    }

    private func row(_ title: String, _ traffic: Traffic) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(bytes(traffic.down))
            Text(bytes(traffic.up))
        }
    }

    private func quit() {
        NSApplication.shared.terminate(nil)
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

/// A full-width, left-aligned row that highlights on hover, like a menu item.
private struct MenuRowStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, selected: selected)
    }

    private struct Row: View {
        let configuration: Configuration
        let selected: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let highlighted = isEnabled && (hovering || selected)
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .foregroundStyle(highlighted ? Color(nsColor: .selectedMenuItemTextColor)
                                 : isEnabled ? .primary : .secondary)
                .background(highlighted ? Color(nsColor: .selectedContentBackgroundColor) : .clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}
