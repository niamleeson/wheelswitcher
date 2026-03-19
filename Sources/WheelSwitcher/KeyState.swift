import Foundation
import CoreGraphics

final class KeyState {
    // Currently held non-modifier keys (while wheel is active)
    private(set) var heldKeys: Set<String> = []
    // Whether Cmd is held
    private(set) var cmdHeld = false
    // Whether the wheel is active
    private(set) var wheelActive = false

    // Map CGKeyCode to a readable key name using the current keyboard layout
    static func keyName(for keyCode: Int64) -> String? {
        // Use CGEvent to translate keycode to character for the current keyboard layout
        if let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(keyCode), keyDown: true) {
            // Clear all modifier flags so we get the base character
            event.flags = []
            var length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
            if length > 0 {
                let str = String(utf16CodeUnits: chars, count: length).lowercased()
                if !str.isEmpty && str != "\t" && str != " " && str != "\r" && str != "\u{1b}" {
                    return str
                }
            }
        }

        // Fallback for special keys
        let specialKeys: [Int64: String] = [
            48: "tab", 49: "space", 36: "return", 53: "escape",
        ]
        return specialKeys[keyCode]
    }

    // Convert NSEvent characters to a key name (for settings key recorder)
    static func keyNameFromEvent(_ event: Any) -> String? {
        // This is called from NSEvent context in the settings recorder
        // The event tap uses keyName(for:) above
        return nil
    }

    func activateWheel() {
        wheelActive = true
        cmdHeld = true
        heldKeys.removeAll()
    }

    func deactivateWheel() {
        wheelActive = false
        cmdHeld = false
        heldKeys.removeAll()
    }

    func keyDown(_ keyName: String) {
        heldKeys.insert(keyName)
    }

    func keyUp(_ keyName: String) {
        heldKeys.remove(keyName)
    }

    func cmdReleased() {
        cmdHeld = false
    }

    /// Find matching pinned app for the current held keys
    func matchingApp(in pinnedApps: [PinnedApp]) -> PinnedApp? {
        guard !heldKeys.isEmpty else { return nil }
        for app in pinnedApps {
            guard let binding = app.keyBinding, !binding.isEmpty else { continue }
            if Set(binding) == heldKeys {
                return app
            }
        }
        return nil
    }
}
