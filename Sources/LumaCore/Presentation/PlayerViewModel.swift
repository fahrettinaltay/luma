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
    @Published public var cardActivationTarget: ActivationTargetMode {
        didSet {
            preferences.cardActivationTarget = cardActivationTarget
        }
    }

    @Published public var isScrubbing: Bool = false
    @Published public var scrubTime: Double = 0
    @Published public var isMorphingWindow: Bool = false
    @Published public var targetBrowseContentSize: CGSize?
    @Published public private(set) var feedbackToast: String?
    @Published public private(set) var shufflePulseActive: Bool = false
    @Published public private(set) var availableUpdate: ReleaseInfo?

    public var onViewModeChanged: ((PlayerViewMode) -> Void)?
    public var onPinStateChanged: ((Bool) -> Void)?
    public var onMenuBarDisplayChanged: (() -> Void)?
    public var onMinimizeRequested: (() -> Void)?
    public var onQuitRequested: (() -> Void)?
    public var onCheckForUpdatesRequested: (() -> Void)?

    private let engine: MusicPlayerControlling
    private let preferences: PreferencesStoring
    private let loginItems: LoginItemManaging
    private let artworkLoader: ArtworkLoader
    private let nowPlaying: NowPlayingCoordinator?
    private var artworkTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var lastLoadedArtworkURL: String?

    /// Short optimistic lock timestamps so in-flight JS polls never flicker buttons back after a click.
    private var optimisticPlayUntil: Date = .distantPast
    private var optimisticLikeUntil: Date = .distantPast
    private var optimisticRepeatUntil: Date = .distantPast
    private var optimisticMuteUntil: Date = .distantPast
    private var optimisticVolumeUntil: Date = .distantPast
    private var optimisticSeekUntil: Date = .distantPast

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
        self.cardActivationTarget = preferences.cardActivationTarget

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

    public func play() {
        optimisticPlayUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(isPlaying: true)
        engine.play()
    }

    public func pause() {
        optimisticPlayUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(isPlaying: false)
        engine.pause()
    }

    public func playPause() {
        optimisticPlayUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(isPlaying: !state.isPlaying)
        engine.playPause()
    }

    public func nextTrack() {
        optimisticPlayUntil = .distantPast
        optimisticSeekUntil = .distantPast
        optimisticLikeUntil = .distantPast
        engine.nextTrack()
    }

    public func previousTrack() {
        optimisticPlayUntil = .distantPast
        optimisticSeekUntil = .distantPast
        optimisticLikeUntil = .distantPast
        engine.previousTrack()
    }

    public func toggleLike() {
        optimisticLikeUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(isLiked: !state.isLiked)
        engine.toggleLike()
    }

    public func toggleShuffle() {
        engine.toggleShuffle()
        triggerShuffleFeedback()
    }

    public func cycleRepeat() {
        let nextMode: RepeatMode
        switch state.repeatMode {
        case .off: nextMode = .all
        case .all: nextMode = .one
        case .one: nextMode = .off
        }
        optimisticRepeatUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(repeatMode: nextMode)
        engine.cycleRepeat()
    }

    public func toggleMute() {
        optimisticMuteUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(isMuted: !state.isMuted)
        engine.toggleMute()
    }

    public func reloadWeb() { engine.reload() }

    private func triggerShuffleFeedback() {
        toastTask?.cancel()
        shufflePulseActive = true
        feedbackToast = "Queue Shuffled"

        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            self?.shufflePulseActive = false
            self?.feedbackToast = nil
        }
    }

    public func setVolume(_ volume: Double) {
        let clamped = min(max(volume, 0), 1)
        optimisticVolumeUntil = Date().addingTimeInterval(0.45)
        optimisticMuteUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(volume: clamped, isMuted: clamped == 0)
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
        optimisticSeekUntil = Date().addingTimeInterval(0.45)
        mutateStateLocally(currentTime: target)
        engine.seek(to: target)
    }

    public func openBrowseHome() {
        viewMode = .browse
        engine.openHome()
    }

    public func openBrowseSearch() {
        viewMode = .browse
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.engine.openSearch()
        }
    }

    public func toggleMode() {
        viewMode = (viewMode == .mini) ? .browse : .mini
    }

    /// Resolves which view mode should be shown when Luma is activated externally
    /// (e.g., clicking the macOS Control Center / Live Activity Now Playing card).
    public func resolveExternalActivationMode() -> PlayerViewMode {
        switch cardActivationTarget {
        case .lastUsed: return viewMode
        case .mini: return .mini
        case .browse: return .browse
        }
    }

    public func prepareForExternalActivation() {
        let target = resolveExternalActivationMode()
        if viewMode != target {
            viewMode = target
        }
    }

    public func togglePin() {
        isPinned.toggle()
    }

    public func minimizeToMenuBar() {
        onMinimizeRequested?()
    }

    public func requestQuit() {
        onQuitRequested?()
    }

    public func checkForUpdates() {
        onCheckForUpdatesRequested?()
    }

    public func setAvailableUpdate(_ release: ReleaseInfo?) {
        availableUpdate = release
    }

    // MARK: - State Handling

    private func mutateStateLocally(
        isPlaying: Bool? = nil,
        currentTime: Double? = nil,
        volume: Double? = nil,
        isMuted: Bool? = nil,
        isLiked: Bool? = nil,
        repeatMode: RepeatMode? = nil
    ) {
        let updated = PlaybackState(
            title: state.title,
            artist: state.artist,
            album: state.album,
            artworkURL: state.artworkURL,
            isPlaying: isPlaying ?? state.isPlaying,
            currentTime: currentTime ?? state.currentTime,
            duration: state.duration,
            volume: volume ?? state.volume,
            isMuted: isMuted ?? state.isMuted,
            isLiked: isLiked ?? state.isLiked,
            isShuffled: state.isShuffled,
            repeatMode: repeatMode ?? state.repeatMode
        )
        let playingChanged = updated.isPlaying != state.isPlaying
        state = updated
        if playingChanged {
            onMenuBarDisplayChanged?()
        }
        nowPlaying?.update(state: updated, artworkImage: artworkImage)
    }

    private func applyState(_ incoming: PlaybackState) {
        let now = Date()
        let trackChanged = incoming.title != state.title || incoming.artist != state.artist
        let reconciled = PlaybackState(
            title: incoming.title,
            artist: incoming.artist,
            album: incoming.album,
            artworkURL: incoming.artworkURL,
            isPlaying: (!trackChanged && now < optimisticPlayUntil) ? state.isPlaying : incoming.isPlaying,
            currentTime: (!trackChanged && now < optimisticSeekUntil) ? state.currentTime : incoming.currentTime,
            duration: incoming.duration,
            volume: now < optimisticVolumeUntil ? state.volume : incoming.volume,
            isMuted: now < optimisticMuteUntil ? state.isMuted : incoming.isMuted,
            isLiked: (!trackChanged && now < optimisticLikeUntil) ? state.isLiked : incoming.isLiked,
            isShuffled: incoming.isShuffled,
            repeatMode: now < optimisticRepeatUntil ? state.repeatMode : incoming.repeatMode
        )

        let previousTitle = state.title
        let previousArtist = state.artist
        let previousPlaying = state.isPlaying
        let previousArtwork = state.artworkURL

        state = reconciled
        if !isScrubbing {
            scrubTime = reconciled.currentTime
        }

        if reconciled.title != previousTitle || reconciled.artist != previousArtist || reconciled.isPlaying != previousPlaying {
            onMenuBarDisplayChanged?()
        }

        if reconciled.artworkURL != previousArtwork {
            loadArtworkIfNeeded(urlString: reconciled.artworkURL)
        }

        nowPlaying?.update(state: reconciled, artworkImage: artworkImage)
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
