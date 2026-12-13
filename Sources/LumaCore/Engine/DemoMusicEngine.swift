import Foundation

/// Deterministic simulated playback engine for `--demo` mode and unit tests.
@MainActor
public final class DemoMusicEngine: MusicPlayerControlling {
    public var onStateUpdate: ((PlaybackState) -> Void)?
    public var onLoadingChange: ((Bool) -> Void)?

    public private(set) var currentIndex: Int = 0
    public private(set) var state: PlaybackState
    public private(set) var searchTriggeredCount = 0
    public private(set) var homeTriggeredCount = 0
    public private(set) var reloadTriggeredCount = 0

    private let playlist: [PlaybackState]
    private var timer: Timer?

    public init(autoTick: Bool = true) {
        self.playlist = [
            PlaybackState(
                title: "Midnight City",
                artist: "M83",
                album: "Hurry Up, We're Dreaming",
                artworkURL: nil,
                isPlaying: true,
                currentTime: 86,
                duration: 243,
                volume: 0.78,
                isMuted: false,
                isLiked: true,
                isShuffled: false,
                repeatMode: .off
            ),
            PlaybackState(
                title: "Nightcall",
                artist: "Kavinsky",
                album: "OutRun",
                artworkURL: nil,
                isPlaying: true,
                currentTime: 42,
                duration: 258,
                volume: 0.78,
                isMuted: false,
                isLiked: false,
                isShuffled: false,
                repeatMode: .all
            ),
            PlaybackState(
                title: "Instant Crush",
                artist: "Daft Punk feat. Julian Casablancas",
                album: "Random Access Memories",
                artworkURL: nil,
                isPlaying: true,
                currentTime: 112,
                duration: 337,
                volume: 0.78,
                isMuted: false,
                isLiked: true,
                isShuffled: true,
                repeatMode: .one
            )
        ]
        self.state = playlist[0]

        if autoTick {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.tick()
                }
            }
        }
    }

    public func emitCurrentState() {
        onStateUpdate?(state)
    }

    private func tick() {
        guard state.isPlaying else { return }
        let nextTime = state.currentTime + 1
        if nextTime >= state.duration {
            nextTrack()
        } else {
            updateState(currentTime: nextTime)
        }
    }

    // MARK: - MusicPlayerControlling

    public func play() {
        if !state.isPlaying {
            updateState(isPlaying: true)
        }
    }

    public func pause() {
        if state.isPlaying {
            updateState(isPlaying: false)
        }
    }

    public func playPause() {
        updateState(isPlaying: !state.isPlaying)
    }

    public func nextTrack() {
        currentIndex = (currentIndex + 1) % playlist.count
        let next = playlist[currentIndex]
        state = PlaybackState(
            title: next.title,
            artist: next.artist,
            album: next.album,
            artworkURL: next.artworkURL,
            isPlaying: true,
            currentTime: 0,
            duration: next.duration,
            volume: state.volume,
            isMuted: state.isMuted,
            isLiked: next.isLiked,
            isShuffled: state.isShuffled,
            repeatMode: state.repeatMode
        )
        onStateUpdate?(state)
    }

    public func previousTrack() {
        if state.currentTime > 4 {
            seek(to: 0)
            return
        }
        currentIndex = (currentIndex - 1 + playlist.count) % playlist.count
        let prev = playlist[currentIndex]
        state = PlaybackState(
            title: prev.title,
            artist: prev.artist,
            album: prev.album,
            artworkURL: prev.artworkURL,
            isPlaying: true,
            currentTime: 0,
            duration: prev.duration,
            volume: state.volume,
            isMuted: state.isMuted,
            isLiked: prev.isLiked,
            isShuffled: state.isShuffled,
            repeatMode: state.repeatMode
        )
        onStateUpdate?(state)
    }

    public func seek(to seconds: Double) {
        let clamped = min(max(seconds, 0), state.duration)
        updateState(currentTime: clamped)
    }

    public func setVolume(_ volume: Double) {
        let clamped = min(max(volume, 0), 1)
        updateState(volume: clamped, isMuted: clamped == 0)
    }

    public func toggleMute() {
        updateState(isMuted: !state.isMuted)
    }

    public func toggleLike() {
        updateState(isLiked: !state.isLiked)
    }

    public func toggleShuffle() {
        updateState(isShuffled: !state.isShuffled)
    }

    public func cycleRepeat() {
        let nextMode: RepeatMode
        switch state.repeatMode {
        case .off: nextMode = .all
        case .all: nextMode = .one
        case .one: nextMode = .off
        }
        updateState(repeatMode: nextMode)
    }

    public func openSearch() { searchTriggeredCount += 1 }
    public func openHome() { homeTriggeredCount += 1 }
    public func reload() { reloadTriggeredCount += 1 }

    private func updateState(
        isPlaying: Bool? = nil,
        currentTime: Double? = nil,
        volume: Double? = nil,
        isMuted: Bool? = nil,
        isLiked: Bool? = nil,
        isShuffled: Bool? = nil,
        repeatMode: RepeatMode? = nil
    ) {
        state = PlaybackState(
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
            isShuffled: isShuffled ?? state.isShuffled,
            repeatMode: repeatMode ?? state.repeatMode
        )
        onStateUpdate?(state)
    }
}
