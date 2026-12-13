import AppKit
import QuartzCore

/// Pure geometric helper for positioning Luma's anchored popover and pinned floating panel.
public enum PanelGeometry {
    /// Computes an anchored frame centered directly under the status item button, clamped to screen bounds.
    public static func anchoredFrame(
        size: CGSize,
        under anchorRect: CGRect,
        visibleFrame: CGRect,
        verticalGap: CGFloat = 6,
        edgeMargin: CGFloat = 10
    ) -> CGRect {
        let idealX = anchorRect.midX - (size.width / 2)
        let idealY = anchorRect.minY - verticalGap - size.height
        return clamp(
            frame: CGRect(origin: CGPoint(x: idealX, y: idealY), size: size),
            within: visibleFrame,
            margin: edgeMargin
        )
    }

    /// Computes a floating frame preserving the panel's top-left corner when resizing between Mini and Browse modes.
    public static func resizedPreservingTopEdge(
        currentFrame: CGRect,
        newSize: CGSize,
        visibleFrame: CGRect,
        edgeMargin: CGFloat = 10
    ) -> CGRect {
        let newOrigin = CGPoint(
            x: currentFrame.midX - (newSize.width / 2),
            y: currentFrame.maxY - newSize.height
        )
        return clamp(
            frame: CGRect(origin: newOrigin, size: newSize),
            within: visibleFrame,
            margin: edgeMargin
        )
    }

    /// Clamps a frame inside the given visible screen bounds with an inset margin,
    /// shrinking gracefully if the requested size exceeds the screen's usable area.
    public static func clamp(
        frame: CGRect,
        within visibleFrame: CGRect,
        margin: CGFloat = 10
    ) -> CGRect {
        let maxUsableWidth = max(320, visibleFrame.width - margin * 2)
        let maxUsableHeight = max(360, visibleFrame.height - margin * 2)
        let width = min(frame.width, maxUsableWidth)
        let height = min(frame.height, maxUsableHeight)

        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - width - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - height - margin)

        let clampedX = min(max(frame.origin.x, minX), maxX)
        let clampedY = min(max(frame.origin.y, minY), maxY)
        return CGRect(x: clampedX, y: clampedY, width: width, height: height)
    }
}

/// Custom borderless floating panel that behaves like a crisp popover when unpinned
/// and like a draggable always-on-top mini-player when pinned.
public final class LumaPanelWindow: NSPanel {
    public var onEscapePressed: (() -> Void)?

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { true }

    public func configurePinState(_ pinned: Bool) {
        isMovableByWindowBackground = pinned
        level = pinned ? .floating : .statusBar
        collectionBehavior = pinned
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    }

    public func configureMode(_ mode: PlayerViewMode) {
        switch mode {
        case .mini:
            styleMask.remove(.resizable)
            minSize = mode.panelSize
        case .browse:
            styleMask.insert(.resizable)
            minSize = CGSize(width: 680, height: 520)
        }
    }

    public override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }

    public override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onEscapePressed?()
            return
        }
        super.keyDown(with: event)
    }

    public func morphFrame(to targetFrame: NSRect, animated: Bool) {
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.24
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                ctx.allowsImplicitAnimation = true
                animator().setFrame(targetFrame, display: true)
            }
        } else {
            setFrame(targetFrame, display: true)
        }
    }
}
