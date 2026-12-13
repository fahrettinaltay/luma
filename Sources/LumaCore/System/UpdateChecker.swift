import AppKit
import Foundation
import UserNotifications

/// Parsed GitHub Release metadata for update checks and optional 1-click `.app.zip` self-updating.
public struct ReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: String
    public let releaseURL: URL
    public let releaseNotes: String
    public let zipAssetURL: URL?

    public init(
        tagName: String,
        version: String,
        releaseURL: URL,
        releaseNotes: String = "",
        zipAssetURL: URL? = nil
    ) {
        self.tagName = tagName
        self.version = version
        self.releaseURL = releaseURL
        self.releaseNotes = releaseNotes
        self.zipAssetURL = zipAssetURL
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

/// Checks GitHub Releases for newer versions, posts clickable foreground-capable macOS notifications,
/// and supports 1-click download, atomic `.app` replacement, and automatic relaunch.
@MainActor
public final class UpdateChecker: NSObject, UNUserNotificationCenterDelegate {
    public private(set) var availableUpdate: ReleaseInfo?
    public var onUpdateStateChanged: ((ReleaseInfo?) -> Void)?

    private let appName: String
    private let currentVersion: String
    private let apiURL: URL
    private let releasesPageURL: URL
    private let session: URLSession
    private let defaults: UserDefaults
    private var timer: Timer?
    private var isInstallingUpdate = false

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
        super.init()

        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }
    }

    public func startPeriodicChecks() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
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
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return }

            if http.statusCode == 404 {
                availableUpdate = nil
                onUpdateStateChanged?(nil)
                if userInitiated { presentUpToDateAlert() }
                return
            }

            guard (200...299).contains(http.statusCode) else {
                if userInitiated {
                    presentErrorAlert(message: "GitHub returned HTTP \(http.statusCode).")
                }
                return
            }

            guard let release = Self.parseReleaseJSON(data: data, fallbackURL: releasesPageURL) else {
                if userInitiated { presentUpToDateAlert() }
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
                if userInitiated { presentUpToDateAlert() }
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

        var zipAssetURL: URL?
        if let assets = json["assets"] as? [[String: Any]] {
            for asset in assets {
                if let name = asset["name"] as? String,
                   name.lowercased().hasSuffix(".zip"),
                   let downloadStr = asset["browser_download_url"] as? String,
                   let url = URL(string: downloadStr) {
                    zipAssetURL = url
                    break
                }
            }
        }

        return ReleaseInfo(
            tagName: tag,
            version: SemVer.normalize(tag),
            releaseURL: htmlURL,
            releaseNotes: body,
            zipAssetURL: zipAssetURL
        )
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let release = self.availableUpdate {
                self.presentUpdateAvailableAlert(release)
            } else {
                self.checkForUpdates(userInitiated: true)
            }
        }
        completionHandler()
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
            content.body = "Click to update \(self.appName) now or open Check for Updates in the menu bar."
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
            : "Current version: v\(currentVersion)\n\n" + String(release.releaseNotes.prefix(340))
        alert.informativeText = notesPreview

        let canSelfUpdate = release.zipAssetURL != nil && Bundle.main.bundlePath.hasSuffix(".app")
        if canSelfUpdate {
            alert.addButton(withTitle: "Update & Restart Now")
            alert.addButton(withTitle: "Open GitHub Release")
            alert.addButton(withTitle: "Later")

            let response = alert.runModal()
            if response == .alertFirstButtonReturn, let zipURL = release.zipAssetURL {
                Task { await self.downloadAndInstallUpdate(from: zipURL, tag: release.tagName) }
            } else if response == .alertSecondButtonReturn {
                NSWorkspace.shared.open(release.releaseURL)
            }
        } else {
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
    }

    private func downloadAndInstallUpdate(from zipURL: URL, tag: String) async {
        guard !isInstallingUpdate else { return }
        isInstallingUpdate = true
        defer { isInstallingUpdate = false }

        let targetAppPath = Bundle.main.bundlePath
        guard targetAppPath.hasSuffix(".app") else {
            NSWorkspace.shared.open(releasesPageURL)
            return
        }

        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(appName.lowercased())-update-\(UUID().uuidString)", isDirectory: true)
        let zipDest = stagingRoot.appendingPathComponent("\(appName)-\(tag).zip")
        let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)

            var req = URLRequest(url: zipURL)
            req.setValue("\(appName)/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 60

            let (tempFileURL, response) = try await session.download(for: req)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "UpdateChecker", code: http.statusCode, userInfo: [
                    NSLocalizedDescriptionKey: "Download failed with HTTP \(http.statusCode)."
                ])
            }
            try FileManager.default.moveItem(at: tempFileURL, to: zipDest)

            // Extract using macOS native ditto so code signatures & symlinks stay intact
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-xk", zipDest.path, extractDir.path]
            try ditto.run()
            ditto.waitUntilExit()
            guard ditto.terminationStatus == 0 else {
                throw NSError(domain: "UpdateChecker", code: Int(ditto.terminationStatus), userInfo: [
                    NSLocalizedDescriptionKey: "Failed to unpack the downloaded update archive."
                ])
            }

            let expectedApp = extractDir.appendingPathComponent("\(appName).app")
            guard FileManager.default.fileExists(atPath: expectedApp.path) else {
                throw NSError(domain: "UpdateChecker", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "Update archive did not contain \(appName).app."
                ])
            }

            // Atomic swap & relaunch after current PID exits
            let pid = ProcessInfo.processInfo.processIdentifier
            let helperScript = stagingRoot.appendingPathComponent("apply_update.sh")
            let scriptBody = """
            #!/usr/bin/env bash
            set -e
            PID=\(pid)
            SRC="\(expectedApp.path)"
            DST="\(targetAppPath)"
            STAGE="\(stagingRoot.path)"
            while kill -0 "$PID" 2>/dev/null; do sleep 0.15; done
            rm -rf "$DST"
            mv "$SRC" "$DST"
            xattr -dr com.apple.quarantine "$DST" 2>/dev/null || true
            open -n "$DST"
            rm -rf "$STAGE"
            """
            try scriptBody.write(to: helperScript, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helperScript.path)

            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/bash")
            launcher.arguments = [helperScript.path]
            try launcher.run()

            NSApp.terminate(nil)
        } catch {
            try? FileManager.default.removeItem(at: stagingRoot)
            presentErrorAlert(message: "Automatic update failed: \(error.localizedDescription)")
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
