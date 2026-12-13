import Foundation

/// Manages a macOS user LaunchAgent plist so Luma starts silently at login.
public final class LaunchAgentManager: LoginItemManaging {
    public static let label = "com.fahrettinaltay.luma"

    private let fileManager: FileManager
    private let plistURL: URL
    private let executablePathProvider: () -> String

    public init(
        fileManager: FileManager = .default,
        plistURL: URL? = nil,
        executablePathProvider: (() -> String)? = nil
    ) {
        self.fileManager = fileManager
        if let plistURL {
            self.plistURL = plistURL
        } else {
            let home = fileManager.homeDirectoryForCurrentUser
            self.plistURL = home
                .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
                .appendingPathComponent("\(Self.label).plist")
        }

        if let executablePathProvider {
            self.executablePathProvider = executablePathProvider
        } else {
            self.executablePathProvider = {
                let installedAppBinary = fileManager.homeDirectoryForCurrentUser
                    .appendingPathComponent("Applications/Luma.app/Contents/MacOS/Luma")
                    .path
                if fileManager.isExecutableFile(atPath: installedAppBinary) {
                    return installedAppBinary
                }
                return Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments.first ?? installedAppBinary
            }
        }
    }

    public var isEnabled: Bool {
        fileManager.fileExists(atPath: plistURL.path)
    }

    public func setEnabled(_ enabled: Bool) {
        if enabled {
            enable()
        } else {
            disable()
        }
    }

    private func enable() {
        let dir = plistURL.deletingLastPathComponent()
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        let binaryPath = executablePathProvider()
        let plist: [String: Any] = [
            "Label": Self.label,
            "ProgramArguments": [binaryPath],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive"
        ]

        if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            try? data.write(to: plistURL, options: .atomic)
        }
    }

    private func disable() {
        try? fileManager.removeItem(at: plistURL)
    }
}
