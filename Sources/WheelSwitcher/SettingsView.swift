import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Drag item type

extension UTType {
    static let wheelAppDrag = UTType(exportedAs: "com.wheelswitcher.appdrag")
}

// MARK: - Main Settings View

struct SettingsView: View {
    @StateObject private var store = SettingsStore()
    @State private var selectedAppId: String?
    @State private var showingAddApp = false

    var body: some View {
        HStack(spacing: 0) {
            // Left pane: app list + per-app config
            leftPane
                .frame(width: 260)

            Divider()

            // Right pane: wheel preview
            VStack(spacing: 0) {
                WheelPreview(store: store, selectedAppId: $selectedAppId)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                WheelSettingsBar(store: store)
            }
        }
        .frame(minWidth: 760, minHeight: 560)
        .sheet(isPresented: $showingAddApp) {
            AddAppSheet(store: store, onAdd: { bundleId in
                selectedAppId = bundleId
            })
        }
    }

    private var leftPane: some View {
        VStack(spacing: 0) {
            // Pinned app list
            List(store.config.pinnedApps, selection: $selectedAppId) { app in
                PinnedAppRow(app: app)
                    .tag(app.bundleIdentifier)
            }
            .listStyle(.sidebar)

            Divider()

            // Per-app config (key binding + custom icon) when selected
            if let id = selectedAppId,
               let index = store.config.pinnedApps.firstIndex(where: { $0.bundleIdentifier == id }) {
                AppConfigPanel(app: $store.config.pinnedApps[index])
            }

            Divider()

            // Add / Remove buttons
            HStack(spacing: 12) {
                Button(action: { showingAddApp = true }) {
                    Image(systemName: "plus")
                }
                .help("Add app to wheel")

                Button(action: removeSelected) {
                    Image(systemName: "minus")
                }
                .disabled(selectedAppId == nil)
                .help("Remove app from wheel")

                Spacer()

                Text("\(store.config.pinnedApps.count)/\(store.config.slotCount)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(8)
        }
    }

    private func removeSelected() {
        guard let id = selectedAppId else { return }
        store.config.removeApp(bundleIdentifier: id)
        selectedAppId = store.config.pinnedApps.first?.bundleIdentifier
    }
}

// MARK: - Settings Store

final class SettingsStore: ObservableObject {
    @Published var config: WheelSwitcherConfig {
        didSet { ConfigManager.shared.config = config }
    }

    init() {
        self.config = ConfigManager.shared.config
    }
}

// MARK: - Sidebar Row

struct PinnedAppRow: View {
    let app: PinnedApp

    var body: some View {
        HStack(spacing: 8) {
            AppIconView(bundleIdentifier: app.bundleIdentifier, customIconPath: app.customIconPath, size: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text(appName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    let cfg = ConfigManager.shared.config
                    let slot = Int((app.angleDegrees / cfg.slotAngle).rounded()) % cfg.slotCount
                    Text("Slot \(slot + 1)")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    if let keys = app.keyBinding, !keys.isEmpty {
                        Text(keys.joined(separator: "+").uppercased())
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 3)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.15))
                            .cornerRadius(3)
                    }
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
    }

    private var appName: String {
        appDisplayName(for: app.bundleIdentifier)
    }
}

// MARK: - Per-App Config Panel (below list)

struct AppConfigPanel: View {
    @Binding var app: PinnedApp

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                AppIconView(bundleIdentifier: app.bundleIdentifier, customIconPath: app.customIconPath, size: 28)
                Text(appDisplayName(for: app.bundleIdentifier))
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }

            // Key Binding
            VStack(alignment: .leading, spacing: 4) {
                Text("Key Binding")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    KeyRecorderView(keyBinding: Binding(
                        get: { app.keyBinding ?? [] },
                        set: { app.keyBinding = $0.isEmpty ? nil : $0 }
                    ))
                    if app.keyBinding != nil {
                        Button("X") { app.keyBinding = nil }
                            .buttonStyle(.borderless)
                            .foregroundColor(.red)
                    }
                }
            }

            // Custom Icon
            HStack(spacing: 8) {
                Text("Icon:")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                if app.customIconPath != nil {
                    Text("Custom")
                        .font(.system(size: 11))
                    Button("Remove") { app.customIconPath = nil }
                        .controlSize(.mini)
                } else {
                    Text("Default")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                Button("Choose...") { chooseIcon() }
                    .controlSize(.mini)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chooseIcon() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .icns]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            app.customIconPath = url.path
        }
    }
}

// MARK: - Wheel Preview (right pane)

