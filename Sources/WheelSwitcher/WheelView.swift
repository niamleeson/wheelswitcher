import SwiftUI
import AppKit

struct WheelView: View {
    @ObservedObject var viewModel: WheelViewModel
    weak var window: WheelOverlayWindow?

    var body: some View {
        let config = ConfigManager.shared.config
        let iconSize = CGFloat(config.iconSize)
        let outerRadius: CGFloat = {
            if viewModel.showingAllApps {
                let count = max(viewModel.apps.count, 1)
                let minCircumference = CGFloat(count) * (iconSize + 30)
                let minRadius = minCircumference / (2 * .pi)
                return max(CGFloat(config.wheelRadius), minRadius)
            }
            return CGFloat(config.wheelRadius)
        }()
        let innerRadius = outerRadius * 0.35
        let iconRingRadius = (outerRadius + innerRadius) / 2
        let diameter = outerRadius * 2

        ZStack {
            // Donut: outer filled circle with inner circle cut out via overlay
            Circle()
                .fill(Color(white: 0.92))
                .frame(width: diameter, height: diameter)
                .overlay(
                    Circle()
                        .fill(Color.black) // will be used as mask
                        .frame(width: innerRadius * 2, height: innerRadius * 2)
                        .blendMode(.destinationOut)
                )
                .compositingGroup()
                .shadow(color: .black.opacity(0.35), radius: 12, x: 0, y: 6)

            // Highlighted sector
            if let highlightedId = viewModel.highlightedAppId,
               let app = viewModel.apps.first(where: { $0.id == highlightedId }) {
                let sectorAngle = viewModel.apps.count > 1
                    ? 360.0 / Double(viewModel.apps.count)
                    : 360.0
                PieSectorShape(
                    startAngle: .degrees(app.angleDegrees - 90 - sectorAngle / 2),
                    endAngle: .degrees(app.angleDegrees - 90 + sectorAngle / 2),
                    innerRadius: innerRadius,
                    outerRadius: outerRadius
                )
                .fill(Color.accentColor.opacity(0.18))
                .frame(width: diameter, height: diameter)
            }

            // App icons on the ring
            ForEach(viewModel.apps) { app in
                let angle = Angle.degrees(app.angleDegrees - 90)
                let x = iconRingRadius * CGFloat(cos(angle.radians))
                let y = iconRingRadius * CGFloat(sin(angle.radians))
                let itemSize = iconSize + 24

                WheelItemView(
                    app: app,
                    iconSize: iconSize,
                    isHighlighted: viewModel.highlightedAppId == app.id,
                    isKeyHighlighted: viewModel.keyHighlightedAppId == app.id
                )
                .frame(width: itemSize, height: itemSize)
                .allowsHitTesting(false)
                .position(
                    x: outerRadius + x,
                    y: outerRadius + y
                )
            }
            .frame(width: diameter, height: diameter)

            // Invisible rect for mouse tracking — covers full area so overshooting still works
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(width: diameter + iconSize + 24, height: diameter + iconSize + 24)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let center = (diameter + iconSize + 24) / 2
                            let dx = value.location.x - center
                            let dy = value.location.y - center
                            let dist = sqrt(dx * dx + dy * dy)
                            if dist >= innerRadius {
                                highlightAppAtAngle(dx: dx, dy: dy)
                            }
                        }
                        .onEnded { value in
                            let center = (diameter + iconSize + 24) / 2
                            let dx = value.location.x - center
                            let dy = value.location.y - center
                            let dist = sqrt(dx * dx + dy * dy)
                            if dist >= innerRadius {
                                highlightAppAtAngle(dx: dx, dy: dy)
                            }
                            if let id = viewModel.highlightedAppId {
                                viewModel.switchTo(appId: id)
                                viewModel.dismiss()
                                window?.hideWheel()
                            }
                        }
                )
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        let center = (diameter + iconSize + 24) / 2
                        let dx = location.x - center
                        let dy = location.y - center
                        let dist = sqrt(dx * dx + dy * dy)
                        if dist >= innerRadius {
                            highlightAppAtAngle(dx: dx, dy: dy)
                        }
                    case .ended:
                        break
                    }
                }

            // "All Apps" / "Pinned" toggle button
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
            .onHover { hovering in
                if hovering { viewModel.highlightedAppId = nil }
            }
            .offset(x: outerRadius + 30, y: -(outerRadius + 30))
        }
        .frame(width: diameter + iconSize + 24, height: diameter + iconSize + 24)
    }

    private func highlightAppAtAngle(dx: CGFloat, dy: CGFloat) {
        // atan2 gives angle from center; convert to 0-360 degrees matching app angles
        var angleDeg = atan2(dy, dx) * 180 / .pi + 90 // +90 because apps use 0=top
        if angleDeg < 0 { angleDeg += 360 }

        // Find closest app by angle
        var closestApp: WheelApp?
        var closestDist = Double.infinity
        for app in viewModel.apps {
            var diff = abs(app.angleDegrees - angleDeg)
            if diff > 180 { diff = 360 - diff }
            if diff < closestDist {
                closestDist = diff
                closestApp = app
            }
        }
        viewModel.highlightedAppId = closestApp?.id
    }
}

// MARK: - Shapes

struct PieSectorShape: Shape {
    let startAngle: Angle
    let endAngle: Angle
    let innerRadius: CGFloat
    let outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        path.closeSubpath()
        return path
    }
}

// MARK: - Wheel Item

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
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.25), radius: isActive ? 6 : 3, x: 0, y: 2)
                .scaleEffect(isActive ? 1.15 : 1.0)

            if ConfigManager.shared.config.showAppNames {
                Text(app.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(isActive ? .primary : .secondary)
                    .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 1)
                    .lineLimit(1)
                    .frame(width: iconSize + 20, height: 14)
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
}
