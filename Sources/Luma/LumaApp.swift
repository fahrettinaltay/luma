import AppKit
import LumaCore
import WebKit

@main
struct LumaApp {
    @MainActor
    static func main() {
        let isDemo = CommandLine.arguments.contains("--demo")
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let preferences = UserDefaultsPreferencesStore()
        let loginItems = LaunchAgentManager()

        let engine: MusicPlayerControlling
        let webView: WKWebView?

        if isDemo {
            let demoEngine = DemoMusicEngine(autoTick: true)
            engine = demoEngine
            webView = nil
            let viewModel = PlayerViewModel(
                engine: engine,
                preferences: preferences,
                loginItems: loginItems,
                enableNowPlaying: false
            )
            demoEngine.emitCurrentState()

            let delegate = AppDelegate(
                viewModel: viewModel,
                preferences: preferences,
                webView: webView,
                openOnLaunch: true
            )
            app.delegate = delegate
            withExtendedLifetime(delegate) {
                app.run()
            }
            return
        }

        let liveEngine = YouTubeMusicEngine()
        engine = liveEngine
        webView = liveEngine.webView

        // WKWebView natively publishes a macOS MediaRemote / Control Center session via
        // navigator.mediaSession. Disabling the duplicate MPNowPlayingInfoCenter bridge in
        // live WebKit mode prevents Luma from appearing twice in macOS Control Center.
        let viewModel = PlayerViewModel(
            engine: engine,
            preferences: preferences,
            loginItems: loginItems,
            enableNowPlaying: false
        )

        let delegate = AppDelegate(
            viewModel: viewModel,
            preferences: preferences,
            webView: webView,
            openOnLaunch: true
        )

        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
