import CoreGraphics
import Foundation
import Testing
@testable import LumaCore

private final class StubLoginItemManager: LoginItemManaging {
    var isEnabled: Bool
    init(isEnabled: Bool = false) { self.isEnabled = isEnabled }
    func setEnabled(_ enabled: Bool) { isEnabled = enabled }
}

@Suite("Luma Core Domain & Formatting")
struct PlaybackStateTests {
    @Test("Upgrades low-res YouTube thumbnail URLs to high-res Retina artwork")
    func upgradesArtworkURL() {
        let lowRes = "https://lh3.googleusercontent.com/abc123=w60-h60-l90-rj"
        let upgraded = PlaybackState.upgradedArtworkURL(lowRes)
        #expect(upgraded == "https://lh3.googleusercontent.com/abc123=w544-h544-l90-rj")

        let unrelated = "https://example.com/cover.jpg"
        #expect(PlaybackState.upgradedArtworkURL(unrelated) == unrelated)
        #expect(PlaybackState.upgradedArtworkURL(nil) == nil)
    }

    @Test("Computes clamped progress safely for zero, negative, and NaN durations")
    func progressClamping() {
        let zero = PlaybackState(title: "Test", currentTime: 10, duration: 0)
        #expect(zero.progress == 0)

        let nan = PlaybackState(title: "Test", currentTime: .nan, duration: 200)
        #expect(nan.progress == 0)

        let mid = PlaybackState(title: "Test", currentTime: 50, duration: 200)
        #expect(mid.progress == 0.25)

        let over = PlaybackState(title: "Test", currentTime: 250, duration: 200)
        #expect(over.progress == 1.0)
    }

    @Test("Formats menu bar label cleanly with truncation")
    func menuBarLabelFormatting() {
        let empty = PlaybackState.empty
        #expect(empty.menuBarLabel() == nil)

        let short = PlaybackState(title: "Nightcall", artist: "Kavinsky")
        #expect(short.menuBarLabel(maxLength: 26) == "Nightcall · Kavinsky")

        let long = PlaybackState(title: "A Very Long Song Title Indeed", artist: "Famous Artist Name")
        let label = long.menuBarLabel(maxLength: 16)
        #expect(label != nil)
        #expect(label!.count == 16)
        #expect(label!.hasSuffix("…"))
    }

    @Test("Formats playback durations including hours and invalid values")
    func timeFormatting() {
        #expect(TimeFormatting.format(0) == "0:00")
        #expect(TimeFormatting.format(65) == "1:05")
        #expect(TimeFormatting.format(3661) == "1:01:01")
        #expect(TimeFormatting.format(-5) == "0:00")
        #expect(TimeFormatting.format(.nan) == "0:00")
    }
}

@Suite("Panel Geometry & Ambient Color")
struct GeometryAndColorTests {
    @Test("Anchors panel centered under menu bar item and clamps to right screen edge")
    func anchoredFrameClamping() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let anchorNearRightEdge = CGRect(x: 1380, y: 875, width: 32, height: 24)
        let frame = PanelGeometry.anchoredFrame(
            size: PlayerViewMode.mini.panelSize,
            under: anchorNearRightEdge,
            visibleFrame: screen
        )

