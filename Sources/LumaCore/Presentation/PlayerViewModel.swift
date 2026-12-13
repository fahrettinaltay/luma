import AppKit
import Combine
import Foundation

/// Presentation ViewModel coordinating playback state, dynamic artwork glow, preferences, and system media integration.
@MainActor
public final class PlayerViewModel: ObservableObject {
    @Published public private(set) var state: PlaybackState = .empty
    @Published public var viewMode: PlayerViewMode = .mini {
        didSet {
            if oldValue != viewMode {
                onViewModeChanged?(viewMode)
            }
        }
    }
    @Published public private(set) var isLoadingWeb: Bool = false
    @Published public private(set) var artworkImage: NSImage?
    @Published public private(set) var ambientColor: AmbientColor = .defaultAccent
    @Published public var isPinned: Bool {
        didSet {
            preferences.isPinned = isPinned
            onPinStateChanged?(isPinned)
        }
    }
    @Published public var showTrackInMenuBar: Bool {
        didSet {
            preferences.showTrackInMenuBar = showTrackInMenuBar
            onMenuBarDisplayChanged?()
        }
    }
    @Published public var launchAtLogin: Bool {
        didSet {
            loginItems.setEnabled(launchAtLogin)
        }
    }

    @Published public var isScrubbing: Bool = false
    @Published public var scrubTime: Double = 0
    @Published public private(set) var feedbackToast: String?
    @Published public private(set) var shufflePulseActive: Bool = false

    public var onViewModeChanged: ((PlayerViewMode) -> Void)?
    public var onPinStateChanged: ((Bool) -> Void)?
    public var onMenuBarDisplayChanged: (() -> Void)?
    public var onQuitRequested: (() -> Void)?

    private let engine: MusicPlayerControlling
    private let preferences: PreferencesStoring
    private let loginItems: LoginItemManaging
    private let artworkLoader: ArtworkLoader
    private let nowPlaying: NowPlayingCoordinator?
    private var artworkTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var lastLoadedArtworkURL: String?

    public init(
        engine: MusicPlayerControlling,
        preferences: PreferencesStoring,
        loginItems: LoginItemManaging,
        artworkLoader: ArtworkLoader? = nil,
        enableNowPlaying: Bool = true
    ) {
        self.engine = engine
        self.preferences = preferences
        self.loginItems = loginItems
        self.artworkLoader = artworkLoader ?? ArtworkLoader()
        self.nowPlaying = enableNowPlaying ? NowPlayingCoordinator(engine: engine) : nil
        self.isPinned = preferences.isPinned
        self.showTrackInMenuBar = preferences.showTrackInMenuBar
        self.launchAtLogin = loginItems.isEnabled

        engine.onStateUpdate = { [weak self] newState in
            self?.applyState(newState)
        }
        engine.onLoadingChange = { [weak self] loading in
            self?.isLoadingWeb = loading
        }
    }

    public var displayedCurrentTime: Double {
        isScrubbing ? scrubTime : state.currentTime
    }

    public var displayedProgress: Double {
        guard state.duration > 0 else { return 0 }
        return min(max(displayedCurrentTime / state.duration, 0), 1)
    }

    public var menuBarTitle: String? {
        guard showTrackInMenuBar else { return nil }
        return state.menuBarLabel(maxLength: 18)
    }

    // MARK: - Playback Actions

    public func playPause() { engine.playPause() }
    public func nextTrack() { engine.nextTrack() }
    public func previousTrack() { engine.previousTrack() }
    public func toggleLike() { engine.toggleLike() }

    public func toggleShuffle() {
        engine.toggleShuffle()
        triggerShuffleFeedback()
    }

    public func cycleRepeat() { engine.cycleRepeat() }
    public func toggleMute() { engine.toggleMute() }
    public func reloadWeb() { engine.reload() }

    private func triggerShuffleFeedback() {
        toastTask?.cancel()
        shufflePulseActive = true
        feedbackToast = "Queue Shuffled"

        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            self?.shufflePulseActive = false
            self?.feedbackToast = nil
        }
    }

    public func setVolume(_ volume: Double) {
        let clamped = min(max(volume, 0), 1)
        engine.setVolume(clamped)
    }

    public func beginScrubbing(at seconds: Double) {
        isScrubbing = true
        scrubTime = min(max(seconds, 0), state.duration)
    }

    public func commitScrubbing(to seconds: Double) {
        let target = min(max(seconds, 0), state.duration)
        scrubTime = target
        isScrubbing = false
        engine.seek(to: target)
    }

    public func openBrowseHome() {
        viewMode = .browse
        engine.openHome()
    }

    public func openBrowseSearch() {
        viewMode = .browse
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.engine.openSearch()
        }
    }

    public func toggleMode() {
        viewMode = (viewMode == .mini) ? .browse : .mini
    }

    public func togglePin() {
        isPinned.toggle()
    }

    public func requestQuit() {
        onQuitRequested?()
    }

    // MARK: - State Handling

    private func applyState(_ newState: PlaybackState) {
        let previousTitle = state.title
        let previousArtist = state.artist
        let previousPlaying = state.isPlaying
        let previousArtwork = state.artworkURL

        state = newState
        if !isScrubbing {
            scrubTime = newState.currentTime
        }

        if newState.title != previousTitle || newState.artist != previousArtist || newState.isPlaying != previousPlaying {
            onMenuBarDisplayChanged?()
        }

        if newState.artworkURL != previousArtwork {
            loadArtworkIfNeeded(urlString: newState.artworkURL)
        }

        nowPlaying?.update(state: newState, artworkImage: artworkImage)
    }

    private func loadArtworkIfNeeded(urlString: String?) {
        artworkTask?.cancel()

        guard let urlString, !urlString.isEmpty else {
            lastLoadedArtworkURL = nil
            artworkImage = nil
            ambientColor = .defaultAccent
            return
        }

        if urlString == lastLoadedArtworkURL, artworkImage != nil {
            return
        }

        lastLoadedArtworkURL = urlString
        artworkTask = Task { [weak self] in
            guard let self else { return }
            if let result = await self.artworkLoader.loadArtwork(from: urlString) {
                guard !Task.isCancelled else { return }
                self.artworkImage = result.image
                self.ambientColor = result.accent
                self.nowPlaying?.update(state: self.state, artworkImage: result.image)
            }
        }
    }
}
