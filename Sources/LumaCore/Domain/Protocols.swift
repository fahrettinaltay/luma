import CoreGraphics
import Foundation

public enum PlayerViewMode: String, Equatable, Sendable {
    case mini
    case browse

    public var panelSize: CGSize {
        switch self {
        case .mini: return CGSize(width: 356, height: 456)
        case .browse: return CGSize(width: 980, height: 680)
        }
    }
}

/// Target view opened when clicking Luma's macOS Now Playing card or reopening the app.
public enum ActivationTargetMode: String, CaseIterable, Equatable, Sendable {
    case lastUsed
    case mini
    case browse

    public var displayName: String {
        switch self {
        case .lastUsed: return "Last Used"
        case .mini: return "Mini-Player"
        case .browse: return "Browse"
        }
    }
}

/// Persists UI and behavior preferences (Dependency Inversion Principle).
public protocol PreferencesStoring: AnyObject {
    var showTrackInMenuBar: Bool { get set }
    var isPinned: Bool { get set }
    var lastFloatingOrigin: CGPoint? { get set }
    var lastBrowseSize: CGSize? { get set }
    var cardActivationTarget: ActivationTargetMode { get set }
}

/// Contract for controlling the underlying YouTube Music playback engine.
@MainActor
public protocol MusicPlayerControlling: AnyObject {
    var onStateUpdate: ((PlaybackState) -> Void)? { get set }
    var onLoadingChange: ((Bool) -> Void)? { get set }

    func play()
    func pause()
    func playPause()
    func nextTrack()
    func previousTrack()
    func seek(to seconds: Double)
    func setVolume(_ volume: Double)
    func toggleMute()
    func toggleLike()
    func toggleShuffle()
    func cycleRepeat()
    func openSearch()
    func openHome()
    func reload()
}

/// Manages automatic launch at macOS login.
public protocol LoginItemManaging {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool)
}
