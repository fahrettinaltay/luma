import Foundation

/// Central brand, version, and support metadata for Luma.
/// Update `buyMeACoffeeHandle` if you register a different Buy Me a Coffee username.
public enum AppMetadata {
    public static let appName = "Luma"
    public static let authorName = "Fahrettin Altay"
    public static let githubHandle = "fahrettinaltay"
    public static let repoName = "luma"
    public static let buyMeACoffeeHandle = "fahrettinaltay"

    public static var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.1"
    }

    public static let brandTitle = "\(appName) · by \(authorName)"
    public static let githubRepoURL = URL(string: "https://github.com/\(githubHandle)/\(repoName)")!
    public static let releasesPageURL = URL(string: "https://github.com/\(githubHandle)/\(repoName)/releases")!
    public static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/\(githubHandle)/\(repoName)/releases/latest")!
    public static let githubSponsorsURL = URL(string: "https://github.com/sponsors/\(githubHandle)")!
    public static let buyMeACoffeeURL = URL(string: "https://buymeacoffee.com/\(buyMeACoffeeHandle)")!
}
