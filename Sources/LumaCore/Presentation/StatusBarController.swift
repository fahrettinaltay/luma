import AppKit

/// Controls Luma's macOS menu bar item (left-click toggles panel, right-click opens quick playback menu).
@MainActor
public final class StatusBarController: NSObject {
    public let statusItem: NSStatusItem
    private let viewModel: PlayerViewModel
    private let onTogglePanel: () -> Void
    private let onContextMenuStateChanged: ((Bool) -> Void)?
    private let onQuit: () -> Void

    public init(
        viewModel: PlayerViewModel,
        onTogglePanel: @escaping () -> Void,
        onContextMenuStateChanged: ((Bool) -> Void)? = nil,
        onQuit: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onTogglePanel = onTogglePanel
        self.onContextMenuStateChanged = onContextMenuStateChanged
        self.onQuit = onQuit
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem.autosaveName = "com.fahrettinaltay.luma.statusitem"
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }

        updateAppearance()
    }

    public var anchorRectInScreen: CGRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        let screenFrames = NSScreen.screens.map(\.frame)
        guard PanelGeometry.isValidMenuBarAnchor(rect, screens: screenFrames) else {
            return nil
        }
        return rect
    }

    public func updateAppearance() {
        guard let button = statusItem.button else { return }

        let symbolName = viewModel.state.isPlaying ? "waveform" : "music.note"
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Luma")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image

        if let label = viewModel.menuBarTitle {
            statusItem.length = NSStatusItem.variableLength
            button.imagePosition = .imageLeading
            button.title = " \(label)"
            button.toolTip = "\(viewModel.state.title) — \(viewModel.state.artist)"
        } else {
            statusItem.length = NSStatusItem.squareLength
            button.imagePosition = .imageOnly
            button.title = ""
            button.toolTip = viewModel.state.hasTrack
                ? "\(viewModel.state.title) — \(viewModel.state.artist)"
                : "Luma — YouTube Music"
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            onTogglePanel()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu()
        } else {
            onTogglePanel()
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()

        let brandItem = NSMenuItem(title: AppMetadata.brandTitle, action: #selector(handleOpenGitHub), keyEquivalent: "")
        brandItem.target = self
        menu.addItem(brandItem)

        if viewModel.state.hasTrack {
            let trackItem = NSMenuItem(
                title: "♫ \(viewModel.state.title) — \(viewModel.state.artist)",
                action: nil,
                keyEquivalent: ""
            )
            trackItem.isEnabled = false
            menu.addItem(trackItem)
        }
        menu.addItem(.separator())

        let playTitle = viewModel.state.isPlaying ? "Pause" : "Play"
        let playItem = NSMenuItem(title: playTitle, action: #selector(handlePlayPause), keyEquivalent: "")
        playItem.target = self
        menu.addItem(playItem)

        let nextItem = NSMenuItem(title: "Next Track", action: #selector(handleNext), keyEquivalent: "")
        nextItem.target = self
        menu.addItem(nextItem)

        let prevItem = NSMenuItem(title: "Previous Track", action: #selector(handlePrevious), keyEquivalent: "")
        prevItem.target = self
        menu.addItem(prevItem)

        menu.addItem(.separator())

        let modeTitle = viewModel.viewMode == .mini ? "Switch to Browse Mode" : "Switch to Mini-Player"
        let modeItem = NSMenuItem(title: modeTitle, action: #selector(handleToggleMode), keyEquivalent: "")
        modeItem.target = self
        menu.addItem(modeItem)

        let pinItem = NSMenuItem(title: "Pin Floating Mini-Player", action: #selector(handleTogglePin), keyEquivalent: "")
        pinItem.state = viewModel.isPinned ? .on : .off
        pinItem.target = self
        menu.addItem(pinItem)

        let labelItem = NSMenuItem(title: "Show Song in Menu Bar", action: #selector(handleToggleMenuBarLabel), keyEquivalent: "")
        labelItem.state = viewModel.showTrackInMenuBar ? .on : .off
        labelItem.target = self
        menu.addItem(labelItem)

        let cardTargetItem = NSMenuItem(title: "Now Playing Card Opens", action: nil, keyEquivalent: "")
        let cardSubmenu = NSMenu()
        for target in ActivationTargetMode.allCases {
            let item = NSMenuItem(
                title: target.displayName,
                action: #selector(handleSelectCardTarget(_:)),
                keyEquivalent: ""
            )
            item.representedObject = target.rawValue
            item.state = viewModel.cardActivationTarget == target ? .on : .off
            item.target = self
            cardSubmenu.addItem(item)
        }
        cardTargetItem.submenu = cardSubmenu
        menu.addItem(cardTargetItem)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(handleToggleLogin), keyEquivalent: "")
        loginItem.state = viewModel.launchAtLogin ? .on : .off
        loginItem.target = self
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let updateTitle = viewModel.availableUpdate.map { "✨ Update Available (\($0.tagName))…" } ?? "Check for Updates…"
        let updateItem = NSMenuItem(title: updateTitle, action: #selector(handleCheckUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        let sponsorItem = NSMenuItem(title: "💖 Sponsor on GitHub", action: #selector(handleOpenSponsors), keyEquivalent: "")
        sponsorItem.target = self
        menu.addItem(sponsorItem)

        let supportItem = NSMenuItem(title: "☕ Buy Me a Coffee", action: #selector(handleOpenSupport), keyEquivalent: "")
        supportItem.target = self
        menu.addItem(supportItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Luma", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        onContextMenuStateChanged?(true)
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
        DispatchQueue.main.async { [weak self] in
            self?.onContextMenuStateChanged?(false)
        }
    }

    @objc private func handleSelectCardTarget(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let target = ActivationTargetMode(rawValue: raw) else { return }
        viewModel.cardActivationTarget = target
    }

    @objc private func handleOpenGitHub() { NSWorkspace.shared.open(AppMetadata.githubRepoURL) }
    @objc private func handleCheckUpdates() { viewModel.checkForUpdates() }
    @objc private func handleOpenSponsors() { NSWorkspace.shared.open(AppMetadata.githubSponsorsURL) }
    @objc private func handleOpenSupport() { NSWorkspace.shared.open(AppMetadata.buyMeACoffeeURL) }
    @objc private func handlePlayPause() { viewModel.playPause() }
    @objc private func handleNext() { viewModel.nextTrack() }
    @objc private func handlePrevious() { viewModel.previousTrack() }
    @objc private func handleToggleMode() { viewModel.toggleMode() }
    @objc private func handleTogglePin() { viewModel.togglePin() }
    @objc private func handleToggleMenuBarLabel() { viewModel.showTrackInMenuBar.toggle() }
    @objc private func handleToggleLogin() { viewModel.launchAtLogin.toggle() }
    @objc private func handleQuit() { onQuit() }
}
