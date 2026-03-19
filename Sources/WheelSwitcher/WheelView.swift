import SwiftUI
import AppKit

struct WheelView: View {
    @ObservedObject var viewModel: WheelViewModel
    weak var window: WheelOverlayWindow?

    var body: some View {
        let config = ConfigManager.shared.config
        let iconSize = CGFloat(config.iconSize)
        // In "all apps" mode, grow the wheel to fit all apps with enough spacing
        let wheelRadius: CGFloat = {
            if viewModel.showingAllApps {
                let count = max(viewModel.apps.count, 1)
                // Ensure icons don't overlap: circumference >= count * (iconSize + gap)
                let minCircumference = CGFloat(count) * (iconSize + 30)
                let minRadius = minCircumference / (2 * .pi)
                return max(CGFloat(config.wheelRadius), minRadius)
            }
            return CGFloat(config.wheelRadius)
        }()

        ZStack {
            // Wheel circle outline
            Circle()
                .stroke(Color.white.opacity(0.3), lineWidth: 2)
                .shadow(color: .black.opacity(0.4), radius: 2)
                .frame(width: wheelRadius * 2, height: wheelRadius * 2)

            // App icons
            ForEach(viewModel.apps) { app in
                let angle = Angle.degrees(app.angleDegrees - 90)
                let x = wheelRadius * CGFloat(cos(angle.radians))
                let y = wheelRadius * CGFloat(sin(angle.radians))
                let itemSize = iconSize + 24

                WheelItemView(
                    app: app,
                    iconSize: iconSize,
                    isHighlighted: viewModel.highlightedAppId == app.id,
                    isKeyHighlighted: viewModel.keyHighlightedAppId == app.id
                )
                .frame(width: itemSize, height: itemSize)
                .contentShape(Rectangle())
                .onHover { hovering in
                    if hovering {
                        viewModel.highlightedAppId = app.id
                    } else if viewModel.highlightedAppId == app.id {
                        viewModel.highlightedAppId = nil
                    }
                }
                .onTapGesture {
                    viewModel.switchTo(appId: app.id)
                    viewModel.dismiss()
                    window?.hideWheel()
                }
                .position(
                    x: wheelRadius + itemSize / 2 + x,
                    y: wheelRadius + itemSize / 2 + y
                )
            }
            .frame(width: wheelRadius * 2 + iconSize + 24, height: wheelRadius * 2 + iconSize + 24)

            // "All Apps" / "Pinned" toggle button — top-right outside the wheel
            Button(action: {
                viewModel.toggleAllApps()
            }) {
                Text(viewModel.showingAllApps ? "Pinned" : "All Apps")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .shadow(color: .black, radius: 2, x: 0, y: 1)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.5))
                    )
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.4), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.3), radius: 4)
            }
            .buttonStyle(.plain)
            .offset(x: wheelRadius + 30, y: -(wheelRadius + 30))
        }
    }
}

struct WheelItemView: View {
    let app: WheelApp
    let iconSize: CGFloat
    let isHighlighted: Bool
    let isKeyHighlighted: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: app.icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: iconSize, height: iconSize)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.black.opacity(isActive ? 0.3 : 0.15))
                        .padding(-4)
                )
                .shadow(color: highlightColor.opacity(0.8), radius: isActive ? 12 : 0)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(highlightColor, lineWidth: isActive ? 3 : 0)
                        .shadow(color: .black.opacity(0.5), radius: isActive ? 2 : 0)
                )
                .scaleEffect(isActive ? 1.2 : 1.0)
                .animation(.easeInOut(duration: 0.15), value: isActive)

            if ConfigManager.shared.config.showAppNames {
                Text(app.name)
                    .font(.system(size: 11, weight: isActive ? .bold : .regular))
                    .foregroundColor(.white)
                    .shadow(color: .black, radius: 2, x: 0, y: 1)
                    .lineLimit(1)
                    .frame(maxWidth: iconSize + 20)
            }

            if let binding = app.keyBinding, !binding.isEmpty {
                Text(binding.joined(separator: "+").uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white)
                    .shadow(color: .black, radius: 2, x: 0, y: 1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.5))
                    )
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
            }
        }
    }

    private var isActive: Bool {
        isHighlighted || isKeyHighlighted
    }

    private var highlightColor: Color {
        if isKeyHighlighted {
            return .yellow
        } else if isHighlighted {
            return .white
        }
        return .clear
    }
}
