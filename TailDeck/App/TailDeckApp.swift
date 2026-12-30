import SwiftUI

@main
struct TailDeckApp: App {
    @State private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .onChange(of: scenePhase, initial: true) { _, newPhase in
                    if newPhase == .background {
                        appState.lockIfNeeded()
                    } else if newPhase == .active && appState.isLocked {
                        Task { await appState.unlockIfNeeded() }
                    }
                }
        }
    }
}
