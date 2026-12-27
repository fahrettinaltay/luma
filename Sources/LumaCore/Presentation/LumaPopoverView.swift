import SwiftUI
import WebKit

/// Root dual-mode Luma view combining the Frosted Glass Mini-Player and persistent YouTube Music browser.
public struct LumaPopoverView: View {
    @ObservedObject var viewModel: PlayerViewModel
    let webView: WKWebView?
    @Namespace private var modePillNamespace

    public init(viewModel: PlayerViewModel, webView: WKWebView?) {
        self.viewModel = viewModel
        self.webView = webView
    }

    public var body: some View {
        let isMini = viewModel.viewMode == .mini
        let showLiveWeb = !isMini && !viewModel.isMorphingWindow

        ZStack {
            // Pause real-time behind-window blur while expanding into Browse mode so WindowServer
            // doesn't reallocate a 4x larger CABackdropLayer on every frame of the Mini -> Browse morph.
            AmbientGlassBackdrop(
                accent: viewModel.ambientColor,
                intensity: isMini ? 1.0 : 0.35,
                isBlurActive: isMini
            )

            Color(red: 0.055, green: 0.06, blue: 0.075)
                .opacity(isMini ? 0.0 : 0.96)
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.16), value: isMini)

            VStack(spacing: 0) {
                topBar
                    .zIndex(10)

                ZStack {
                    if let webView {
                        WebViewContainer(
                            webView: webView,
                            isVisible: !isMini,
                            isMorphing: viewModel.isMorphingWindow,
                            targetBrowseContentSize: viewModel.targetBrowseContentSize
                        )
                        .allowsHitTesting(showLiveWeb)
                    } else if !isMini {
                        demoBrowsePlaceholder
                            .opacity(showLiveWeb ? 1.0 : 0.0)
                            .animation(.easeOut(duration: 0.16), value: showLiveWeb)
                    }

                    MiniPlayerView(viewModel: viewModel)
                        .frame(width: PlayerViewMode.mini.panelSize.width)
                        .opacity(isMini ? 1.0 : 0.0)
                        .scaleEffect(isMini ? 1.0 : 0.96)
                        .allowsHitTesting(isMini)
                        .animation(.easeOut(duration: isMini ? 0.20 : 0.10), value: isMini)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.26),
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
        HStack(spacing: 7) {
            modeSegmentedControl

            if viewModel.viewMode == .browse {
                HStack(spacing: 5) {
                    LumaHeaderIconButton(
                        systemName: "chevron.left",
                        helpText: "Back",
                        isActive: false,
                        accentColor: viewModel.ambientColor.swiftUIColor
                    ) {
                        webView?.goBack()
                    }
                    LumaHeaderIconButton(
                        systemName: "house",
                        helpText: "YouTube Music Home",
                        isActive: false,
                        accentColor: viewModel.ambientColor.swiftUIColor
                    ) {
                        viewModel.openBrowseHome()
                    }
                    LumaHeaderIconButton(
                        systemName: "arrow.clockwise",
                        helpText: "Reload",
                        isActive: false,
                        accentColor: viewModel.ambientColor.swiftUIColor
                    ) {
                        viewModel.reloadWeb()
                    }
                }
                .padding(.leading, 3)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .leading)))
            }

            Spacer(minLength: 4)

            if viewModel.isLoadingWeb && viewModel.viewMode == .browse {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
                    .transition(.opacity)
            }

            LumaHeaderIconButton(
                systemName: "magnifyingglass",
                helpText: "Search YouTube Music",
                isActive: false,
                accentColor: viewModel.ambientColor.swiftUIColor
            ) {
                viewModel.openBrowseSearch()
            }

            LumaHeaderIconButton(
                systemName: viewModel.isPinned ? "pin.fill" : "pin",
                helpText: viewModel.isPinned ? "Unpin from Top" : "Pin Floating Mini-Player",
                isActive: viewModel.isPinned,
                accentColor: viewModel.ambientColor.swiftUIColor
            ) {
                viewModel.togglePin()
            }

            moreMenu

            LumaHeaderIconButton(
                systemName: "minus",
                helpText: "Minimize to Menu Bar (⌘M)",
                isActive: false,
                accentColor: viewModel.ambientColor.swiftUIColor
            ) {
                viewModel.minimizeToMenuBar()
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.84), value: viewModel.viewMode)
        .padding(.horizontal, 14)
        .padding(.top, 11)
        .padding(.bottom, 8)
        .background(
            Color.black.opacity(viewModel.viewMode == .browse ? 0.35 : 0.0)
                .animation(.easeInOut(duration: 0.22), value: viewModel.viewMode)
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(viewModel.viewMode == .browse ? 0.1 : 0.0))
                .frame(height: 1)
                .animation(.easeInOut(duration: 0.22), value: viewModel.viewMode)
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
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.75))
        )
    }

    private func modePill(title: String, icon: String, mode: PlayerViewMode) -> some View {
        let selected = viewModel.viewMode == mode
        return Button {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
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
            .background {
                if selected {
                    Capsule()
                        .fill(Color.white.opacity(0.19))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6))
                        .matchedGeometryEffect(id: "activeModePill", in: modePillNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var moreMenu: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 26, height: 26)

            Image(systemName: "ellipsis")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.82))
                .allowsHitTesting(false)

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
                Button("Minimize to Menu Bar") {
                    viewModel.minimizeToMenuBar()
                }

                Divider()

                Toggle("Show Song in Menu Bar", isOn: $viewModel.showTrackInMenuBar)
                Toggle("Pin Floating Mini-Player", isOn: $viewModel.isPinned)
                Toggle("Launch at Login", isOn: $viewModel.launchAtLogin)

                Menu("Now Playing Card Opens") {
                    ForEach(ActivationTargetMode.allCases, id: \.self) { target in
                        Button {
                            viewModel.cardActivationTarget = target
                        } label: {
                            if viewModel.cardActivationTarget == target {
                                Label(target.displayName, systemImage: "checkmark")
                            } else {
                                Text(target.displayName)
                            }
                        }
                    }
                }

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
                Color.clear
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 26, height: 26)
        }
        .frame(width: 26, height: 26)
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

/// Interactive circular header button with crisp hover highlight and tactile press spring.
private struct LumaHeaderIconButton: View {
    let systemName: String
    let helpText: String
    let isActive: Bool
    let accentColor: Color
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(
                    isActive
                        ? accentColor
                        : Color.white.opacity(isHovering ? 0.96 : 0.76)
                )
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(
                            isActive
                                ? accentColor.opacity(isHovering ? 0.28 : 0.18)
                                : Color.white.opacity(isHovering ? 0.16 : 0.08)
                        )
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isActive
                                ? accentColor.opacity(0.35)
                                : Color.white.opacity(isHovering ? 0.14 : 0.0),
                            lineWidth: 0.75
                        )
                )
        }
        .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.90))
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovering = hovering
            }
        }
        .help(helpText)
    }
}

/// Shared tactile press-scale style for Luma controls.
struct TactileScaleButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
