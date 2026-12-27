import AppKit
import SwiftUI
import WebKit

/// Coordinates Luma's lifecycle, floating/anchored panel window, menu bar status item,
/// and global outside-click dismissal.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let viewModel: PlayerViewModel
    private let preferences: PreferencesStoring
    private let webView: WKWebView?
    private let openOnLaunch: Bool
    private let updateChecker: UpdateChecker

    private var panel: LumaPanelWindow?
    private var statusBarController: StatusBarController?
    private var globalClickMonitor: Any?
    private var isPanelPresented = false
    private var isContextMenuOpen = false
    private var hasCompletedInitialLaunch = false
    private var lastHiddenAt: Date = .distantPast
    private var presentationToken = 0
    private var morphToken = 0

    public init(
        viewModel: PlayerViewModel,
        preferences: PreferencesStoring,
        webView: WKWebView?,
        openOnLaunch: Bool = true,
        updateChecker: UpdateChecker? = nil
    ) {
        self.viewModel = viewModel
        self.preferences = preferences
        self.webView = webView
        self.openOnLaunch = openOnLaunch
        self.updateChecker = updateChecker ?? UpdateChecker()
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        setupPanel()
        setupStatusBar()
        bindViewModel()
        updateChecker.onUpdateStateChanged = { [weak self] release in
            self?.viewModel.setAvailableUpdate(release)
        }
        updateChecker.startPeriodicChecks()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        if openOnLaunch {
            openOnLaunchWhenAnchorReady(attemptsRemaining: 6)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.hasCompletedInitialLaunch = true
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        handleExternalActivation()
        return true
    }

    public func applicationDidBecomeActive(_ notification: Notification) {
        guard hasCompletedInitialLaunch,
              !isPanelPresented,
              !isContextMenuOpen,
              NSApp.modalWindow == nil,
              Date().timeIntervalSince(lastHiddenAt) > 0.45
        else { return }
        handleExternalActivation()
    }

    /// Opens or focuses Luma when activated from the macOS Control Center / Live Activity Now Playing card
    /// or Spotlight, switching to the user's configured Mini or Browse target mode.
    public func handleExternalActivation() {
        viewModel.prepareForExternalActivation()
        if isPanelPresented {
            NSApp.activate(ignoringOtherApps: true)
            panel?.makeKeyAndOrderFront(nil)
        } else {
            showPanel(animated: true)
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        removeGlobalClickMonitor()
        NotificationCenter.default.removeObserver(self)
    }

    private func openOnLaunchWhenAnchorReady(attemptsRemaining: Int) {
        if statusBarController?.anchorRectInScreen != nil || attemptsRemaining <= 0 {
            showPanel()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.openOnLaunchWhenAnchorReady(attemptsRemaining: attemptsRemaining - 1)
        }
    }

    // MARK: - Setup

    private func setupPanel() {
        let initialSize = viewModel.viewMode.panelSize
        let panel = LumaPanelWindow(contentRect: NSRect(origin: .zero, size: initialSize))
        panel.delegate = self
        panel.configurePinState(viewModel.isPinned)
        panel.configureMode(viewModel.viewMode)
        panel.onEscapePressed = { [weak self] in
            guard let self, !self.viewModel.isPinned else { return }
            self.hidePanel(animated: true)
        }
        panel.onMinimizePressed = { [weak self] in
            self?.hidePanel(animated: true)
        }

        let rootView = LumaPopoverView(viewModel: viewModel, webView: webView)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.wantsLayer = true
        hostingView.layer?.cornerRadius = 18
        hostingView.layer?.cornerCurve = .continuous
        hostingView.layer?.masksToBounds = true
        hostingView.frame = NSRect(origin: .zero, size: initialSize)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView

        self.panel = panel
    }

    private func setupStatusBar() {
        statusBarController = StatusBarController(
            viewModel: viewModel,
            onTogglePanel: { [weak self] in
                self?.togglePanel()
            },
            onContextMenuStateChanged: { [weak self] open in
                self?.isContextMenuOpen = open
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
    }

    private func bindViewModel() {
        viewModel.onViewModeChanged = { [weak self] mode in
            self?.resizePanel(for: mode, animated: true)
        }

        viewModel.onPinStateChanged = { [weak self] pinned in
            guard let self else { return }
            self.panel?.configurePinState(pinned)
            if pinned {
                self.removeGlobalClickMonitor()
                if let frame = self.panel?.frame {
                    self.preferences.lastFloatingOrigin = frame.origin
                }
            } else if self.isPanelPresented {
                self.installGlobalClickMonitor()
            }
        }

        viewModel.onMenuBarDisplayChanged = { [weak self] in
            self?.statusBarController?.updateAppearance()
        }

        viewModel.onMinimizeRequested = { [weak self] in
            self?.hidePanel(animated: true)
        }

        viewModel.onQuitRequested = {
            NSApp.terminate(nil)
        }

        viewModel.onCheckForUpdatesRequested = { [weak self] in
            self?.updateChecker.checkForUpdates(userInitiated: true)
        }
    }

    // MARK: - Panel Visibility & Positioning

    public func togglePanel() {
        if isPanelPresented {
            hidePanel(animated: true)
        } else {
            showPanel(animated: true)
        }
    }

    public func showPanel(animated: Bool = true) {
        guard let panel else { return }
        presentationToken += 1
        isPanelPresented = true

        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let targetSize = resolvedSize(for: viewModel.viewMode, visibleFrame: visibleFrame)
        let targetFrame = computeInitialFrame(for: targetSize)

        panel.configureMode(viewModel.viewMode, visibleFrame: visibleFrame)
        NSApp.activate(ignoringOtherApps: true)

        if animated {
            panel.presentAnimated(to: targetFrame)
        } else {
            panel.alphaValue = 1.0
            panel.setFrame(targetFrame, display: true)
            panel.makeKeyAndOrderFront(nil)
        }

        if !viewModel.isPinned {
            installGlobalClickMonitor()
        }
    }

    public func hidePanel(animated: Bool = true) {
        guard let panel else { return }
        guard isPanelPresented || panel.isVisible else { return }

        presentationToken += 1
        let token = presentationToken
        isPanelPresented = false
        lastHiddenAt = Date()
        removeGlobalClickMonitor()

        if animated {
            panel.dismissAnimated { [weak self, weak panel] in
                guard let self, let panel, token == self.presentationToken else { return }
                panel.orderOut(nil)
                panel.alphaValue = 1.0
            }
        } else {
            panel.orderOut(nil)
            panel.alphaValue = 1.0
        }
    }

    private func resolvedSize(for mode: PlayerViewMode, visibleFrame: CGRect) -> CGSize {
        switch mode {
        case .mini:
            return mode.panelSize
        case .browse:
            let preferred = preferences.lastBrowseSize ?? mode.panelSize
            return PanelGeometry.clampResize(size: preferred, mode: .browse, visibleFrame: visibleFrame)
        }
    }

    private func resizePanel(for mode: PlayerViewMode, animated: Bool) {
        guard let panel else { return }
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let targetSize = resolvedSize(for: mode, visibleFrame: visibleFrame)

        let targetFrame: CGRect
        if !viewModel.isPinned, let anchor = statusBarController?.anchorRectInScreen {
            targetFrame = PanelGeometry.anchoredFrame(
                size: targetSize,
                under: anchor,
                visibleFrame: visibleFrame
            )
        } else {
            targetFrame = PanelGeometry.resizedPreservingTopEdge(
                currentFrame: panel.frame,
                newSize: targetSize,
                visibleFrame: visibleFrame
            )
        }

        morphToken += 1
        let token = morphToken
        let shouldAnimate = animated && isPanelPresented && panel.isVisible

        if mode == .browse {
            // Pre-size WKWebView to exact post-topBar height (45pt header) before expanding
            // so zero secondary WebKit reflow happens when the morph completes.
            viewModel.targetBrowseContentSize = CGSize(
                width: targetSize.width,
                height: max(420, targetSize.height - 45)
            )
        }

        if shouldAnimate {
            viewModel.isMorphingWindow = true
        }
        panel.unlockBoundsForMorph()
        panel.morphFrame(to: targetFrame, animated: shouldAnimate) { [weak self, weak panel] in
            guard let self, let panel, token == self.morphToken else { return }
            panel.configureMode(mode, visibleFrame: visibleFrame)
            panel.invalidateShadow()
            self.viewModel.isMorphingWindow = false
        }
    }

    private func computeInitialFrame(for size: CGSize) -> CGRect {
        let anchor = statusBarController?.anchorRectInScreen
        let targetScreen = anchor.flatMap { rect in
            NSScreen.screens.first { $0.frame.intersects(rect) }
        } ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)

        if viewModel.isPinned, let savedOrigin = preferences.lastFloatingOrigin {
            return PanelGeometry.clamp(
                frame: CGRect(origin: savedOrigin, size: size),
                within: visibleFrame
            )
        }

        if let anchor {
            return PanelGeometry.anchoredFrame(
                size: size,
                under: anchor,
                visibleFrame: visibleFrame
            )
        }

        return CGRect(
            x: visibleFrame.maxX - size.width - 16,
            y: visibleFrame.maxY - size.height - 16,
            width: size.width,
            height: size.height
        )
    }

    // MARK: - NSWindowDelegate & Screen Changes

    public func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        let visibleFrame = (sender.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        return PanelGeometry.clampResize(
            size: frameSize,
            mode: viewModel.viewMode,
            visibleFrame: visibleFrame
        )
    }

    public func windowDidResize(_ notification: Notification) {
        guard !viewModel.isMorphingWindow,
              viewModel.viewMode == .browse,
              let size = panel?.frame.size else { return }
        guard size.width >= PanelGeometry.browseMinSize.width,
              size.height >= PanelGeometry.browseMinSize.height
        else { return }
        preferences.lastBrowseSize = size
    }

    public func windowDidMove(_ notification: Notification) {
        guard viewModel.isPinned, let origin = panel?.frame.origin else { return }
        preferences.lastFloatingOrigin = origin
    }

    @objc private func handleScreenParametersChanged() {
        guard let panel, panel.isVisible else { return }
        let visibleFrame = (panel.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        panel.configureMode(viewModel.viewMode, visibleFrame: visibleFrame)
        let clamped = PanelGeometry.clamp(frame: panel.frame, within: visibleFrame)
        panel.setFrame(clamped, display: true)
    }

    // MARK: - Outside Click Dismissal

    private func installGlobalClickMonitor() {
        removeGlobalClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.viewModel.isPinned else { return }
                let clickPoint = NSEvent.mouseLocation
                if let panelFrame = self.panel?.frame, panelFrame.contains(clickPoint) {
                    return
                }
                if let anchorRect = self.statusBarController?.anchorRectInScreen, anchorRect.contains(clickPoint) {
                    return
                }
                self.hidePanel()
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }
}
