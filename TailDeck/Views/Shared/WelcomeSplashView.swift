import SwiftUI

struct WelcomeSplashView: View {
    @Environment(AppState.self) private var appState
    let onDismiss: () -> Void

    @State private var appeared = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            LiquidBackdrop()

            VStack(spacing: 26) {
                Spacer()

                // Animated Liquid Glass Brand Emblem
                ZStack {
                    Circle()
                        .stroke(Color.accentColor.opacity(0.22), lineWidth: 1.5)
                        .frame(width: pulse ? 156 : 112, height: pulse ? 156 : 112)
                        .opacity(pulse ? 0.0 : 0.75)

                    Circle()
                        .fill(Color.accentColor.opacity(0.24))
                        .frame(width: 118, height: 118)
                        .blur(radius: 22)

                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 50, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 102, height: 102)
                        .glassEffect(.regular.tint(.accentColor.opacity(0.14)), in: .circle)
                }
                .scaleEffect(appeared ? 1.0 : 0.84)
                .opacity(appeared ? 1.0 : 0.0)

                VStack(spacing: 10) {
                    Text(appState.activeProfile == nil ? "欢迎使用 TailDeck" : "欢迎回来")
                        .font(.largeTitle.bold())
                        .opacity(appeared ? 1.0 : 0.0)
                        .offset(y: appeared ? 0 : 12)

                    Text("Tailscale 纯 API 移动控制台")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .opacity(appeared ? 1.0 : 0.0)
                        .offset(y: appeared ? 0 : 10)

                    if let profile = appState.activeProfile {
                        HStack(spacing: 6) {
                            StatusDot(color: profile.isDemo ? .purple : .green, pulse: true)
                            Text(profile.name)
                                .font(.subheadline.weight(.semibold))
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(profile.tailnet)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassEffect(.regular.tint(profile.isDemo ? .purple.opacity(0.12) : .green.opacity(0.10)), in: .capsule)
                        .padding(.top, 6)
                        .opacity(appeared ? 1.0 : 0.0)
                    }
                }

                Spacer()

                VStack(spacing: 10) {
                    Button {
                        onDismiss()
                    } label: {
                        Text("进入控制台")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 22)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.glass)
                    .opacity(appeared ? 1.0 : 0.0)

                    Text("点击任意位置跳过 · v1.0.0")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .opacity(appeared ? 1.0 : 0.0)
                }
                .padding(.bottom, 34)
            }
            .padding(.horizontal, 24)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onDismiss()
        }
        .onAppear {
            withAnimation(.spring(duration: 0.65, bounce: 0.25)) {
                appeared = true
            }
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(1900))
            if !Task.isCancelled {
                onDismiss()
            }
        }
    }
}