struct WheelPreview: View {
    @ObservedObject var store: SettingsStore
    @Binding var selectedAppId: String?
    @State private var dragOverSlot: Int?

    private var previewRadius: CGFloat { CGFloat(store.config.wheelRadius) }
    private let slotSize: CGFloat = 52

    var body: some View {
        GeometryReader { geo in
            let centerX = geo.size.width / 2
            let centerY = geo.size.height / 2

            ZStack {
                // Wheel circle
                Circle()
                    .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
                    .frame(width: previewRadius * 2, height: previewRadius * 2)
                    .position(x: centerX, y: centerY)

                // Center label
                VStack(spacing: 2) {
                    Text("Drag apps")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text("to slots")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary.opacity(0.6))
                }
                .position(x: centerX, y: centerY)
            }
            .overlay {
                ForEach(0..<store.config.slotCount, id: \.self) { slot in
                    slotView(slot: slot, centerX: centerX, centerY: centerY)
                }
            }
        }
        .padding(20)
    }

    @ViewBuilder
    private func slotView(slot: Int, centerX: CGFloat, centerY: CGFloat) -> some View {
        let angle = Angle.degrees(Double(slot) * store.config.slotAngle - 90)
        let offsetX = previewRadius * CGFloat(cos(angle.radians))
        let offsetY = previewRadius * CGFloat(sin(angle.radians))

        WheelSlotView(
            slot: slot,
            app: store.config.appAtSlot(slot),
            isSelected: isSlotSelected(slot),
            isDragOver: dragOverSlot == slot,
            size: slotSize
        )
        .frame(width: slotSize, height: slotSize)
        .contentShape(Rectangle())
        .onTapGesture {
            if let app = store.config.appAtSlot(slot) {
                selectedAppId = app.bundleIdentifier
            }
        }
        .onDrop(of: [.text, .plainText], isTargeted: Binding(
            get: { dragOverSlot == slot },
            set: { if $0 { dragOverSlot = slot } else if dragOverSlot == slot { dragOverSlot = nil } }
        )) { providers in
            handleDrop(providers: providers, toSlot: slot)
        }
        .position(x: centerX + offsetX, y: centerY + offsetY)
    }

    private func isSlotSelected(_ slot: Int) -> Bool {
        guard let id = selectedAppId else { return false }
        return store.config.slotForApp(id) == slot
    }

    private func handleDrop(providers: [NSItemProvider], toSlot slot: Int) -> Bool {
        guard let provider = providers.first else { return false }

        // Clear any existing app in this slot
        if let existing = store.config.appAtSlot(slot) {
            // If dragging onto an occupied slot, swap positions
            provider.loadObject(ofClass: NSString.self) { string, _ in
                guard let bundleId = string as? String else { return }
                DispatchQueue.main.async {
                    if bundleId == existing.bundleIdentifier {
                        return // dropped on itself
                    }
                    let targetAngle = Double(slot) * store.config.slotAngle
                    // Find source app's old slot angle
                    if let srcApp = store.config.pinnedApps.first(where: { $0.bundleIdentifier == bundleId }) {
                        let srcAngle = srcApp.angleDegrees
                        // Swap
                        if let existIdx = store.config.pinnedApps.firstIndex(where: { $0.bundleIdentifier == existing.bundleIdentifier }) {
                            store.config.pinnedApps[existIdx].angleDegrees = srcAngle
                        }
                        if let srcIdx = store.config.pinnedApps.firstIndex(where: { $0.bundleIdentifier == bundleId }) {
                            store.config.pinnedApps[srcIdx].angleDegrees = targetAngle
                        }
                    } else {
                        // New app from Add sheet — move existing out, place new
                        store.config.assignAppToSlot(bundleIdentifier: bundleId, slot: slot)
                    }
                    selectedAppId = bundleId
                }
            }
            return true
        }

        provider.loadObject(ofClass: NSString.self) { string, _ in
            guard let bundleId = string as? String else { return }
            DispatchQueue.main.async {
                if store.config.pinnedApps.contains(where: { $0.bundleIdentifier == bundleId }) {
                    store.config.moveApp(bundleIdentifier: bundleId, toSlot: slot)
                } else {
                    store.config.assignAppToSlot(bundleIdentifier: bundleId, slot: slot)
                }
                selectedAppId = bundleId
            }
        }
        return true
    }
}

// MARK: - Single Wheel Slot

