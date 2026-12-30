import SwiftUI

struct ProfilesSettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var showAddProfile = false
    @State private var editingProfile: TailnetProfile?

    var body: some View {
        @Bindable var state = appState

        ZStack {
            LiquidBackdrop()
            Form {
                Section("Tailnet Profiles") {
                    ForEach(appState.profiles) { profile in
                        HStack {
                            Button {
                                appState.selectProfile(profile)
                                appState.showToast("已切换至 \(profile.name)")
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(profile.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                            if profile.isDemo { DemoModePill() }
                                        }
                                        Text("\(profile.tailnet) · \(profile.authMethod == .oauth ? "OAuth" : "API Key")")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if appState.activeProfile?.id == profile.id {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            if !profile.isDemo {
                                Button {
                                    editingProfile = profile
                                } label: {
                                    Image(systemName: "pencil")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .swipeActions {
                            Button("删除", role: .destructive) {
                                appState.deleteProfile(profile)
                            }
                        }
                    }

                    Button {
                        showAddProfile = true
                    } label: {
                        Label("添加 Tailnet 账号", systemImage: "plus.circle.fill")
                    }

                    if !appState.profiles.contains(where: \.isDemo) {
                        Button {
                            appState.activateDemoMode()
                        } label: {
                            Label("开启演示模式 (Demo)", systemImage: "sparkles")
                        }
                    }
                }

                Section("安全与体验") {
                    Toggle("切回前台时要求 \(BiometricService.biometryLabel)", isOn: $state.biometricLockEnabled)
                        .disabled(!BiometricService.canUseBiometrics)
                    Toggle("启动时显示欢迎页", isOn: $state.showWelcomeSplashOnLaunch)
                    Button {
                        dismiss()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            withAnimation(.easeInOut(duration: 0.3)) {
                                appState.isShowingWelcome = true
                            }
                        }
                    } label: {
                        Label("预览欢迎页", systemImage: "sparkles")
                    }
                }

                Section("关于 TailDeck") {
                    LabeledContent("定位", value: "纯 API 控制面控制台")
                    LabeledContent("API 版本", value: "Tailscale API v2 (14 大资源域)")
                    LabeledContent("视觉设计", value: "iOS 26+ Native Liquid Glass")
                    LabeledContent("凭据存储", value: "iOS Keychain (仅本机)")
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("账号与安全")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddProfile) {
            ProfileEditorSheet(existingProfile: nil)
        }
        .sheet(item: $editingProfile) { p in
            ProfileEditorSheet(existingProfile: p)
        }
    }
}
