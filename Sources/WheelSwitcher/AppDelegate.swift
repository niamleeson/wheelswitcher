import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var overlayWindow: WheelOverlayWindow!
    private var settingsWindow: NSWindow?
    private let viewModel = WheelViewModel()
    private let eventTapManager = EventTapManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !checkAccessibility() {
            return
        }

        setupMainMenu()
        setupStatusBar()
        setupOverlayWindow()
        setupEventTap()

        print("WheelSwitcher is running. Use Cmd+Tab to activate the wheel.")
    }

    // MARK: - Main Menu Bar

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About WheelSwitcher", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide WheelSwitcher", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit WheelSwitcher", action: #selector(quit), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Open Config File", action: #selector(openConfigFile), keyEquivalent: "")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    // MARK: - Status Bar (tray icon)

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "⌘⇥"

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Reload Config", action: #selector(reloadConfig), keyEquivalent: "r"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit WheelSwitcher", action: #selector(quit), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    // MARK: - Overlay Window

    private func setupOverlayWindow() {
        overlayWindow = WheelOverlayWindow(viewModel: viewModel)
        viewModel.onDismissOverlay = { [weak self] in
            self?.overlayWindow.hideWheel()
        }
    }

    // MARK: - Event Tap

    private func setupEventTap() {
        eventTapManager.onWheelActivate = { [weak self] in
            guard let self else { return }
            self.viewModel.show()
            self.overlayWindow.showWheel()
        }

        eventTapManager.onWheelDismiss = { [weak self] shouldSwitch in
            guard let self else { return }
            if shouldSwitch {
                self.viewModel.switchToHighlighted()
            }
            self.viewModel.dismiss()
            self.overlayWindow.hideWheel()
        }

        eventTapManager.onKeySwitchApp = { [weak self] keyName in
            guard let self else { return }
            if self.viewModel.switchToAppWithKey(keyName) {
                self.viewModel.dismiss()
                self.overlayWindow.hideWheel()
            }
        }

        eventTapManager.onCycleNext = { [weak self] in
            self?.viewModel.cycleNext()
        }

        if !eventTapManager.start() {
            let alert = NSAlert()
            alert.messageText = "Failed to Create Event Tap"
            alert.informativeText = """
                Could not intercept keyboard events.

                This usually means Accessibility permission was granted to a different copy of the app. To fix:
                1. Open System Settings > Privacy & Security > Accessibility
                2. Remove any old WheelSwitcher entries
                3. Add this app: \(Bundle.main.bundlePath)
                4. Restart the app
                """
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Quit")
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            NSApp.terminate(nil)
        }
    }

    // MARK: - Accessibility Check

    private func checkAccessibility() -> Bool {
        if AXIsProcessTrusted() {
            return true
        }

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = """
            WheelSwitcher needs Accessibility access to intercept Cmd+Tab.

            1. A system dialog may have appeared — click "Open System Settings"
            2. Find WheelSwitcher in the list and enable it
            3. Restart the app

            If WheelSwitcher doesn't appear in the list, click '+' and add the app manually.
            """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Quit")
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
        NSApp.terminate(nil)
        return false
    }

    // MARK: - Actions

    @objc private func openSettings() {
        // Switch to regular app so the menu bar and dock icon appear
        NSApp.setActivationPolicy(.regular)

        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 700, height: 520),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "WheelSwitcher Settings"
            window.contentView = NSHostingView(rootView: SettingsView())
            window.center()
            window.setFrameAutosaveName("SettingsWindow")
            window.isReleasedWhenClosed = false
            window.delegate = self
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func reloadConfig() {
        ConfigManager.shared.reload()
        viewModel.refreshApps()
        print("Config reloaded.")
    }

    @objc private func openConfigFile() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let configURL = appSupport.appendingPathComponent("WheelSwitcher/config.json")
        NSWorkspace.shared.open(configURL)
    }

    @objc private func showAbout() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func quit() {
        eventTapManager.stop()
        NSApp.terminate(nil)
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        // Go back to accessory mode (no dock icon, no menu bar) when settings closes
        DispatchQueue.main.async {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
