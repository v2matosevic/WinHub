import SwiftUI

/// The Settings window content — a native grouped form. Deliberately plain:
/// toggles, an app list, no jargon.
struct PreferencesView: View {
    @ObservedObject var model: PreferencesModel

    @AppStorage(NotchSettings.openOnHoverKey) private var notchOpenOnHover = true
    @AppStorage(NotchSettings.hoverDelayKey) private var notchHoverDelay = 0.3
    @AppStorage(NotchSettings.liveActivityKey) private var notchLiveActivity = true
    @AppStorage(NotchSettings.shelfKey) private var notchShelf = true
    @AppStorage(NotchSettings.capturesKey) private var notchCaptures = true
    @AppStorage(NotchSettings.hapticsKey) private var notchHaptics = true
    @AppStorage(NotchSettings.realVisualizerKey) private var notchRealVisualizer = true

    @AppStorage(FinderKeysSettings.deleteToTrashKey) private var finderDelete = true
    @AppStorage(FinderKeysSettings.f2RenameKey) private var finderF2 = true
    @AppStorage(FinderKeysSettings.enterOpensKey) private var finderEnter = true

    @AppStorage(SystemMonitorSettings.showRamKey) private var sysmonRam = true
    @AppStorage(SystemMonitorSettings.showTempKey) private var sysmonTemp = true
    @AppStorage(SystemMonitorSettings.showCpuKey) private var sysmonCpu = false
    @AppStorage(SystemMonitorSettings.intervalKey) private var sysmonInterval = 2.0

    var body: some View {
        Form {
            Section {
                ForEach(model.modules, id: \.id) { module in
                    moduleRow(module)
                }
                Toggle("Start at login", isOn: Binding(
                    get: { model.startAtLogin },
                    set: { model.setStartAtLogin($0) }))
            }

            // Options show only while their tweak is on.
            if isOn("notch-hub") { notchSection }
            if isOn("system-monitor") { monitorSection }
            if isOn("finder-keys") {
                Section("Windows keys in Finder") {
                    Toggle("Delete moves to the Trash", isOn: $finderDelete)
                    Toggle("F2 renames", isOn: $finderF2)
                    Toggle("Return opens", isOn: $finderEnter)
                }
            }
            if isOn("close-to-quit") { exclusionSection }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 600)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text("WinHub \(AppInfo.version)")
                    .foregroundStyle(.secondary)
                Spacer()
                Link("View on GitHub", destination: URL(string: "https://github.com/v2matosevic/WinHub")!)
            }
            .font(.caption)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    private func isOn(_ id: String) -> Bool {
        model.modules.contains { $0.id == id && model.isEnabled($0) }
    }

    private var notchSection: some View {
        Section("Dynamic notch") {
            Toggle("Screenshots and quick actions", isOn: $notchCaptures)
                .help("Recent captures from Snipper, plus buttons for a screenshot, a recording, text from the screen and a new note")
            Toggle("File shelf", isOn: $notchShelf)
                .help("Drop files on the notch to keep them handy")
            Toggle("Show music beside the notch", isOn: $notchLiveActivity)
            if notchLiveActivity {
                Toggle("Move the bars to the actual sound", isOn: $notchRealVisualizer)
                    .help("Listens to system audio only while music plays. Nothing is recorded.")
                if notchRealVisualizer && AudioCapturePermission.isDenied {
                    Button {
                        AudioCapturePermission.openSettings()
                    } label: {
                        Label("Allow system audio, then relaunch WinHub…", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .tint(.orange)
                }
            }
            Toggle("Open on hover", isOn: $notchOpenOnHover)
            if notchOpenOnHover {
                slider("Hover delay", $notchHoverDelay, 0...1, String(format: "%.1f s", notchHoverDelay))
            }
            Toggle("Haptic feedback", isOn: $notchHaptics)
        }
    }

    private var monitorSection: some View {
        Section("System monitor") {
            Toggle("Memory", isOn: $sysmonRam)
            Toggle("Temperature", isOn: $sysmonTemp)
            Toggle("CPU", isOn: $sysmonCpu)
            slider("Refresh every", $sysmonInterval, 1...10, String(format: "%.0f s", sysmonInterval), step: 1)
        }
    }

    private var exclusionSection: some View {
        Section("Keep open when their last window closes") {
            ForEach(model.exclusions) { app in
                HStack(spacing: 8) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .frame(width: 18, height: 18)
                    Text(app.name)
                    Spacer()
                    Button {
                        model.removeExclusion(app)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("Remove \(app.name)")
                    .accessibilityLabel("Remove \(app.name)")
                }
            }
            Button("Add App…") { model.addExclusion() }
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        _ reading: String, step: Double? = nil) -> some View {
        HStack {
            Text(title)
            if let step { Slider(value: value, in: range, step: step) } else { Slider(value: value, in: range) }
            Text(reading)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func moduleRow(_ module: HubModule) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(module.title, isOn: Binding(
                get: { model.isEnabled(module) },
                set: { model.setEnabled($0, module) }))
                .help(module.summary)

            ForEach(model.missingPermissions(module), id: \.self) { permission in
                Button {
                    model.grant(permission)
                } label: {
                    Label("Grant \(permission.displayName) permission…", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .tint(.orange)
            }
        }
    }
}
