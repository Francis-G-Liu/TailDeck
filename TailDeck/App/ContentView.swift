import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        ZStack {
            if appState.isLocked {
                BiometricLockOverlay()
            } else if appState.activeProfile == nil {
                OnboardingView()
            } else {
                TabView(selection: $state.selectedTab) {
                    Tab("总览", systemImage: "sparkles.rectangle.stack", value: MainTab.overview) {
                        OverviewView()
                    }
                    Tab("设备", systemImage: "server.rack", value: MainTab.devices) {
                        DevicesListView()
                    }
                    .badge(appState.pendingDevicesCount)

                    Tab("网络", systemImage: "network", value: MainTab.network) {
                        NetworkHubView()
                    }
                    .badge(appState.pendingRoutesCount)

                    Tab("凭据", systemImage: "key.horizontal", value: MainTab.keys) {
                        KeysHubView()
                    }

                    Tab("管理", systemImage: "slider.horizontal.3", value: MainTab.admin) {
                        AdminHubView()
                    }
                    .badge(appState.pendingUsersCount)
                }
                .tabBarMinimizeBehavior(.onScrollDown)
                .id(appState.sessionID)
                .task { await appState.refreshOverview() }
            }

            if appState.isShowingWelcome && !appState.isLocked {
                WelcomeSplashView {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        appState.isShowingWelcome = false
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.02)))
                .zIndex(85)
            }

            if !appState.isLocked, let toast = appState.toast {
                VStack {
                    Spacer()
                    FloatingToastView(toast: toast)
                        .padding(.bottom, 76)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .zIndex(100)
                .allowsHitTesting(false)
            }
        }
    }
}
