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

        let viewModel = PlayerViewModel(
            engine: engine,
            preferences: preferences,
            loginItems: loginItems,
            enableNowPlaying: true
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
