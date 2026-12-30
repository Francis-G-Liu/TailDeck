import SwiftUI

struct AdminHubView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()

                ScrollView {
                    VStack(spacing: 12) {
                        NavigationLink { UsersListView() } label: {
                            adminRow(icon: "person.3.fill", tint: .blue, title: "成员管理 (Users)", subtitle: "审批、停用、恢复、角色变更与删除", badge: appState.pendingUsersCount > 0 ? "\(appState.pendingUsersCount) 待审" : nil, badgeColor: .orange)
                        }.buttonStyle(.plain)

                        NavigationLink { TailnetSettingsView() } label: {
                            adminRow(icon: "gearshape.2.fill", tint: .teal, title: "Tailnet 全局设置与联系人", subtitle: "审批开关、自动更新、密钥周期、HTTPS、联系人")
                        }.buttonStyle(.plain)

                        NavigationLink { PostureIntegrationsView() } label: {
                            adminRow(icon: "checkmark.shield.fill", tint: .green, title: "Device Posture 集成", subtitle: "CrowdStrike / Fleet / Intune / Jamf 第三方集成")
                        }.buttonStyle(.plain)

                        NavigationLink { WebhooksView() } label: {
                            adminRow(icon: "bell.badge.waveform.fill", tint: .orange, title: "Webhooks 事件推送", subtitle: "订阅 16+ 事件、测试推送、轮换 Secret")
                        }.buttonStyle(.plain)

                        NavigationLink { LogsAndStreamView() } label: {
                            adminRow(icon: "doc.text.magnifyingglass", tint: .purple, title: "审计日志、流量日志与日志流", subtitle: "检索日志、配置 S3/GCS/Splunk/Datadog Log Stream")
                        }.buttonStyle(.plain)

                        NavigationLink { AWSExternalIDView() } label: {
                            adminRow(icon: "cloud.fill", tint: .yellow, title: "AWS External ID", subtitle: "生成外部 ID 并校验 IAM Trust Policy")
                        }.buttonStyle(.plain)

                        NavigationLink { ManagedTailnetsView() } label: {
                            adminRow(icon: "square.stack.3d.up.fill", tint: .indigo, title: "API-only Tailnets (组织)", subtitle: "列出、创建隔离 Tailnet 并自动保存凭据")
                        }.buttonStyle(.plain)

                        NavigationLink { ProfilesSettingsView() } label: {
                            adminRow(icon: "person.2.badge.gearshape.fill", tint: .gray, title: "账号 Profile 与安全锁", subtitle: "切换多 Tailnet、演示模式、Face ID 锁定")
                        }.buttonStyle(.plain)

                        // Web-only Console shortcuts
                        GlassCard(cornerRadius: 20, padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("仅限 Web 控制台的项（一键 Safari）")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 8) {
                                    webShortcut("账单", url: "https://login.tailscale.com/admin/settings/billing")
                                    webShortcut("SSO / IdP", url: "https://login.tailscale.com/admin/settings/user-management")
                                    webShortcut("域名", url: "https://login.tailscale.com/admin/settings/general")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("管理")
        }
    }

    private func adminRow(icon: String, tint: Color, title: String, subtitle: String, badge: String? = nil, badgeColor: Color = .blue) -> some View {
        GlassCard(cornerRadius: 20, padding: 14, interactive: true) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        if let badge { StatusBadge(text: badge, color: badgeColor) }
                    }
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    private func webShortcut(_ title: String, url: String) -> some View {
        Button {
            if let u = URL(string: url) { openURL(u) }
        } label: {
            Label(title, systemImage: "safari")
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.small)
    }
}
