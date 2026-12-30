import SwiftUI

struct OverviewView: View {
    @Environment(AppState.self) private var appState
    @State private var showCreateKey = false
    @State private var showProfileSwitcher = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()

                ScrollView {
                    VStack(spacing: 16) {
                        // Header Profile Pill
                        profileHeaderCard

                        if let error = appState.lastError {
                            GlassCard(cornerRadius: 18, padding: 14, tint: .red.opacity(0.12)) {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.red)
                                    Text(error)
                                        .font(.caption)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Button("重试") {
                                        Task { await appState.refreshOverview() }
                                    }
                                    .buttonStyle(.glass)
                                    .controlSize(.small)
                                }
                            }
                        }

                        // KPI Grid
                        LazyVGrid(columns: columns, spacing: 12) {
                            Button {
                                appState.selectedTab = .devices
                            } label: {
                                GlassMetricTile(
                                    title: "在线设备",
                                    value: "\(appState.onlineDevicesCount)",
                                    subtitle: "共 \(appState.devices.count) 台节点",
                                    systemImage: "circle.fill",
                                    tint: .green
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.selectedTab = .devices
                            } label: {
                                GlassMetricTile(
                                    title: "待审批设备",
                                    value: "\(appState.pendingDevicesCount)",
                                    subtitle: appState.pendingDevicesCount > 0 ? "需要管理员批准" : "全部已就绪",
                                    systemImage: "checkmark.shield.fill",
                                    tint: appState.pendingDevicesCount > 0 ? .orange : .blue
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.selectedTab = .network
                            } label: {
                                GlassMetricTile(
                                    title: "待启用路由",
                                    value: "\(appState.pendingRoutesCount)",
                                    subtitle: "\(appState.services.count) 个 VIP Services",
                                    systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                                    tint: appState.pendingRoutesCount > 0 ? .purple : .teal
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.selectedTab = .devices
                            } label: {
                                GlassMetricTile(
                                    title: "可更新 / 将过期",
                                    value: "\(appState.updatesAvailableCount) / \(appState.expiringSoonKeysCount)",
                                    subtitle: "客户端更新 · 密钥提醒",
                                    systemImage: "arrow.triangle.2.circlepath.circle.fill",
                                    tint: (appState.expiringSoonKeysCount > 0) ? .orange : .indigo
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // Pending Actions Strip
                        if appState.pendingDevicesCount > 0 || appState.pendingUsersCount > 0 {
                            pendingActionSection
                        }

                        // Quick Actions Glass Container
                        quickActionsSection

                        // Recent Audit Logs
                        recentLogsSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .refreshable {
                    await appState.refreshOverview()
                }
            }
            .navigationTitle("总览")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showProfileSwitcher = true
                    } label: {
                        Image(systemName: "person.2.badge.gearshape")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await appState.refreshOverview() }
                    } label: {
                        if appState.isRefreshingSummary {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }
            .sheet(isPresented: $showCreateKey) {
                CreateAuthKeySheet(suggestedTags: appState.knownTags) { _ in
                    Task { await appState.refreshOverview() }
                }
            }
            .sheet(isPresented: $showProfileSwitcher) {
                NavigationStack {
                    ProfilesSettingsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { showProfileSwitcher = false }
                            }
                        }
                }
            }
        }
    }

