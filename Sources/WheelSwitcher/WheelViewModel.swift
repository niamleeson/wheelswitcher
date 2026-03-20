import AppKit
import Combine
import SwiftUI

struct WheelApp: Identifiable, Equatable {
    let id: String // bundle identifier
    let name: String
    let icon: NSImage
    let angleDegrees: Double
    let runningApp: NSRunningApplication
    let keyBinding: [String]?

    static func == (lhs: WheelApp, rhs: WheelApp) -> Bool {
        lhs.id == rhs.id
    }
}

final class WheelViewModel: ObservableObject {
    @Published var apps: [WheelApp] = []
    @Published var highlightedAppId: String?
    @Published var isVisible = false
    @Published var keyHighlightedAppId: String?
    @Published var showingAllApps = false
    @Published var wheelCenter: CGPoint = .zero

    /// Most-recently-used app bundle IDs (index 0 = current frontmost, 1 = previous, etc.)
    private var mruAppIds: [String] = []
    private var observers: [NSObjectProtocol] = []

    init() {
        initializeMRU()
        observeWorkspace()
        observeConfigChanges()
    }

    deinit {
        for obs in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func initializeMRU() {
        // Seed MRU with the currently frontmost app
        if let front = NSWorkspace.shared.frontmostApplication,
           let bundleId = front.bundleIdentifier {
            mruAppIds = [bundleId]
        }
    }

    private func observeWorkspace() {
        let nc = NSWorkspace.shared.notificationCenter

        // Track MRU order on every app activation
        let activateObs = nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               let bundleId = app.bundleIdentifier {
                self.updateMRU(bundleId)
            }
            self.refreshApps()
        }
        observers.append(activateObs)

        // Refresh on launch/terminate (but no MRU update needed)
        for event in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let obs = nc.addObserver(forName: event, object: nil, queue: .main) { [weak self] notification in
                if event == NSWorkspace.didTerminateApplicationNotification,
                   let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                   let bundleId = app.bundleIdentifier {
                    self?.mruAppIds.removeAll { $0 == bundleId }
                }
                self?.refreshApps()
            }
            observers.append(obs)
        }
    }

    private static let ownBundleId = Bundle.main.bundleIdentifier ?? ""

    private func updateMRU(_ bundleId: String) {
        // Never track ourselves in MRU
        guard bundleId != Self.ownBundleId else { return }
        mruAppIds.removeAll { $0 == bundleId }
        mruAppIds.insert(bundleId, at: 0)
    }

    private func observeConfigChanges() {
        let obs = NotificationCenter.default.addObserver(
            forName: .wheelConfigDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            // Don't refresh while the wheel is visible — it disrupts gesture/hover
            // state and can clear the highlighted app mid-interaction.
            if !self.isVisible {
                self.refreshApps()
            }
        }
        observers.append(obs)
    }

    func refreshApps() {
        if showingAllApps {
            refreshAllApps()
        } else {
            refreshPinnedApps()
        }
    }

    private func refreshPinnedApps() {
        let config = ConfigManager.shared.config
        let runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }

        var result: [WheelApp] = []
        var usedAngles: Set<Double> = []

        // First, place pinned apps that are running
        for pinned in config.pinnedApps {
            guard let running = runningApps.first(where: { $0.bundleIdentifier == pinned.bundleIdentifier }) else {
                continue
            }
            let icon: NSImage
            if let customPath = pinned.customIconPath,
               let customIcon = NSImage(contentsOfFile: customPath) {
                icon = customIcon
            } else {
                icon = running.icon ?? NSWorkspace.shared.icon(forFile: "/Applications")
            }
            icon.size = NSSize(width: config.iconSize, height: config.iconSize)

            result.append(WheelApp(
                id: pinned.bundleIdentifier,
                name: running.localizedName ?? pinned.bundleIdentifier,
                icon: icon,
                angleDegrees: pinned.angleDegrees,
                runningApp: running,
                keyBinding: pinned.keyBinding
            ))
            usedAngles.insert(pinned.angleDegrees)
        }

        apps = result
    }

    private func refreshAllApps() {
        let config = ConfigManager.shared.config
        let runningApps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }

        guard !runningApps.isEmpty else {
            apps = []
            return
        }

        let angleStep = 360.0 / Double(runningApps.count)
        var result: [WheelApp] = []

        for (index, running) in runningApps.enumerated() {
            let icon = running.icon ?? NSWorkspace.shared.icon(forFile: "/Applications")
            icon.size = NSSize(width: config.iconSize, height: config.iconSize)

            result.append(WheelApp(
                id: running.bundleIdentifier ?? UUID().uuidString,
                name: running.localizedName ?? "Unknown",
                icon: icon,
                angleDegrees: Double(index) * angleStep,
                runningApp: running,
                keyBinding: nil
            ))
        }

        apps = result
    }

    func toggleAllApps() {
        showingAllApps.toggle()
        highlightedAppId = nil
        keyHighlightedAppId = nil
        refreshApps()
    }

    func show() {
        showingAllApps = false
        refreshApps()
        keyHighlightedAppId = nil

        // Pre-highlight the previously active app (index 1 in MRU = the app before current)
        highlightedAppId = mruAppIds.dropFirst().first(where: { id in apps.contains { $0.id == id } })

        let config = ConfigManager.shared.config
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let screenFrame = screen.frame

        if config.openAtCursor {
            let mouseLocation = NSEvent.mouseLocation
            let activeScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? screen
            let activeFrame = activeScreen.frame
            wheelCenter = CGPoint(
                x: mouseLocation.x - activeFrame.origin.x,
                y: activeFrame.height - (mouseLocation.y - activeFrame.origin.y)
            )
            let margin = CGFloat(config.wheelRadius) + CGFloat(config.iconSize) / 2 + 40
            wheelCenter.x = max(margin, min(activeFrame.width - margin, wheelCenter.x))
            wheelCenter.y = max(margin, min(activeFrame.height - margin, wheelCenter.y))
        } else {
            wheelCenter = CGPoint(x: screenFrame.width / 2, y: screenFrame.height / 2)
        }

        isVisible = true
    }

    func dismiss() {
        isVisible = false
        highlightedAppId = nil
        keyHighlightedAppId = nil
        showingAllApps = false
    }

    func switchToHighlighted() {
        let targetId = keyHighlightedAppId ?? highlightedAppId
        guard let id = targetId,
              let app = apps.first(where: { $0.id == id }) else {
            return
        }
        activateApp(app.runningApp)
    }

    func switchTo(appId: String) {
        guard let app = apps.first(where: { $0.id == appId }) else { return }
        activateApp(app.runningApp)
    }

    /// Immediately switch to the app bound to this key. Returns true if a match was found.
    func switchToAppWithKey(_ keyName: String) -> Bool {
        let config = ConfigManager.shared.config
        for pinned in config.pinnedApps {
            guard let binding = pinned.keyBinding, binding.count == 1, binding[0] == keyName else { continue }
            if let app = apps.first(where: { $0.id == pinned.bundleIdentifier }) {
                activateApp(app.runningApp)
                return true
            }
        }
        return false
    }

    var onDismissOverlay: (() -> Void)?

    private func activateApp(_ app: NSRunningApplication) {
        // Hide overlay first so it doesn't compete with the target app
        onDismissOverlay?()
        dismiss()

        // Just activate — macOS will bring the most recently focused window forward
        app.activate(options: [.activateIgnoringOtherApps])
    }

    /// Cycle to the next app on the wheel in MRU order (for Cmd+Tab repeated presses)
    func cycleNext() {
        guard !apps.isEmpty else { return }

        // Build MRU-ordered list of apps on the wheel
        let appIds = Set(apps.map { $0.id })
        let mruOnWheel = mruAppIds.filter { appIds.contains($0) }

        // Fallback: if MRU is empty, use angle order
        guard !mruOnWheel.isEmpty else {
            let sorted = apps.sorted { $0.angleDegrees < $1.angleDegrees }
            highlightedAppId = sorted.first?.id
            return
        }

        if let currentId = highlightedAppId, let idx = mruOnWheel.firstIndex(of: currentId) {
            let nextIdx = (idx + 1) % mruOnWheel.count
            highlightedAppId = mruOnWheel[nextIdx]
        } else {
            // Start with the most recently used app on the wheel (skip index 0 which is current frontmost)
            highlightedAppId = mruOnWheel.first
        }
    }
}
