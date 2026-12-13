import AppKit
import Foundation
import UserNotifications

/// Parsed GitHub Release metadata for update checks.
public struct ReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: String
    public let releaseURL: URL
    public let releaseNotes: String

    public init(tagName: String, version: String, releaseURL: URL, releaseNotes: String = "") {
        self.tagName = tagName
        self.version = version
        self.releaseURL = releaseURL
        self.releaseNotes = releaseNotes
    }
}

/// Pure Semantic Version comparison helper (handles `v` prefixes and multi-digit segments).
public enum SemVer {
    public static func normalize(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = numericComponents(candidate)
        let rhs = numericComponents(current)
        let count = max(lhs.count, rhs.count)
        guard count > 0 else { return false }

        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    private static func numericComponents(_ version: String) -> [Int] {
        let core = normalize(version).split(separator: "-").first.map(String.init) ?? ""
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }
}

/// Checks GitHub Releases for newer versions, posts native macOS notifications,
/// and presents a clean update dialog from the menu bar.
@MainActor
public final class UpdateChecker {
    public private(set) var availableUpdate: ReleaseInfo?
    public var onUpdateStateChanged: ((ReleaseInfo?) -> Void)?

    private let appName: String
    private let currentVersion: String
    private let apiURL: URL
    private let releasesPageURL: URL
    private let session: URLSession
    private let defaults: UserDefaults
    private var timer: Timer?

    private var notifiedKey: String { "\(appName.lowercased()).lastNotifiedReleaseTag" }

    public init(
        appName: String = AppMetadata.appName,
        currentVersion: String = AppMetadata.currentVersion,
        apiURL: URL = AppMetadata.latestReleaseAPIURL,
        releasesPageURL: URL = AppMetadata.releasesPageURL,
        session: URLSession = .shared,
        defaults: UserDefaults = .standard
    ) {
        self.appName = appName
        self.currentVersion = currentVersion
        self.apiURL = apiURL
        self.releasesPageURL = releasesPageURL
        self.session = session
        self.defaults = defaults
    }

    public func startPeriodicChecks() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.checkForUpdates(userInitiated: false)
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 12 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkForUpdates(userInitiated: false)
            }
        }
    }

    public func checkForUpdates(userInitiated: Bool) {
        Task { [weak self] in
            await self?.performCheck(userInitiated: userInitiated)
        }
    }

    private func performCheck(userInitiated: Bool) async {
        var request = URLRequest(url: apiURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("\(appName)/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return }

            if http.statusCode == 404 {
                availableUpdate = nil
                onUpdateStateChanged?(nil)
                if userInitiated {
                    presentUpToDateAlert()
                }
                return
            }

            guard (200...299).contains(http.statusCode) else {
                if userInitiated {
                    presentErrorAlert(message: "GitHub returned HTTP \(http.statusCode).")
                }
                return
            }

            guard let release = Self.parseReleaseJSON(data: data, fallbackURL: releasesPageURL) else {
                if userInitiated {
                    presentUpToDateAlert()
                }
                return
            }

            if SemVer.isNewer(release.version, than: currentVersion) {
                availableUpdate = release
                onUpdateStateChanged?(release)
                if userInitiated {
                    presentUpdateAvailableAlert(release)
                } else {
                    postUpdateNotificationIfNeeded(release)
                }
            } else {
                availableUpdate = nil
                onUpdateStateChanged?(nil)
                if userInitiated {
                    presentUpToDateAlert()
                }
            }
        } catch {
            if userInitiated {
                presentErrorAlert(message: error.localizedDescription)
            }
        }
    }

    nonisolated public static func parseReleaseJSON(data: Data, fallbackURL: URL) -> ReleaseInfo? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              !tag.isEmpty
        else {
            return nil
        }
        let htmlURL = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? fallbackURL
        let body = (json["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return ReleaseInfo(
            tagName: tag,
            version: SemVer.normalize(tag),
            releaseURL: htmlURL,
            releaseNotes: body
        )
    }

    // MARK: - Notifications & Alerts

    private func postUpdateNotificationIfNeeded(_ release: ReleaseInfo) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        if defaults.string(forKey: notifiedKey) == release.tagName { return }
        defaults.set(release.tagName, forKey: notifiedKey)

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(self.appName) \(release.tagName) Available"
            content.body = "A new version of \(self.appName) is available on GitHub. Open the menu bar to update."
            content.sound = .default

            let req = UNNotificationRequest(
                identifier: "\(self.appName.lowercased())-update-\(release.tagName)",
                content: content,
                trigger: nil
            )
            center.add(req, withCompletionHandler: nil)
        }
    }

    private func presentUpdateAvailableAlert(_ release: ReleaseInfo) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "\(appName) \(release.tagName) is Available!"
        let notesPreview = release.releaseNotes.isEmpty
            ? "You are currently on v\(currentVersion). Update now to get the latest improvements."
            : "Current version: v\(currentVersion)\n\n" + String(release.releaseNotes.prefix(320))
        alert.informativeText = notesPreview
        alert.addButton(withTitle: "Open GitHub Release")
        alert.addButton(withTitle: "Copy Update Command")
        alert.addButton(withTitle: "Later")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            NSWorkspace.shared.open(release.releaseURL)
        } else if response == .alertSecondButtonReturn {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("git pull && ./install.sh", forType: .string)
        }
    }

    private func presentUpToDateAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "You're Up to Date"
        alert.informativeText = "\(appName) v\(currentVersion) is currently the newest version available."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentErrorAlert(message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn't Check for Updates"
        alert.informativeText = message
        alert.addButton(withTitle: "Open Releases Page")
        alert.addButton(withTitle: "Close")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(releasesPageURL)
        }
    }
}