        #expect(frame.width == 356)
        #expect(frame.height == 456)
        #expect(frame.maxX <= screen.maxX - 10)
        #expect(frame.minX >= screen.minX + 10)
        #expect(frame.maxY <= screen.maxY - 10)
    }

    @Test("Preserves top edge and clamps inside bounds when morphing Mini to Browse")
    func resizePreservesTopEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let current = CGRect(x: 500, y: 400, width: 344, height: 420) // maxY = 820
        let resized = PanelGeometry.resizedPreservingTopEdge(
            currentFrame: current,
            newSize: PlayerViewMode.browse.panelSize,
            visibleFrame: screen
        )

        #expect(resized.width == 980)
        #expect(resized.height == 680)
        #expect(abs(resized.maxY - current.maxY) < 0.5)
        #expect(resized.minY >= screen.minY + 10)

        let compactScreen = CGRect(x: 0, y: 0, width: 900, height: 600)
        let fitted = PanelGeometry.clamp(
            frame: CGRect(origin: .zero, size: PlayerViewMode.browse.panelSize),
            within: compactScreen,
            margin: 10
        )
        #expect(fitted.width == 880)
        #expect(fitted.height == 580)
    }

    @Test("Prevents razor-thin Browse resizing and clamps oversized dimensions to screen")
    func clampResizeEnforcesMinAndMaxBounds() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)

        let tooThin = PanelGeometry.clampResize(
            size: CGSize(width: 40, height: 120),
            mode: .browse,
            visibleFrame: screen
        )
        #expect(tooThin.width == PanelGeometry.browseMinSize.width)
        #expect(tooThin.height == PanelGeometry.browseMinSize.height)

        let tooLarge = PanelGeometry.clampResize(
            size: CGSize(width: 2400, height: 1600),
            mode: .browse,
            visibleFrame: screen
        )
        #expect(tooLarge.width == screen.width - 20)
        #expect(tooLarge.height == screen.height - 20)

        let miniLocked = PanelGeometry.clampResize(
            size: CGSize(width: 800, height: 800),
            mode: .mini,
            visibleFrame: screen
        )
        #expect(miniLocked == PlayerViewMode.mini.panelSize)
    }

    @Test("Rejects uninitialized (0, 0) status bar anchor rects on cold launch")
    func validatesMenuBarAnchor() {
        let primary = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(!PanelGeometry.isValidMenuBarAnchor(CGRect(x: 0, y: 0, width: 24, height: 24), screens: [primary]))
        #expect(PanelGeometry.isValidMenuBarAnchor(CGRect(x: 1180, y: 952, width: 28, height: 24), screens: [primary]))
    }

    @Test("Maps AppKit screen frames to exact SwiftUI top-left stage coordinates")
    func stageLocalCoordinateMapping() {
        let mini = CGRect(x: 1074, y: 409, width: 356, height: 456)
        let browse = CGRect(x: 450, y: 185, width: 980, height: 680)
        let stage = mini.union(browse)

        let miniLocal = PanelGeometry.localRect(of: mini, inside: stage)
        #expect(miniLocal == CGRect(x: 624, y: 0, width: 356, height: 456))

        let browseLocal = PanelGeometry.localRect(of: browse, inside: stage)
        #expect(browseLocal == CGRect(x: 0, y: 0, width: 980, height: 680))
    }

    @Test("Persists and restores custom Browse size in preferences store")
    func persistsCustomBrowseSize() {
        let suiteName = "luma.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        #expect(store.lastBrowseSize == nil)

        store.lastBrowseSize = CGSize(width: 1120, height: 740)
        #expect(store.lastBrowseSize == CGSize(width: 1120, height: 740))

        store.lastBrowseSize = nil
        #expect(store.lastBrowseSize == nil)

        #expect(store.cardActivationTarget == .lastUsed)
        store.cardActivationTarget = .browse
        #expect(store.cardActivationTarget == .browse)
        store.cardActivationTarget = .mini
        #expect(store.cardActivationTarget == .mini)
    }

    @Test("Compares semantic versions and parses GitHub release payloads accurately")
    func semVerAndReleaseParsing() throws {
        #expect(SemVer.isNewer("v1.0.1", than: "1.0.0"))
        #expect(SemVer.isNewer("v1.10.0", than: "1.2.9"))
        #expect(!SemVer.isNewer("v1.0.0", than: "1.0.0"))
        #expect(!SemVer.isNewer("v0.9.9", than: "1.0.0"))

        let json = """
        {"tag_name":"v1.2.0","html_url":"https://github.com/fahrettinaltay/luma/releases/tag/v1.2.0","body":"Faster Browse resize","assets":[{"name":"Luma-v1.2.0.zip","browser_download_url":"https://github.com/fahrettinaltay/luma/releases/download/v1.2.0/Luma-v1.2.0.zip"}]}
        """.data(using: .utf8)!
        let parsed = try #require(UpdateChecker.parseReleaseJSON(data: json, fallbackURL: AppMetadata.releasesPageURL))
        #expect(parsed.tagName == "v1.2.0")
        #expect(parsed.version == "1.2.0")
        #expect(parsed.releaseNotes == "Faster Browse resize")
        #expect(parsed.zipAssetURL?.lastPathComponent == "Luma-v1.2.0.zip")
    }

    @Test("Boosts dark or grayscale colors into pleasant ambient glow")
    func ambientColorBoost() {
        let gray = AmbientColor(red: 0.2, green: 0.2, blue: 0.2).boostedForAmbientGlow()
        #expect(gray.blue > gray.red)

        let mutedRed = AmbientColor(red: 0.25, green: 0.08, blue: 0.10).boostedForAmbientGlow()
        #expect(mutedRed.red > 0.45)
    }

    @Test("LaunchAgentManager creates and removes plist cleanly")
    func launchAgentLifecycle() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("luma-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let plistURL = tempDir.appendingPathComponent("com.fahrettinaltay.luma.plist")
        let manager = LaunchAgentManager(
            plistURL: plistURL,
            executablePathProvider: { "/Applications/Luma.app/Contents/MacOS/Luma" }
        )

        #expect(!manager.isEnabled)
        manager.setEnabled(true)
        #expect(manager.isEnabled)

        let data = try Data(contentsOf: plistURL)
        let dict = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(dict["Label"] as? String == LaunchAgentManager.label)
        #expect(dict["RunAtLoad"] as? Bool == true)

        manager.setEnabled(false)
        #expect(!manager.isEnabled)
    }
}

