import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate

// We don't want to show in the Dock (LSUIElement=true in Info.plist handles this,
// but for SPM builds we set it programmatically too)
app.setActivationPolicy(.accessory)

app.run()
