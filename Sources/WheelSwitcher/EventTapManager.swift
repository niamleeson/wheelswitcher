import CoreGraphics
import Foundation

final class EventTapManager {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let keyState = KeyState()

    var onWheelActivate: (() -> Void)?
    var onWheelDismiss: ((Bool) -> Void)?  // Bool = should switch to highlighted
    var onKeySwitchApp: ((String) -> Void)? // key name -> immediate switch
    var onCycleNext: (() -> Void)?          // Cmd+Tab again -> cycle

    private let tabKeyCode: Int64 = 48

    func start() -> Bool {
        let eventMask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: eventTapCallback,
            userInfo: userInfo
        ) else {
            print("ERROR: Failed to create event tap. Grant Accessibility permission in System Settings > Privacy & Security > Accessibility.")
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        print("Event tap started successfully.")
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    fileprivate func handleEvent(_ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent) -> CGEvent? {
        // Re-enable tap if it gets disabled
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return event
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags

        // Handle flagsChanged (modifier keys)
        if type == .flagsChanged {
            let cmdDown = flags.contains(.maskCommand)

            if keyState.wheelActive && !cmdDown {
                // Cmd released while wheel is active -> switch to mouse-highlighted app and dismiss
                keyState.cmdReleased()
                DispatchQueue.main.async { [weak self] in
                    self?.onWheelDismiss?(true)
                }
                keyState.deactivateWheel()
                return nil
            }
            return event
        }

        // Handle keyDown
        if type == .keyDown {
            let isCmdHeld = flags.contains(.maskCommand)

            // Cmd+Tab triggers wheel
            if isCmdHeld && keyCode == tabKeyCode && !keyState.wheelActive {
                keyState.activateWheel()
                DispatchQueue.main.async { [weak self] in
                    self?.onWheelActivate?()
                }
                return nil
            }

            // Cmd+Tab again while wheel is active -> cycle to next app
            if keyState.wheelActive && keyCode == tabKeyCode {
                DispatchQueue.main.async { [weak self] in
                    self?.onCycleNext?()
                }
                return nil
            }

            // While wheel is active, a key press immediately switches to the bound app
            if keyState.wheelActive {
                if let name = KeyState.keyName(for: keyCode) {
                    DispatchQueue.main.async { [weak self] in
                        self?.onKeySwitchApp?(name)
                    }
                }
                return nil
            }
        }

        // Handle keyUp — consume while wheel is active
        if type == .keyUp {
            if keyState.wheelActive {
                return nil
            }
        }

        return event
    }
}

// C function callback for the event tap
private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo = userInfo else { return Unmanaged.passUnretained(event) }
    let manager = Unmanaged<EventTapManager>.fromOpaque(userInfo).takeUnretainedValue()

    if let result = manager.handleEvent(proxy, type, event) {
        return Unmanaged.passUnretained(result)
    }
    return nil
}
