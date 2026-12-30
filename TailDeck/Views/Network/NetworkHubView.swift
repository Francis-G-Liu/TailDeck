import SwiftUI

struct NetworkHubView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()

                ScrollView {
                    VStack(spacing: 12) {
                        NavigationLink {
                            AllRoutesView()
                        } label: {
                            networkTile(
                                icon: "point.topleft.down.to.point.bottomright.curvepath",
                                tint: .teal,
                                title: "子网与出口路由",
                                subtitle: "跨设备汇总审批子网 CIDR 与出口节点",
                                badge: appState.pendingRoutesCount > 0 ? "\(appState.pendingRoutesCount) 待审批" : nil,
                                badgeColor: .orange
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            ServicesView()
                        } label: {
                            networkTile(
                                icon: "shippingbox.fill",
                                tint: .purple,
                                title: "Services (TailVIP)",
                                subtitle: "虚拟 IP 服务 CRUD、端口配置与 Host 节点审批",
                                badge: "\(appState.services.count) 个",
                                badgeColor: .purple
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            AppsConnectorsView()
                        } label: {
                            networkTile(
                                icon: "app.connected.to.app.below.fill",
                                tint: .indigo,
                                title: "Apps 连接器",
                                subtitle: "可视化管理域名路由、预设应用与连接器节点",
                                badge: "ACL 驱动",
                                badgeColor: .indigo
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            DNSConfigView()
                        } label: {
                            networkTile(
                                icon: "globe",
                                tint: .blue,
                                title: "DNS 完整配置",
                                subtitle: "MagicDNS、全局 NS、搜索域、Split DNS 与覆盖本地 DNS",
                                badge: nil,
                                badgeColor: .blue
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            ACLEditorView()
                        } label: {
                            networkTile(
                                icon: "lock.doc.fill",
                                tint: .orange,
                                title: "ACL 访问控制策略",
                                subtitle: "HuJSON 编辑器、在线校验、规则预览与 ETag 安全保存",
                                badge: nil,
                                badgeColor: .orange
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("网络")
        }
    }

    private func networkTile(icon: String, tint: Color, title: String, subtitle: String, badge: String?, badgeColor: Color) -> some View {
        GlassCard(cornerRadius: 22, padding: 16, tint: tint.opacity(0.06), interactive: true) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(tint)
                    .frame(width: 46, height: 46)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        if let badge {
                            StatusBadge(text: badge, color: badgeColor)
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
