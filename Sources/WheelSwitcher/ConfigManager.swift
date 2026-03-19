import Foundation

extension Notification.Name {
    static let wheelConfigDidChange = Notification.Name("wheelConfigDidChange")
}

final class ConfigManager {
    static let shared = ConfigManager()

    private let configURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("WheelSwitcher")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }()

    var config: WheelSwitcherConfig {
        didSet {
            save()
            NotificationCenter.default.post(name: .wheelConfigDidChange, object: nil)
        }
    }

    private init() {
        if let data = try? Data(contentsOf: configURL),
           let loaded = try? JSONDecoder().decode(WheelSwitcherConfig.self, from: data) {
            self.config = loaded
        } else {
            self.config = WheelSwitcherConfig()
            self.config.pinnedApps = Self.defaultPinnedApps()
            save()
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(config) {
            try? data.write(to: configURL)
        }
    }

    func reload() {
        if let data = try? Data(contentsOf: configURL),
           let loaded = try? JSONDecoder().decode(WheelSwitcherConfig.self, from: data) {
            self.config = loaded
        }
    }

    static func defaultPinnedApps() -> [PinnedApp] {
        return [
            PinnedApp(bundleIdentifier: "com.apple.Safari", angleDegrees: 0, keyBinding: ["j"]),
            PinnedApp(bundleIdentifier: "com.apple.Terminal", angleDegrees: 45, keyBinding: ["k"]),
            PinnedApp(bundleIdentifier: "com.apple.finder", angleDegrees: 90, keyBinding: ["l"]),
            PinnedApp(bundleIdentifier: "com.apple.mail", angleDegrees: 135, keyBinding: ["semicolon"]),
        ]
    }
}
