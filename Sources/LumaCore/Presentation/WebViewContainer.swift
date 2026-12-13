import SwiftUI
import WebKit

/// Hosts the persistent `WKWebView` at full desktop browse dimensions even while hidden in Mini mode,
/// eliminating responsive layout reflows and lag when switching between Mini and Browse.
public struct WebViewContainer: NSViewRepresentable {
    public let webView: WKWebView
    public let isVisible: Bool

    public init(webView: WKWebView, isVisible: Bool) {
        self.webView = webView
        self.isVisible = isVisible
    }

    public func makeNSView(context: Context) -> WebHostNSView {
        let container = WebHostNSView(webView: webView)
        container.updateVisibility(isVisible)
        return container
    }

    public func updateNSView(_ nsView: WebHostNSView, context: Context) {
        nsView.updateVisibility(isVisible)
    }
}

public final class WebHostNSView: NSView {
    private let webView: WKWebView
    private var isWebVisible = false
    private var lastBrowseSize = CGSize(width: 980, height: 632)

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.05, alpha: 1.0).cgColor
        attachWebView()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func attachWebView() {
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = []
        webView.frame = CGRect(origin: .zero, size: lastBrowseSize)
        addSubview(webView)
    }

    func updateVisibility(_ visible: Bool) {
        isWebVisible = visible
        if webView.superview !== self {
            attachWebView()
        }
        webView.isHidden = !visible
        if visible {
            webView.autoresizingMask = [.width, .height]
            syncVisibleFrame()
        } else {
            if bounds.width > 100, bounds.height > 100 {
                lastBrowseSize = bounds.size
            }
            webView.autoresizingMask = []
            if webView.frame.size != lastBrowseSize {
                webView.frame = CGRect(origin: .zero, size: lastBrowseSize)
            }
        }
    }

    public override func layout() {
        super.layout()
        if isWebVisible, bounds.width > 100, bounds.height > 100 {
            lastBrowseSize = bounds.size
        }
    }

    private func syncVisibleFrame() {
        guard bounds.width > 100, bounds.height > 100 else { return }
        lastBrowseSize = bounds.size
        if webView.frame != bounds {
            webView.frame = bounds
        }
    }
}