struct WheelSlotView: View {
    let slot: Int
    let app: PinnedApp?
    let isSelected: Bool
    let isDragOver: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            if let app = app {
                // Occupied slot
                AppIconView(bundleIdentifier: app.bundleIdentifier, customIconPath: app.customIconPath, size: size - 8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
                    )
                    .onDrag {
                        NSItemProvider(object: app.bundleIdentifier as NSString)
                    }
            } else {
                // Empty slot
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        isDragOver ? Color.accentColor : Color.secondary.opacity(0.25),
                        style: StrokeStyle(lineWidth: isDragOver ? 2 : 1, dash: isDragOver ? [] : [4, 3])
                    )
                    .frame(width: size, height: size)
            }

            if isDragOver {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.accentColor.opacity(0.15))
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - App Icon Helper

struct AppIconView: View {
    let bundleIdentifier: String
    let customIconPath: String?
    let size: CGFloat

    var body: some View {
        Image(nsImage: icon)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }

    private var icon: NSImage {
        if let path = customIconPath, let img = NSImage(contentsOfFile: path) {
            return img
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(forFile: "/Applications")
    }
}

// MARK: - Key Recorder

struct KeyRecorderView: View {
    @Binding var keyBinding: [String]
    @StateObject private var recorder = KeyRecorderModel()

    var body: some View {
        Button(action: {
            if recorder.isRecording {
                recorder.stop()
                if !recorder.recordedKeys.isEmpty {
                    keyBinding = recorder.recordedKeys.sorted()
                }
            } else {
                recorder.start()
            }
        }) {
            HStack(spacing: 4) {
                if recorder.isRecording {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 6, height: 6)
                    if recorder.recordedKeys.isEmpty {
                        Text("Press keys...")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    } else {
                        Text(recorder.recordedKeys.sorted().joined(separator: "+").uppercased())
                            .font(.system(size: 11, design: .monospaced))
                    }
                } else if keyBinding.isEmpty {
                    Text("Record...")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                } else {
                    Text(keyBinding.joined(separator: "+").uppercased())
                        .font(.system(size: 11, design: .monospaced))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(recorder.isRecording ? Color.red.opacity(0.1) : Color.secondary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(recorder.isRecording ? Color.red.opacity(0.5) : Color.secondary.opacity(0.2), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onChange(of: recorder.confirmed) { _ in
            if !recorder.recordedKeys.isEmpty {
                keyBinding = recorder.recordedKeys.sorted()
            }
        }
    }
}

final class KeyRecorderModel: ObservableObject {
    @Published var isRecording = false
    @Published var recordedKeys: Set<String> = []
    @Published var cancelled = false
    @Published var confirmed = false

    private var monitor: Any?

    func start() {
        recordedKeys = []
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording else { return event }
            if event.keyCode == 53 { // Escape
                self.isRecording = false
                self.recordedKeys = []
                self.cancelled.toggle()
                self.removeMonitor()
                return nil
            }
            if event.keyCode == 36 { // Return
                self.isRecording = false
                self.confirmed.toggle()
                self.removeMonitor()
                return nil
            }
            if let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty {
                self.recordedKeys.insert(chars)
            }
            return nil
        }
    }

    func stop() {
        isRecording = false
        removeMonitor()
    }

    private func removeMonitor() {
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
    }

    deinit { removeMonitor() }
}

// MARK: - Bottom Bar

struct WheelSettingsBar: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        VStack(spacing: 8) {
            // Top row: numeric settings
            HStack(spacing: 20) {
                LabeledField("Diameter") {
                    TextField("", value: Binding(
                        get: { store.config.wheelRadius * 2 },
                        set: { store.config.wheelRadius = $0 / 2 }
                    ), format: .number)
                    .frame(width: 50)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                }

                LabeledField("Icon Size") {
                    TextField("", value: $store.config.iconSize, format: .number)
                        .frame(width: 50)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                }

                LabeledField("Slots") {
                    Stepper(
                        "\(store.config.slotCount)",
                        value: Binding(
                            get: { store.config.slotCount },
                            set: { store.config.updateSlotCount($0) }
                        ),
                        in: 2...32
                    )
                    .controlSize(.small)
                }

                Spacer()

                Button("Reset to Defaults") {
                    store.config.pinnedApps = ConfigManager.defaultPinnedApps()
                    store.config.wheelRadius = 200
                    store.config.iconSize = 64
                    store.config.showDarkOverlay = true
                    store.config.openAtCursor = true
                    store.config.showAppNames = true
                }
                .controlSize(.small)
            }

            // Bottom row: toggles
            HStack(spacing: 20) {
                Toggle("Dark Overlay", isOn: $store.config.showDarkOverlay)
                    .toggleStyle(.checkbox)
                Toggle("Open at Cursor", isOn: $store.config.openAtCursor)
                    .toggleStyle(.checkbox)
                Toggle("App Names", isOn: $store.config.showAppNames)
                    .toggleStyle(.checkbox)
                Spacer()
            }
            .controlSize(.small)
        }
        .padding(10)
    }
}

struct LabeledField<Content: View>: View {
    let label: String
    let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize()
            content
        }
    }
}

