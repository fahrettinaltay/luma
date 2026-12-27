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

    public static let browseMinSize = CGSize(width: 680, height: 520)

    /// Clamps interactive window resizing so Browse mode never becomes razor-thin
    /// or exceeds the active screen's usable bounds, while Mini mode remains fixed.
    public static func clampResize(
        size: CGSize,
        mode: PlayerViewMode,
        visibleFrame: CGRect,
        margin: CGFloat = 10
    ) -> CGSize {
        switch mode {
        case .mini:
            return mode.panelSize
        case .browse:
            let maxWidth = max(browseMinSize.width, visibleFrame.width - margin * 2)
            let maxHeight = max(browseMinSize.height, visibleFrame.height - margin * 2)
            let minWidth = min(browseMinSize.width, maxWidth)
            let minHeight = min(browseMinSize.height, maxHeight)
            return CGSize(
                width: min(max(size.width, minWidth), maxWidth),
                height: min(max(size.height, minHeight), maxHeight)
            )
        }
    }

    /// Validates that a status-item screen rect has actually been placed by WindowServer
    /// in the top menu bar rather than sitting uninitialized at `(0, 0)`.
    public static func isValidMenuBarAnchor(_ rect: CGRect, screens: [CGRect]) -> Bool {
        guard rect.width > 1, rect.height > 1 else { return false }
        guard !(rect.origin.x == 0 && rect.origin.y == 0) else { return false }
        if screens.isEmpty {
            return rect.minY > 100
        }
        return screens.contains { screenFrame in
            rect.midX >= screenFrame.minX - 4 &&
            rect.midX <= screenFrame.maxX + 4 &&
            rect.maxY >= screenFrame.maxY - 64 &&
            rect.minY <= screenFrame.maxY + 4
        }
    }

    /// Converts an AppKit screen-space rect into SwiftUI top-left local coordinates within a stage frame.
    public static func localRect(of rect: CGRect, inside stageFrame: CGRect) -> CGRect {
        CGRect(
            x: rect.minX - stageFrame.minX,
            y: stageFrame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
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
    public var onMinimizePressed: (() -> Void)?

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .fullSizeContentView, .resizable],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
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

    /// Relaxes size constraints before a programmatic frame morph so AppKit never
    /// synchronously snaps the panel before the animation begins.
    public func unlockBoundsForMorph() {
        let minAllowed = CGSize(width: 200, height: 200)
        let maxAllowed = CGSize(width: 10000, height: 10000)
        minSize = minAllowed
        contentMinSize = minAllowed
        maxSize = maxAllowed
        contentMaxSize = maxAllowed
    }

    public func configureMode(_ mode: PlayerViewMode, visibleFrame: CGRect? = nil) {
        switch mode {
        case .mini:
            // Keep `.resizable` in styleMask permanently to avoid WindowServer style reconfiguration
            // stalls when switching Mini <-> Browse; locking min/max sizes prevents user resizing in Mini mode.
            minSize = mode.panelSize
            contentMinSize = mode.panelSize
            maxSize = mode.panelSize
            contentMaxSize = mode.panelSize
        case .browse:
            let screenBounds = visibleFrame
                ?? screen?.visibleFrame
                ?? NSScreen.main?.visibleFrame
                ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
            let maxAllowed = CGSize(
                width: max(PanelGeometry.browseMinSize.width, screenBounds.width - 20),
                height: max(PanelGeometry.browseMinSize.height, screenBounds.height - 20)
            )
            minSize = PanelGeometry.browseMinSize
            contentMinSize = PanelGeometry.browseMinSize
            maxSize = maxAllowed
            contentMaxSize = maxAllowed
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

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, let chars = event.charactersIgnoringModifiers?.lowercased() {
            if chars == "m" || chars == "w" {
                onMinimizePressed?()
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Smoothly reveals the panel sliding gently down from the menu bar with fade-in.
    public func presentAnimated(
        to targetFrame: NSRect,
        slideDistance: CGFloat = 10,
        completion: (() -> Void)? = nil
    ) {
        let startFrame = targetFrame.offsetBy(dx: 0, dy: slideDistance)
        setFrame(startFrame, display: true)
        alphaValue = 0.0
        makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
            ctx.allowsImplicitAnimation = true
            animator().setFrame(targetFrame, display: true)
            animator().alphaValue = 1.0
        }, completionHandler: {
            Task { @MainActor in
                completion?()
            }
        })
    }

    /// Smoothly tucks the panel back up toward the menu bar with fade-out.
    public func dismissAnimated(
        slideDistance: CGFloat = 10,
        completion: @escaping @MainActor () -> Void
    ) {
        let endFrame = frame.offsetBy(dx: 0, dy: slideDistance)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 0.85, 1.0)
            ctx.allowsImplicitAnimation = true
            animator().setFrame(endFrame, display: true)
            animator().alphaValue = 0.0
        }, completionHandler: {
            Task { @MainActor in
                completion()
            }
        })
    }

    public func morphFrame(
        to targetFrame: NSRect,
        animated: Bool,
        completion: (@MainActor () -> Void)? = nil
    ) {
        if animated {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.24
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                ctx.allowsImplicitAnimation = true
                animator().setFrame(targetFrame, display: false)
            }, completionHandler: {
                Task { @MainActor in
                    completion?()
                }
            })
        } else {
            setFrame(targetFrame, display: true)
            completion?()
        }
    }
}
