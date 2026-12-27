import AppKit
import SwiftUI

/// Sleek Frosted Glass Mini-Player displaying dynamic album art, scrubbable timeline,
/// transport controls, and volume slider.
public struct MiniPlayerView: View {
    @ObservedObject var viewModel: PlayerViewModel

    public init(viewModel: PlayerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(spacing: 14) {
            artworkHero
            trackInfoRow
            progressSection
            transportControls
            volumeSection
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    // MARK: - Artwork Hero

    private var artworkHero: some View {
        ZStack {
            if let image = viewModel.artworkImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 164, height: 164)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                    )
                    .shadow(color: viewModel.ambientColor.swiftUIColor.opacity(0.45), radius: 22, x: 0, y: 12)
                    .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 8)
                    .scaleEffect(viewModel.state.isPlaying ? 1.0 : 0.94)
                    .animation(.spring(response: 0.36, dampingFraction: 0.78), value: viewModel.state.isPlaying)
                    .id(viewModel.state.artworkURL ?? "artwork")
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                idleArtworkPlaceholder
                    .transition(.opacity)
            }

            if let toast = viewModel.feedbackToast {
                HStack(spacing: 5) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 10.5, weight: .bold))
                    Text(toast)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(Color.black.opacity(0.72))
                        .overlay(
                            Capsule()
                                .strokeBorder(viewModel.ambientColor.swiftUIColor.opacity(0.6), lineWidth: 1)
                        )
                )
                .shadow(color: Color.black.opacity(0.4), radius: 8, x: 0, y: 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 8)
            }
        }
        .animation(.easeInOut(duration: 0.32), value: viewModel.state.artworkURL)
        .animation(.spring(response: 0.28, dampingFraction: 0.8), value: viewModel.feedbackToast)
        .frame(height: 168)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                viewModel.viewMode = .browse
            }
        }
        .help("Open in Browse")
    }

    private var idleArtworkPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            viewModel.ambientColor.swiftUIColor.opacity(0.32),
                            Color.white.opacity(0.06)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )

            VStack(spacing: 10) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(Color.white.opacity(0.82))

                Button(action: { viewModel.viewMode = .browse }) {
                    Text("Open YouTube Music")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 164, height: 164)
        .shadow(color: Color.black.opacity(0.35), radius: 14, x: 0, y: 8)
    }

    // MARK: - Track Info

    private var trackInfoRow: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.state.hasTrack ? viewModel.state.title : "Not Playing")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(subtitleText)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button(action: viewModel.toggleLike) {
                Image(systemName: viewModel.state.isLiked ? "hand.thumbsup.fill" : "hand.thumbsup")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(
                        viewModel.state.isLiked
                            ? viewModel.ambientColor.swiftUIColor
                            : Color.white.opacity(0.68)
                    )
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.88))
            .help(viewModel.state.isLiked ? "Liked" : "Like song")
            .disabled(!viewModel.state.hasTrack)
            .opacity(viewModel.state.hasTrack ? 1 : 0.4)
        }
    }

    private var subtitleText: String {
        if !viewModel.state.hasTrack {
            return "Sign in or pick a song in Browse"
        }
        if !viewModel.state.artist.isEmpty {
            return viewModel.state.artist
        }
        return viewModel.state.album.isEmpty ? "YouTube Music" : viewModel.state.album
    }

    // MARK: - Progress Bar

    private var progressSection: some View {
        VStack(spacing: 5) {
            InteractiveCapsuleSlider(
                value: viewModel.displayedProgress,
                accentColor: .white,
                onEditingChanged: { fraction, finished in
                    let target = fraction * viewModel.state.duration
                    if finished {
                        viewModel.commitScrubbing(to: target)
                    } else {
                        viewModel.beginScrubbing(at: target)
                    }
                }
            )
            .disabled(viewModel.state.duration <= 0)

            HStack {
                Text(TimeFormatting.format(viewModel.displayedCurrentTime))
                Spacer()
                Text(TimeFormatting.format(viewModel.state.duration))
            }
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.55))
        }
    }

    // MARK: - Transport Controls

    private var transportControls: some View {
        let shuffleHighlighted = viewModel.state.isShuffled || viewModel.shufflePulseActive
        let repeatHighlighted = viewModel.state.repeatMode != .off

        return HStack(spacing: 16) {
            Button(action: viewModel.toggleShuffle) {
                VStack(spacing: 3) {
                    ZStack {
                        Circle()
                            .fill(
                                shuffleHighlighted
                                    ? viewModel.ambientColor.swiftUIColor.opacity(0.24)
                                    : Color.white.opacity(0.06)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        shuffleHighlighted
                                            ? viewModel.ambientColor.swiftUIColor.opacity(0.75)
                                            : Color.clear,
                                        lineWidth: 1
                                    )
                            )
                            .frame(width: 30, height: 30)

                        Image(systemName: "shuffle")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(
                                shuffleHighlighted
                                    ? viewModel.ambientColor.swiftUIColor
                                    : Color.white.opacity(0.68)
                            )
                    }
                    .scaleEffect(viewModel.shufflePulseActive ? 1.12 : 1.0)
                    .animation(.spring(response: 0.22, dampingFraction: 0.6), value: viewModel.shufflePulseActive)

                    Circle()
                        .fill(shuffleHighlighted ? viewModel.ambientColor.swiftUIColor : Color.clear)
                        .frame(width: 4, height: 4)
                }
            }
            .buttonStyle(.plain)
            .help(shuffleHighlighted ? "Shuffle Active" : "Shuffle Queue")

            Button(action: viewModel.previousTrack) {
                Image(systemName: "backward.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.86))
            .help("Previous Track")

            Button(action: viewModel.playPause) {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 48, height: 48)
                        .shadow(color: viewModel.ambientColor.swiftUIColor.opacity(0.35), radius: 12, x: 0, y: 4)
                        .shadow(color: Color.black.opacity(0.32), radius: 10, x: 0, y: 4)

                    Image(systemName: viewModel.state.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.9))
                        .offset(x: viewModel.state.isPlaying ? 0 : 1.5)
                        .animation(.easeOut(duration: 0.14), value: viewModel.state.isPlaying)
                }
            }
            .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.90))
            .help(viewModel.state.isPlaying ? "Pause" : "Play")

            Button(action: viewModel.nextTrack) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.86))
            .help("Next Track")

            Button(action: viewModel.cycleRepeat) {
                VStack(spacing: 3) {
                    ZStack {
                        Circle()
                            .fill(
                                repeatHighlighted
                                    ? viewModel.ambientColor.swiftUIColor.opacity(0.24)
                                    : Color.white.opacity(0.06)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        repeatHighlighted
                                            ? viewModel.ambientColor.swiftUIColor.opacity(0.75)
                                            : Color.clear,
                                        lineWidth: 1
                                    )
                            )
                            .frame(width: 30, height: 30)

                        Image(systemName: repeatSymbol)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(
                                repeatHighlighted
                                    ? viewModel.ambientColor.swiftUIColor
                                    : Color.white.opacity(0.68)
                            )
                    }

                    Circle()
                        .fill(repeatHighlighted ? viewModel.ambientColor.swiftUIColor : Color.clear)
                        .frame(width: 4, height: 4)
                }
            }
            .buttonStyle(.plain)
            .help("Repeat")
        }
    }

    private var repeatSymbol: String {
        switch viewModel.state.repeatMode {
        case .one: return "repeat.1"
        case .all, .off: return "repeat"
        }
    }

    // MARK: - Volume

    private var volumeSection: some View {
        HStack(spacing: 10) {
            Button(action: viewModel.toggleMute) {
                Image(systemName: volumeIcon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .frame(width: 18)
            }
            .buttonStyle(.plain)
            .help(viewModel.state.isMuted ? "Unmute" : "Mute")

            InteractiveCapsuleSlider(
                value: viewModel.state.isMuted ? 0 : viewModel.state.volume,
                accentColor: Color.white.opacity(0.86),
                onEditingChanged: { fraction, _ in
                    viewModel.setVolume(fraction)
                }
            )

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.45))
                .frame(width: 16)
        }
    }

    private var volumeIcon: String {
        if viewModel.state.isMuted || viewModel.state.volume <= 0.01 {
            return "speaker.slash.fill"
        }
        if viewModel.state.volume < 0.45 {
            return "speaker.wave.1.fill"
        }
        return "speaker.wave.2.fill"
    }
}

/// Custom thin macOS-style interactive scrub bar with smooth hover expansion.
struct InteractiveCapsuleSlider: View {
    let value: Double
    let accentColor: Color
    let onEditingChanged: (Double, Bool) -> Void

    @State private var isHovering = false
    @State private var isDragging = false

    var body: some View {
        GeometryReader { geo in
            let clamped = min(max(value, 0), 1)
            let height: CGFloat = (isHovering || isDragging) ? 6 : 4

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: height)

                Capsule()
                    .fill(accentColor)
                    .frame(width: max(0, geo.size.width * clamped), height: height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.14), value: isHovering || isDragging)
            .onHover { hovering in
                isHovering = hovering
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isDragging = true
                        let fraction = min(max(Double(gesture.location.x / max(geo.size.width, 1)), 0), 1)
                        onEditingChanged(fraction, false)
                    }
                    .onEnded { gesture in
                        isDragging = false
                        let fraction = min(max(Double(gesture.location.x / max(geo.size.width, 1)), 0), 1)
                        onEditingChanged(fraction, true)
                    }
            )
        }
        .frame(height: 16)
    }
}
