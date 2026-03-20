import AppKit
import SwiftUI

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
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let frame = screen.frame
        setFrame(frame, display: true)
        contentView?.frame = NSRect(origin: .zero, size: frame.size)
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
