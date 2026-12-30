import SwiftUI

struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var showProfileEditor = false

    var body: some View {
        ZStack {
            LiquidBackdrop()

            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 36)

                    // Hero Glass Emblem
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(Color.accentColor.opacity(0.20))
                                .frame(width: 96, height: 96)
                                .blur(radius: 16)
                            Image(systemName: "point.3.connected.trianglepath.dotted")
                                .font(.system(size: 42, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 86, height: 86)
                                .glassEffect(.regular.tint(.accentColor.opacity(0.12)), in: .circle)
                        }

                        VStack(spacing: 8) {
                            Text("TailDeck")
                                .font(.largeTitle.bold())
                            Text("iPhone 原生 Tailscale API 控制台")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                            Text("纯控制面管理，覆盖设备、路由、Services、Apps、DNS、ACL、密钥与日志流。")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                        }
                    }

                    // Highlight cards
                    VStack(spacing: 12) {
                        featureRow(icon: "shield.lefthalf.filled", tint: .blue, title: "OAuth 凭据安全托管", desc: "Keychain 硬件级存储，自动续签 1h 短期令牌")
                        featureRow(icon: "square.grid.2x2.fill", tint: .purple, title: "全量 14 大 API v2 模块", desc: "含 Services、Apps、Posture、Log Streaming")
                        featureRow(icon: "sparkles", tint: .teal, title: "iOS 液态玻璃原生交互", desc: "单手审批、滑动操作、一键复制 IP/MagicDNS")
                    }

                    // CTAs
                    VStack(spacing: 12) {
                        Button {
                            showProfileEditor = true
                        } label: {
                            Label("连接我的 Tailscale", systemImage: "plus.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glassProminent)

                        Button {
                            appState.activateDemoMode()
                        } label: {
                            Label("进入演示模式体验", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glass)
                    }
                    .padding(.top, 8)

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
            }
        }
        .sheet(isPresented: $showProfileEditor) {
            ProfileEditorSheet(existingProfile: nil)
        }
    }

    private func featureRow(icon: String, tint: Color, title: String, desc: String) -> some View {
        GlassCard(cornerRadius: 18, padding: 14) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }
}
