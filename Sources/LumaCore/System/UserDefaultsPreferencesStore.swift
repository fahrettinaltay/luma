import CoreGraphics
import Foundation

/// Persists Luma preferences in `UserDefaults`.
public final class UserDefaultsPreferencesStore: PreferencesStoring {
    private enum Keys {
        static let showTrackInMenuBar = "luma.showTrackInMenuBar"
        static let isPinned = "luma.isPinned"
        static let floatingOriginX = "luma.floatingOriginX"
        static let floatingOriginY = "luma.floatingOriginY"
        static let hasFloatingOrigin = "luma.hasFloatingOrigin"
        static let browseWidth = "luma.browseWidth"
        static let browseHeight = "luma.browseHeight"
        static let hasBrowseSize = "luma.hasBrowseSize"
        static let cardActivationTarget = "luma.cardActivationTarget"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var showTrackInMenuBar: Bool {
        get {
            if defaults.object(forKey: Keys.showTrackInMenuBar) == nil {
                // Default to compact icon-only so notched MacBook menu bars never hide Luma.
                return false
            }
            return defaults.bool(forKey: Keys.showTrackInMenuBar)
        }
        set {
            defaults.set(newValue, forKey: Keys.showTrackInMenuBar)
        }
    }

    public var isPinned: Bool {
        get { defaults.bool(forKey: Keys.isPinned) }
        set { defaults.set(newValue, forKey: Keys.isPinned) }
    }

    public var lastFloatingOrigin: CGPoint? {
        get {
            guard defaults.bool(forKey: Keys.hasFloatingOrigin) else { return nil }
            return CGPoint(
                x: defaults.double(forKey: Keys.floatingOriginX),
                y: defaults.double(forKey: Keys.floatingOriginY)
            )
        }
        set {
            if let point = newValue {
                defaults.set(Double(point.x), forKey: Keys.floatingOriginX)
                defaults.set(Double(point.y), forKey: Keys.floatingOriginY)
                defaults.set(true, forKey: Keys.hasFloatingOrigin)
            } else {
                defaults.set(false, forKey: Keys.hasFloatingOrigin)
            }
        }
    }

    public var lastBrowseSize: CGSize? {
        get {
            guard defaults.bool(forKey: Keys.hasBrowseSize) else { return nil }
            let w = defaults.double(forKey: Keys.browseWidth)
            let h = defaults.double(forKey: Keys.browseHeight)
            guard w >= Double(PanelGeometry.browseMinSize.width),
                  h >= Double(PanelGeometry.browseMinSize.height)
            else { return nil }
            return CGSize(width: w, height: h)
        }
        set {
            if let size = newValue {
                defaults.set(Double(size.width), forKey: Keys.browseWidth)
                defaults.set(Double(size.height), forKey: Keys.browseHeight)
                defaults.set(true, forKey: Keys.hasBrowseSize)
            } else {
                defaults.set(false, forKey: Keys.hasBrowseSize)
            }
        }
    }

    public var cardActivationTarget: ActivationTargetMode {
        get {
            guard let raw = defaults.string(forKey: Keys.cardActivationTarget),
                  let mode = ActivationTargetMode(rawValue: raw)
            else { return .lastUsed }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.cardActivationTarget)
        }
    }
}

/// In-memory preferences store used for deterministic unit testing and previews.
public final class InMemoryPreferencesStore: PreferencesStoring {
    public var showTrackInMenuBar: Bool
    public var isPinned: Bool
    public var lastFloatingOrigin: CGPoint?
    public var lastBrowseSize: CGSize?
    public var cardActivationTarget: ActivationTargetMode

    public init(
        showTrackInMenuBar: Bool = true,
        isPinned: Bool = false,
        lastFloatingOrigin: CGPoint? = nil,
        lastBrowseSize: CGSize? = nil,
        cardActivationTarget: ActivationTargetMode = .lastUsed
    ) {
        self.showTrackInMenuBar = showTrackInMenuBar
        self.isPinned = isPinned
        self.lastFloatingOrigin = lastFloatingOrigin
        self.lastBrowseSize = lastBrowseSize
        self.cardActivationTarget = cardActivationTarget
    }
}
