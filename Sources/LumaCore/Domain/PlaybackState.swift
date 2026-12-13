import Foundation

public enum RepeatMode: String, Codable, Equatable, Sendable {
    case off
    case all
    case one
}

/// Immutable snapshot of current YouTube Music playback state.
public struct PlaybackState: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let artworkURL: String?
    public let isPlaying: Bool
    public let currentTime: Double
    public let duration: Double
    public let volume: Double
    public let isMuted: Bool
    public let isLiked: Bool
    public let isShuffled: Bool
    public let repeatMode: RepeatMode

    public init(
        title: String = "",
        artist: String = "",
        album: String = "",
        artworkURL: String? = nil,
        isPlaying: Bool = false,
        currentTime: Double = 0,
        duration: Double = 0,
        volume: Double = 1.0,
        isMuted: Bool = false,
        isLiked: Bool = false,
        isShuffled: Bool = false,
        repeatMode: RepeatMode = .off
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.isPlaying = isPlaying
        self.currentTime = currentTime
        self.duration = duration
        self.volume = volume
        self.isMuted = isMuted
        self.isLiked = isLiked
        self.isShuffled = isShuffled
        self.repeatMode = repeatMode
    }

    public static let empty = PlaybackState()

    public var hasTrack: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var progress: Double {
        guard duration > 0, currentTime.isFinite, duration.isFinite else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    /// Compact title suitable for the macOS menu bar status item.
    public func menuBarLabel(maxLength: Int = 26) -> String? {
        guard hasTrack else { return nil }
        let raw = artist.isEmpty ? title : "\(title) · \(artist)"
        if raw.count <= maxLength { return raw }
        return String(raw.prefix(max(1, maxLength - 1))) + "…"
    }

    /// Upgrades Google/YouTube low-res thumbnail URLs (`=w60-h60`) to crisp Retina artwork (`=w544-h544`).
    public static func upgradedArtworkURL(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let pattern = #"=w\d+-h\d+[^&]*"#
        if let range = raw.range(of: pattern, options: .regularExpression) {
            return raw.replacingCharacters(in: range, with: "=w544-h544-l90-rj")
        }
        return raw
    }
}

public enum TimeFormatting {
    public static func format(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
