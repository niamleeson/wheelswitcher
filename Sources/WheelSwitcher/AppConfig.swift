import Foundation

struct WheelSwitcherConfig: Codable {
    var pinnedApps: [PinnedApp]
    var wheelRadius: Double
    var iconSize: Double
    var triggerKey: String // "tab" by default
    var showDarkOverlay: Bool
    var openAtCursor: Bool
    var slotCount: Int
    var showAppNames: Bool

    var slotAngle: Double { 360.0 / Double(slotCount) }

    init() {
        self.pinnedApps = []
        self.wheelRadius = 200
        self.iconSize = 64
        self.triggerKey = "tab"
        self.showDarkOverlay = true
        self.openAtCursor = true
        self.showAppNames = true
        self.slotCount = 16
    }

    func appAtSlot(_ slot: Int) -> PinnedApp? {
        let angle = Double(slot) * slotAngle
        return pinnedApps.first { abs($0.angleDegrees - angle) < 1.0 }
    }

    mutating func assignAppToSlot(bundleIdentifier: String, slot: Int) {
        let angle = Double(slot) * slotAngle
        pinnedApps.removeAll { $0.bundleIdentifier == bundleIdentifier }
        pinnedApps.append(PinnedApp(bundleIdentifier: bundleIdentifier, angleDegrees: angle))
    }

    mutating func moveApp(bundleIdentifier: String, toSlot slot: Int) {
        let angle = Double(slot) * slotAngle
        if let idx = pinnedApps.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
            pinnedApps[idx].angleDegrees = angle
        }
    }

    mutating func removeApp(bundleIdentifier: String) {
        pinnedApps.removeAll { $0.bundleIdentifier == bundleIdentifier }
    }

    func slotForApp(_ bundleIdentifier: String) -> Int? {
        guard let app = pinnedApps.first(where: { $0.bundleIdentifier == bundleIdentifier }) else { return nil }
        return Int((app.angleDegrees / slotAngle).rounded()) % slotCount
    }

    /// Remap all pinned apps when slot count changes. Preserves relative ordering.
    mutating func updateSlotCount(_ newCount: Int) {
        guard newCount > 0, newCount != slotCount else { return }
        let oldSlotAngle = slotAngle
        let oldSlotCount = slotCount
        slotCount = newCount
        let newSlotAngle = slotAngle

        // Remap each app's angle from old slot to new slot
        for i in pinnedApps.indices {
            let oldSlot = Int((pinnedApps[i].angleDegrees / oldSlotAngle).rounded()) % oldSlotCount
            if oldSlot < newCount {
                pinnedApps[i].angleDegrees = Double(oldSlot) * newSlotAngle
            } else {
                // App was in a slot that no longer exists — place in the last slot or remove
                pinnedApps[i].angleDegrees = Double(newCount - 1) * newSlotAngle
            }
        }

        // Remove duplicates if multiple apps ended up in the same slot
        var seen: Set<Int> = []
        pinnedApps = pinnedApps.filter { app in
            let slot = Int((app.angleDegrees / newSlotAngle).rounded()) % newCount
            if seen.contains(slot) { return false }
            seen.insert(slot)
            return true
        }
    }
}

struct PinnedApp: Codable, Identifiable {
    var id: String { bundleIdentifier }
    var bundleIdentifier: String
    var angleDegrees: Double
    var customIconPath: String?
    var keyBinding: [String]?
}
