import SwiftUI
import WebKit

/// Root dual-mode Luma view combining the Frosted Glass Mini-Player and persistent YouTube Music browser.
public struct LumaPopoverView: View {
    @ObservedObject var viewModel: PlayerViewModel
    let webView: WKWebView?

    public init(viewModel: PlayerViewModel, webView: WKWebView?) {
        self.viewModel = viewModel
        self.webView = webView
    }

    public var body: some View {
        ZStack {
            // Lightweight dark surface always underneath; frosted glass smoothly crossfades in Mini mode.
            Color(red: 0.055, green: 0.06, blue: 0.075)
                .ignoresSafeArea()

            if viewModel.viewMode == .mini {
                AmbientGlassBackdrop(
                    accent: viewModel.ambientColor,
                    intensity: 1.0
                )
                .transition(.opacity)
            }

            VStack(spacing: 0) {
                topBar

                ZStack {
                    if let webView {
                        WebViewContainer(webView: webView, isVisible: viewModel.isWebSurfaceRevealed)
                            .allowsHitTesting(viewModel.isWebSurfaceRevealed)
                            .opacity(viewModel.isWebSurfaceRevealed ? 1 : 0)
                            .animation(.easeOut(duration: 0.14), value: viewModel.isWebSurfaceRevealed)
                    } else if viewModel.viewMode == .browse {
                        demoBrowsePlaceholder
                            .transition(.opacity)
                    }

                    if viewModel.viewMode == .mini {
                        MiniPlayerView(viewModel: viewModel)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: viewModel.viewMode)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.24),
                            Color.white.opacity(0.08)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        )
        .preferredColorScheme(.dark)
    }

    // MARK: - Top Control Header

    private var topBar: some View {
        HStack(spacing: 8) {
            modeSegmentedControl

            if viewModel.viewMode == .browse {
                HStack(spacing: 6) {
                    headerIconButton(
                        systemName: "chevron.left",
                        helpText: "Back",
                        isActive: false
                    ) {
                        webView?.goBack()
                    }
                    headerIconButton(
                        systemName: "house",
                        helpText: "YouTube Music Home",
                        isActive: false
                    ) {
                        viewModel.openBrowseHome()
                    }
                    headerIconButton(
                        systemName: "arrow.clockwise",
                        helpText: "Reload",
                        isActive: false
                    ) {
                        viewModel.reloadWeb()
                    }
                }
                .padding(.leading, 4)
            }

            Spacer(minLength: 4)

            if viewModel.isLoadingWeb && viewModel.viewMode == .browse {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
            }

            headerIconButton(
                systemName: "magnifyingglass",
                helpText: "Search YouTube Music",
                isActive: false
            ) {
                viewModel.openBrowseSearch()
            }

            headerIconButton(
                systemName: viewModel.isPinned ? "pin.fill" : "pin",
                helpText: viewModel.isPinned ? "Unpin from Top" : "Pin Floating Mini-Player",
                isActive: viewModel.isPinned
            ) {
                viewModel.togglePin()
            }

            moreMenu
        }
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 8)
        .background(
            Color.black.opacity(viewModel.viewMode == .browse ? 0.35 : 0.0)
        )
        .overlay(alignment: .bottom) {
            if viewModel.viewMode == .browse {
                Divider().overlay(Color.white.opacity(0.1))
            }
        }
    }

    private var modeSegmentedControl: some View {
        HStack(spacing: 2) {
            modePill(title: "Mini", icon: "play.square", mode: .mini)
            modePill(title: "Browse", icon: "safari", mode: .browse)
        }
        .padding(3)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.09))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75))
        )
    }

    private func modePill(title: String, icon: String, mode: PlayerViewMode) -> some View {
        let selected = viewModel.viewMode == mode
        return Button {
            withAnimation(.easeOut(duration: 0.18)) {
                viewModel.viewMode = mode
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(selected ? .white : Color.white.opacity(0.62))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(selected ? Color.white.opacity(0.18) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private func headerIconButton(
        systemName: String,
        helpText: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isActive ? viewModel.ambientColor.swiftUIColor : Color.white.opacity(0.76))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(isActive ? viewModel.ambientColor.swiftUIColor.opacity(0.18) : Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    private var moreMenu: some View {
        Menu {
            Button(AppMetadata.brandTitle) {
                NSWorkspace.shared.open(AppMetadata.githubRepoURL)
            }

            Divider()

            Button("YouTube Music Home") {
                viewModel.openBrowseHome()
            }
            Button("Reload Page") {
                viewModel.reloadWeb()
            }

            Divider()

            Toggle("Show Song in Menu Bar", isOn: $viewModel.showTrackInMenuBar)
            Toggle("Pin Floating Mini-Player", isOn: $viewModel.isPinned)
            Toggle("Launch at Login", isOn: $viewModel.launchAtLogin)

            Divider()

            Button(viewModel.availableUpdate.map { "✨ Update Available (\($0.tagName))…" } ?? "Check for Updates…") {
                viewModel.checkForUpdates()
            }

            Button("💖 Sponsor on GitHub") {
                NSWorkspace.shared.open(AppMetadata.githubSponsorsURL)
            }

            Button("☕ Buy Me a Coffee") {
                NSWorkspace.shared.open(AppMetadata.buyMeACoffeeURL)
            }

            Divider()

            Button("Quit Luma") {
                viewModel.requestQuit()
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.76))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Options")
    }

    private var demoBrowsePlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(viewModel.ambientColor.swiftUIColor)
            Text("Luma Demo Mode")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
            Text("Run without --demo to load live music.youtube.com")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