// MARK: - Add App Sheet

struct AddAppSheet: View {
    @ObservedObject var store: SettingsStore
    var onAdd: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var selectedBundleIds: Set<String> = []
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text("Running Apps").tag(0)
                Text("All Applications").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()

            TextField("Search...", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)
                .padding(.bottom, 8)

            List(selection: $selectedBundleIds) {
                ForEach(filteredApps, id: \.bundleId) { entry in
                    AddAppRow(entry: entry, isOnWheel: store.config.pinnedApps.contains(where: { $0.bundleIdentifier == entry.bundleId }))
                        .tag(entry.bundleId)
                }
            }
            .frame(minHeight: 300)
            .environment(\.defaultMinListRowHeight, 36)

            Divider()

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Text("\(selectedBundleIds.count) selected")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Add \(selectedBundleIds.count > 1 ? "\(selectedBundleIds.count) Apps" : "")") {
                    addSelected()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selectedBundleIds.isEmpty || store.config.pinnedApps.count >= store.config.slotCount)
            }
            .padding()
        }
        .frame(width: 450, height: 500)
    }

    private func addApp(_ bundleId: String) {
        guard store.config.pinnedApps.count < store.config.slotCount else { return }
        if !store.config.pinnedApps.contains(where: { $0.bundleIdentifier == bundleId }) {
            let slot = nextOpenSlot()
            store.config.assignAppToSlot(bundleIdentifier: bundleId, slot: slot)
        }
        onAdd(bundleId)
        dismiss()
    }

    private func addSelected() {
        var lastAdded: String?
        for bundleId in selectedBundleIds {
            guard store.config.pinnedApps.count < store.config.slotCount else { break }
            if !store.config.pinnedApps.contains(where: { $0.bundleIdentifier == bundleId }) {
                let slot = nextOpenSlot()
                store.config.assignAppToSlot(bundleIdentifier: bundleId, slot: slot)
                lastAdded = bundleId
            }
        }
        if let lastAdded {
            onAdd(lastAdded)
        }
        dismiss()
    }

    private var filteredApps: [AppEntry] {
        let list = tab == 0 ? runningApps() : installedApps()
        if searchText.isEmpty { return list }
        let query = searchText.lowercased()
        return list.filter {
            $0.name.lowercased().contains(query) || $0.bundleId.lowercased().contains(query)
        }
    }

    private func runningApps() -> [AppEntry] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let bundleId = app.bundleIdentifier else { return nil }
                return AppEntry(
                    bundleId: bundleId,
                    name: app.localizedName ?? bundleId,
                    icon: app.icon ?? NSWorkspace.shared.icon(forFile: "/Applications")
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func installedApps() -> [AppEntry] {
        let dirs = ["/Applications", "/System/Applications", "/Applications/Utilities"]
        var entries: [AppEntry] = []
        let fm = FileManager.default
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let path = "\(dir)/\(item)"
                guard let bundle = Bundle(path: path),
                      let bundleId = bundle.bundleIdentifier else { continue }
                let name = fm.displayName(atPath: path)
                let icon = NSWorkspace.shared.icon(forFile: path)
                entries.append(AppEntry(bundleId: bundleId, name: name, icon: icon))
            }
        }
        return entries.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func nextOpenSlot() -> Int {
        for slot in 0..<store.config.slotCount {
            if store.config.appAtSlot(slot) == nil {
                return slot
            }
        }
        return 0
    }
}

struct AddAppRow: View {
    let entry: AppEntry
    let isOnWheel: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: entry.icon)
                .resizable()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading) {
                Text(entry.name)
                    .lineLimit(1)
                Text(entry.bundleId)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isOnWheel {
                Text("On Wheel")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
        .contentShape(Rectangle())
    }
}

struct AppEntry {
    let bundleId: String
    let name: String
    let icon: NSImage
}

// MARK: - Helpers

func appDisplayName(for bundleIdentifier: String) -> String {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
        return FileManager.default.displayName(atPath: url.path)
    }
    return bundleIdentifier
}
