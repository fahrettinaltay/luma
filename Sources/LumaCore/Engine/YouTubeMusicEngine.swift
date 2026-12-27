import AppKit
import WebKit

/// Persistent WKWebView engine hosting `music.youtube.com`.
/// Keeps audio alive seamlessly whether the popover is open, collapsed to Mini-Player, or closed.
@MainActor
public final class YouTubeMusicEngine: NSObject, MusicPlayerControlling, WKNavigationDelegate, WKUIDelegate {
    public static let homeURL = URL(string: "https://music.youtube.com")!
    private static let safariUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    public let webView: WKWebView
    public var onStateUpdate: ((PlaybackState) -> Void)?
    public var onLoadingChange: ((Bool) -> Void)?

    public override init() {
        let contentController = WKUserContentController()
        let earlyScript = WKUserScript(
            source: YouTubeMusicBridgeScript.documentStartSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        let script = WKUserScript(
            source: YouTubeMusicBridgeScript.source,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        contentController.addUserScript(earlyScript)
        contentController.addUserScript(script)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController = contentController
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true

        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 980, height: 635), configuration: config)
        webView.customUserAgent = Self.safariUserAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.setValue(false, forKey: "drawsBackground")

        self.webView = webView
        super.init()

        let proxy = WeakScriptMessageProxy { [weak self] body in
            self?.handleJSMessage(body)
        }
        contentController.add(proxy, name: YouTubeMusicBridgeScript.messageHandlerName)

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.load(URLRequest(url: Self.homeURL))
    }

    // MARK: - MusicPlayerControlling

    public func play() { eval("window.__luma && window.__luma.play();") }
    public func pause() { eval("window.__luma && window.__luma.pause();") }
    public func playPause() { eval("window.__luma && window.__luma.playPause();") }
    public func nextTrack() { eval("window.__luma && window.__luma.next();") }
    public func previousTrack() { eval("window.__luma && window.__luma.previous();") }
    public func seek(to seconds: Double) { eval("window.__luma && window.__luma.seek(\(seconds));") }
    public func setVolume(_ volume: Double) { eval("window.__luma && window.__luma.setVolume(\(volume));") }
    public func toggleMute() { eval("window.__luma && window.__luma.toggleMute();") }
    public func toggleLike() { eval("window.__luma && window.__luma.toggleLike();") }
    public func toggleShuffle() { eval("window.__luma && window.__luma.toggleShuffle();") }
    public func cycleRepeat() { eval("window.__luma && window.__luma.cycleRepeat();") }
    public func openSearch() { eval("window.__luma && window.__luma.focusSearch();") }
    public func openHome() { eval("window.__luma && window.__luma.goHome();") }
    public func reload() { webView.reload() }

    private func eval(_ js: String) {
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: - Bridge Message Parsing

    private func handleJSMessage(_ body: Any) {
        guard let dict = body as? [String: Any] else { return }
        let rawArt = dict["artworkURL"] as? String
        let repeatRaw = dict["repeatMode"] as? String ?? "off"

        let state = PlaybackState(
            title: dict["title"] as? String ?? "",
            artist: dict["artist"] as? String ?? "",
            album: dict["album"] as? String ?? "",
            artworkURL: PlaybackState.upgradedArtworkURL(rawArt),
            isPlaying: dict["isPlaying"] as? Bool ?? false,
            currentTime: dict["currentTime"] as? Double ?? 0,
            duration: dict["duration"] as? Double ?? 0,
            volume: dict["volume"] as? Double ?? 1.0,
            isMuted: dict["isMuted"] as? Bool ?? false,
            isLiked: dict["isLiked"] as? Bool ?? false,
            isShuffled: dict["isShuffled"] as? Bool ?? false,
            repeatMode: RepeatMode(rawValue: repeatRaw) ?? .off
        )
        onStateUpdate?(state)
    }

    // MARK: - WKNavigationDelegate & WKUIDelegate

    public func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        onLoadingChange?(true)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onLoadingChange?(false)
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        onLoadingChange?(false)
    }

    /// Route Google Sign-In / OAuth popups inside the same WebView so authentication never gets dropped.
    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}

/// Breaks the strong retain cycle between WKUserContentController and its message handler.
private final class WeakScriptMessageProxy: NSObject, WKScriptMessageHandler {
    private let handler: @MainActor (Any) -> Void

    init(handler: @escaping @MainActor (Any) -> Void) {
        self.handler = handler
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body
        Task { @MainActor in
            self.handler(body)
        }
    }
}
