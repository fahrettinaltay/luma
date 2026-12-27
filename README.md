<p align="left">
  <img src="assets/icon.png" alt="Luma app icon" width="76" />
</p>

# Luma

<p align="left">
  <strong>English</strong> · <a href="README.tr.md">Türkçe</a>
</p>

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![CI](https://github.com/fahrettinaltay/luma/actions/workflows/ci.yml/badge.svg)](https://github.com/fahrettinaltay/luma/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-F43F5E.svg)](LICENSE)
[![GitHub Sponsors](https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=github-sponsors&logoColor=white)](https://github.com/sponsors/fahrettinaltay)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/fahrettinaltay)

**Luma** is a lightweight, native macOS menu bar player for **YouTube Music** built with Swift, AppKit, SwiftUI, and WebKit — zero Electron overhead, dynamic album-art frosted glass aesthetics, and full macOS hardware media integration.

---

## Features

- **Dual-Mode Interface (Mini + Browse):** Enjoy a compact Frosted Glass **Mini-Player** for daily playback, or smoothly morph into the full **YouTube Music** browser with a single click — complete with a dedicated **Minimize to Menu Bar (`−` / `⌘M`)** control in both modes.
- **Uninterrupted Background Playback:** Uses a persistent `WKWebView` engine so audio keeps playing seamlessly when switching between Mini and Browse modes or minimizing to the menu bar.
- **Dynamic Ambient Frosted Glass:** Extracts the dominant color from the current album cover (`CIAreaAverage`) and softly illuminates the native `NSVisualEffectView` glass panel.
- **macOS Media Keys, AirPods & Control Center:** Integrates cleanly with macOS Control Center, AirPods taps, and F7/F8/F9 media keys through a single unified `MediaSession` pipeline (with dedicated Previous/Next track buttons and zero duplicate Control Center cards).
- **Pin Floating Mini-Player:** Pin Luma to float always-on-top across macOS Spaces, drag it anywhere on screen, and remember its position automatically.
- **Live Menu Bar Now Playing:** Optionally displays the current `Song · Artist` right beside the menu bar icon, plus right-click quick controls (Play/Pause, Next, Previous, Pin, Launch at Login).
- **100% Local & Private:** Connects directly to `music.youtube.com` using native persistent cookies — no third-party servers, telemetry, or tracking.

---

## Installation

### Requirements
- macOS 13.0 (Ventura) or newer
- Swift 5.9+ (Xcode Command Line Tools: `xcode-select --install`)

### One-Command Install (Recommended)

```bash
git clone https://github.com/fahrettinaltay/luma.git
cd luma
./install.sh
```

This compiles `Luma.app` in release mode, installs it to `~/Applications/Luma.app`, configures a `LaunchAgent` to start silently at login, and launches Luma immediately.

### Preview Without Signing In (Demo Mode)

```bash
swift run Luma --demo
```

---

## Architecture

Luma is structured as a modular **Swift Package** following **SOLID** principles and Clean Architecture:

```text
Sources/
├── Luma/
│   └── LumaApp.swift                        # Composition Root (DI & Demo/Live switch)
└── LumaCore/
    ├── Domain/
    │   ├── PlaybackState.swift              # Immutable playback snapshot & Retina artwork upgrade
    │   └── Protocols.swift                  # Segregated protocols (ISP & DIP)
    ├── Engine/
    │   ├── YouTubeMusicBridgeScript.swift   # Lightweight JS MediaSession + DOM observer
    │   ├── YouTubeMusicEngine.swift         # Persistent WKWebView playback engine
    │   └── DemoMusicEngine.swift            # Deterministic engine for --demo & unit tests
    ├── System/
    │   ├── ArtworkLoader.swift              # Image cache & CIAreaAverage ambient glow extractor
    │   ├── NowPlayingCoordinator.swift      # MPNowPlayingInfoCenter & MPRemoteCommandCenter
    │   ├── LumaPanelWindow.swift            # Anchored popover & pinned floating NSPanel + geometry
    │   ├── LaunchAgentManager.swift         # macOS LaunchAgent lifecycle
    │   └── UserDefaultsPreferencesStore.swift
    └── Presentation/
        ├── PlayerViewModel.swift            # Reactive playback & preference state
        ├── GlassBackdropView.swift          # Native NSVisualEffectView + ambient halo
        ├── WebViewContainer.swift           # Persistent WKWebView SwiftUI host
        ├── MiniPlayerView.swift             # Frosted Glass Mini-Player UI
        ├── LumaPopoverView.swift            # Dual-mode container & glass header
        ├── StatusBarController.swift        # Menu bar icon, track label & quick context menu
        └── AppDelegate.swift                # Window morphing & outside-click dismissal
Tests/
└── LumaTests/
    └── LumaCoreTests.swift                  # Swift Testing unit test suite
```

### Running Tests

```bash
swift test --enable-swift-testing --disable-xctest
```

---

## Uninstall

```bash
./uninstall.sh          # Stops LaunchAgent and removes ~/Applications/Luma.app
./uninstall.sh --purge  # Also removes logs and saved preferences
```

---

## Support

If **Luma** makes your daily music listening better and you'd like to support independent open-source macOS tools:

[![GitHub Sponsors](https://img.shields.io/badge/💖%20Sponsor%20on%20GitHub-fahrettinaltay-EA4AAA?style=for-the-badge&logo=github-sponsors&logoColor=white)](https://github.com/sponsors/fahrettinaltay)
[![Buy Me a Coffee](https://img.shields.io/badge/☕%20Buy%20Me%20a%20Coffee-fahrettinaltay-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/fahrettinaltay)

---

## License

MIT © 2026 [Fahrettin Altay](https://github.com/fahrettinaltay)
