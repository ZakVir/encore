import SwiftUI

/// Encore on Apple Watch: a remote and display for the iPhone app (which relays to the Mac). It never plays audio.
@main
struct EncoreWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .tint(.encorePink)
        }
    }
}