    private var profileHeaderCard: some View {
        GlassCard(cornerRadius: 22, padding: 14, tint: .accentColor.opacity(0.08)) {
            HStack(spacing: 12) {
                Image(systemName: "network.badge.shield.half.filled")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 44, height: 44)
                    .background(Color.accentColor.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.activeProfile?.name ?? "未选择")
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(appState.activeProfile?.tailnet ?? "-")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        if appState.activeProfile?.isDemo == true {
                            DemoModePill()
                        }
                    }
                }
                Spacer()
                Button("切换") {
                    showProfileSwitcher = true
                }
                .buttonStyle(.glass)
                .controlSize(.small)
            }
        }
    }

    private var pendingActionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("待办审批")
                .font(.headline)
                .padding(.horizontal, 4)

            ForEach(appState.devices.filter { !$0.isAuthorized }) { device in
                GlassCard(cornerRadius: 18, padding: 12, tint: .orange.opacity(0.12)) {
                    HStack(spacing: 12) {
                        Image(systemName: device.osSymbolName)
                            .font(.title3)
                            .foregroundStyle(.orange)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.shortName)
                                .font(.subheadline.weight(.semibold))
                            Text("\(device.ipv4 ?? "-") · 等待设备授权")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("批准") {
                            Task { await approveDevice(device) }
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.small)
                    }
                }
            }

            ForEach(appState.users.filter(\.isNeedsApproval)) { user in
                GlassCard(cornerRadius: 18, padding: 12, tint: .orange.opacity(0.12)) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.badge.clock.fill")
                            .font(.title3)
                            .foregroundStyle(.orange)
                            .frame(width: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.displayName ?? user.loginName ?? user.id)
                                .font(.subheadline.weight(.semibold))
                            Text("\(user.loginName ?? "-") · 等待成员批准")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("批准") {
                            Task { await approveUser(user) }
                        }
                        .buttonStyle(.glassProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("快捷操作")
                .font(.headline)
                .padding(.horizontal, 4)

            GlassEffectContainer(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        Button {
                            showCreateKey = true
                        } label: {
                            Label("新建 Auth Key", systemImage: "key.fill")
                                .font(.subheadline.weight(.medium))
                        }
                        .buttonStyle(.glassProminent)

                        Button {
                            appState.selectedTab = .network
                        } label: {
                            Label("管理 Services", systemImage: "shippingbox.fill")
                                .font(.subheadline.weight(.medium))
                        }
                        .buttonStyle(.glass)

                        Button {
                            appState.selectedTab = .network
                        } label: {
                            Label("管理 Apps", systemImage: "app.connected.to.app.below.fill")
                                .font(.subheadline.weight(.medium))
                        }
                        .buttonStyle(.glass)

                        Button {
                            appState.selectedTab = .admin
                        } label: {
                            Label("审计日志", systemImage: "list.bullet.rectangle")
                                .font(.subheadline.weight(.medium))
                        }
                        .buttonStyle(.glass)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var recentLogsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近审计动态")
                    .font(.headline)
                Spacer()
                Button("查看全部") {
                    appState.selectedTab = .admin
                }
                .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 4)

            if appState.recentLogs.isEmpty {
                GlassCard(cornerRadius: 18, padding: 16) {
                    Text("暂无最近审计日志（或当前凭据未勾选 logs:configuration:read）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                GlassCard(cornerRadius: 20, padding: 14) {
                    VStack(spacing: 12) {
                        ForEach(Array(appState.recentLogs.enumerated()), id: \.element.id) { idx, log in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: iconForAction(log.action))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(colorForAction(log.action))
                                    .frame(width: 26, height: 26)
                                    .background(colorForAction(log.action).opacity(0.14), in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(log.action ?? "EVENT") · \(log.target?.name ?? log.target?.type ?? "-")")
                                        .font(.caption.weight(.semibold))
                                        .lineLimit(1)
                                    Text("\(log.actor?.loginName ?? "system") · \(TSDateParser.relativeString(from: log.date))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            if idx < appState.recentLogs.count - 1 {
                                Divider().opacity(0.4)
                            }
                        }
                    }
                }
            }
        }
    }

    private func approveDevice(_ device: TSDevice) async {
        do {
            try await appState.api.setDeviceAuthorized(id: device.id, authorized: true)
            appState.showToast("已批准 \(device.shortName)")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func approveUser(_ user: TSUser) async {
        do {
            try await appState.api.approveUser(id: user.id)
            appState.showToast("已批准成员 \(user.displayName ?? user.loginName ?? user.id)")
            await appState.refreshUsers()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func iconForAction(_ action: String?) -> String {
        switch (action ?? "").uppercased() {
        case "CREATE", "UPSERT": return "plus"
        case "DELETE", "REVOKE": return "trash"
        case "EXPIRE": return "clock.badge.exclamationmark"
        default: return "pencil"
        }
    }

    private func colorForAction(_ action: String?) -> Color {
        switch (action ?? "").uppercased() {
        case "CREATE", "UPSERT": return .green
        case "DELETE", "REVOKE": return .red
        case "EXPIRE": return .orange
        default: return .blue
        }
    }
}
