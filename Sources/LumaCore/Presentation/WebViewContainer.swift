import SwiftUI
import WebKit

/// Hosts the persistent `WKWebView` cleanly clipped below the top bar.
/// Parks the webView at full desktop browse dimensions while hidden in Mini mode
/// so switching to Browse never triggers a mobile-to-desktop reflow.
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
        clipsToBounds = true
        layer?.masksToBounds = true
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
            syncVisibleFrame()
        } else {
            if bounds.width > 500, bounds.height > 400 {
                lastBrowseSize = bounds.size
            }
            if webView.frame.size != lastBrowseSize {
                webView.frame = CGRect(origin: .zero, size: lastBrowseSize)
            }
        }
    }

    public override func layout() {
        super.layout()
        if isWebVisible {
            syncVisibleFrame()
        }
    }

    private func syncVisibleFrame() {
        guard bounds.width > 100, bounds.height > 100 else { return }
        if bounds.width > 500, bounds.height > 400 {
            lastBrowseSize = bounds.size
        }
        if webView.frame != bounds {
            webView.frame = bounds
        }
    }
}
