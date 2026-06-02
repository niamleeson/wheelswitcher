import AppKit
import SwiftUI

extension NSScreen {
    /// The screen whose frame contains the current mouse cursor location,
    /// falling back to the main screen if the cursor isn't inside any screen.
    static var screenContainingCursor: NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }
}

final class WheelOverlayWindow: NSWindow {
    init(viewModel: WheelViewModel) {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let screenFrame = screen.frame

        super.init(
            contentRect: screenFrame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        self.level = .floating
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.isReleasedWhenClosed = false

        let hostingView = NSHostingView(rootView: WheelContainerView(viewModel: viewModel, window: self))
        hostingView.frame = screenFrame
        self.contentView = hostingView
    }

    func showWheel() {
        let screen = NSScreen.screenContainingCursor
        setFrame(screen.frame, display: true)
        orderFrontRegardless()
    }

    func hideWheel() {
        orderOut(nil)
    }
}

struct WheelContainerView: View {
    @ObservedObject var viewModel: WheelViewModel
    weak var window: WheelOverlayWindow?

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Background
            Color.black.opacity(ConfigManager.shared.config.showDarkOverlay ? 0.3 : 0.001)
                .onTapGesture {
                    viewModel.dismiss()
                    window?.hideWheel()
                }

            WheelView(viewModel: viewModel, window: window)
                .position(x: viewModel.wheelCenter.x, y: viewModel.wheelCenter.y)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
