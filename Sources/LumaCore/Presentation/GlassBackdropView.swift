import AppKit
import SwiftUI

/// Native macOS frosted glass material backing (`NSVisualEffectView`).
public struct VisualEffectGlassView: NSViewRepresentable {
    public let material: NSVisualEffectView.Material
    public let blendingMode: NSVisualEffectView.BlendingMode

    public init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    ) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

/// Layered frosted glass + animated album-art ambient glow backdrop.
public struct AmbientGlassBackdrop: View {
    public let accent: AmbientColor
    public let intensity: Double

    public init(accent: AmbientColor, intensity: Double = 1.0) {
        self.accent = accent
        self.intensity = intensity
    }

    public var body: some View {
        ZStack {
            VisualEffectGlassView(material: .hudWindow, blendingMode: .behindWindow)

            Color.black.opacity(0.46)

            // Upper radiant halo matching current album cover
            RadialGradient(
                colors: [
                    accent.swiftUIColor.opacity(0.42 * intensity),
                    accent.swiftUIColor.opacity(0.14 * intensity),
                    Color.clear
                ],
                center: UnitPoint(x: 0.5, y: 0.24),
                startRadius: 10,
                endRadius: 230
            )
            .animation(.easeInOut(duration: 0.65), value: accent)

            // Subtle secondary bottom depth tint
            LinearGradient(
                colors: [
                    Color.white.opacity(0.05),
                    Color.clear,
                    Color.black.opacity(0.28)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}
