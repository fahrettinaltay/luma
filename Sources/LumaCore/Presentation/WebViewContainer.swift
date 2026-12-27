import SwiftUI
import WebKit

/// Hosts the persistent `WKWebView` cleanly clipped below the top bar.
/// Keeps `webView.isHidden = false` and modulates opacity instead so WebKit never evicts
/// its GPU composited tile cache when switching from Mini back to Browse.
public struct WebViewContainer: NSViewRepresentable {
    public let webView: WKWebView
    public let isVisible: Bool
    public let isMorphing: Bool
    public let targetBrowseContentSize: CGSize?

    public init(
        webView: WKWebView,
        isVisible: Bool,
        isMorphing: Bool = false,
        targetBrowseContentSize: CGSize? = nil
    ) {
        self.webView = webView
        self.isVisible = isVisible
        self.isMorphing = isMorphing
        self.targetBrowseContentSize = targetBrowseContentSize
    }

    public func makeNSView(context: Context) -> WebHostNSView {
        let container = WebHostNSView(webView: webView)
        container.updateState(
            visible: isVisible,
            morphing: isMorphing,
            targetBrowseContentSize: targetBrowseContentSize
        )
        return container
    }

    public func updateNSView(_ nsView: WebHostNSView, context: Context) {
        nsView.updateState(
            visible: isVisible,
            morphing: isMorphing,
            targetBrowseContentSize: targetBrowseContentSize
        )
    }
}

public final class WebHostNSView: NSView {
    private let webView: WKWebView
    private var isWebVisible = false
    private var isMorphing = false
    private var lastBrowseSize = CGSize(width: 980, height: 632)

    init(webView: WKWebView) {
        self.webView = webView
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.clear.cgColor
        attachWebView()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard isWebVisible && !isMorphing else { return nil }
        return super.hitTest(point)
    }

    private func attachWebView() {
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = []
        webView.isHidden = false
        webView.alphaValue = 0.0
        webView.frame = CGRect(origin: .zero, size: lastBrowseSize)
        addSubview(webView)
    }

    func updateState(visible: Bool, morphing: Bool, targetBrowseContentSize: CGSize?) {
        isWebVisible = visible
        isMorphing = morphing

        if let target = targetBrowseContentSize, target.width > 500, target.height > 400 {
            lastBrowseSize = target
        }

        if webView.superview !== self {
            attachWebView()
        }

        // Never toggle `webView.isHidden = true`, which causes WebKit to discard GPU tiles and
        // hitch on the next Mini -> Browse transition. Keep it warm and fade alpha cleanly.
        if webView.isHidden {
            webView.isHidden = false
        }

        let shouldReveal = visible && !morphing
        let targetAlpha: CGFloat = shouldReveal ? 1.0 : 0.0

        if shouldReveal {
            syncVisibleFrame()
        } else if webView.frame.size != lastBrowseSize {
            // Pre-park at the exact upcoming Browse size so zero reflow happens when revealed.
            webView.frame = CGRect(origin: .zero, size: lastBrowseSize)
        }

        if abs(webView.alphaValue - targetAlpha) > 0.01 {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = shouldReveal ? 0.16 : 0.08
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                webView.animator().alphaValue = targetAlpha
            }
        }
    }

    public override func layout() {
        super.layout()
        if isWebVisible && !isMorphing {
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