@Suite("PlayerViewModel Integration")
@MainActor
struct PlayerViewModelTests {
    @Test("Synchronizes playback commands, scrubbing, and preferences")
    func viewModelPlaybackAndPreferences() {
        let engine = DemoMusicEngine(autoTick: false)
        let prefs = InMemoryPreferencesStore(showTrackInMenuBar: true, isPinned: false)
        let login = StubLoginItemManager(isEnabled: false)

        let vm = PlayerViewModel(
            engine: engine,
            preferences: prefs,
            loginItems: login,
            enableNowPlaying: false
        )
        engine.emitCurrentState()

        #expect(vm.state.title == "Midnight City")
        #expect(vm.state.isPlaying == true)
        #expect(vm.menuBarTitle == "Midnight City · M…")

        vm.toggleShuffle()
        #expect(vm.state.isShuffled == true)
        #expect(vm.shufflePulseActive == true)
        #expect(vm.feedbackToast == "Queue Shuffled")

        vm.playPause()
        #expect(vm.state.isPlaying == false)

        // Idempotent explicit pause/play must never double-toggle AirPods/AVRCP commands
        vm.pause()
        #expect(vm.state.isPlaying == false)
        vm.play()
        #expect(vm.state.isPlaying == true)
        vm.play()
        #expect(vm.state.isPlaying == true)

        vm.nextTrack()
        #expect(vm.state.title == "Nightcall")
        #expect(vm.state.isPlaying == true)

        vm.beginScrubbing(at: 120)
        #expect(vm.isScrubbing == true)
        #expect(vm.displayedCurrentTime == 120)
        vm.commitScrubbing(to: 125)
        #expect(vm.isScrubbing == false)
        #expect(vm.state.currentTime == 125)

        vm.toggleLike()
        #expect(vm.state.isLiked == true)

        vm.cycleRepeat() // .off -> .all
        #expect(vm.state.repeatMode == .all)
        vm.cycleRepeat() // .all -> .one
        #expect(vm.state.repeatMode == .one)
        vm.cycleRepeat() // .one -> .off
        #expect(vm.state.repeatMode == .off)

        vm.togglePin()
        #expect(vm.isPinned == true)
        #expect(prefs.isPinned == true)

        vm.showTrackInMenuBar = false
        #expect(vm.menuBarTitle == nil)
        #expect(prefs.showTrackInMenuBar == false)

        vm.launchAtLogin = true
        #expect(login.isEnabled == true)

        vm.openBrowseHome()
        #expect(vm.viewMode == .browse)
        #expect(engine.homeTriggeredCount == 1)

        var minimizeCalls = 0
        vm.onMinimizeRequested = { minimizeCalls += 1 }
        vm.minimizeToMenuBar()
        #expect(minimizeCalls == 1)

        // Ensure early MediaSession guard suppresses 10-second seek buttons in macOS Control Center
        #expect(YouTubeMusicBridgeScript.documentStartSource.contains("seekforward"))
        #expect(YouTubeMusicBridgeScript.documentStartSource.contains("seekbackward"))

        // Verify external activation (e.g. clicking macOS Now Playing card) respects target preference
        vm.viewMode = .mini
        vm.cardActivationTarget = .browse
        vm.prepareForExternalActivation()
        #expect(vm.viewMode == .browse)

        vm.cardActivationTarget = .mini
        vm.prepareForExternalActivation()
        #expect(vm.viewMode == .mini)

        vm.viewMode = .browse
        vm.cardActivationTarget = .lastUsed
        vm.prepareForExternalActivation()
        #expect(vm.viewMode == .browse)
    }
}
