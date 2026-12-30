import SwiftUI

enum DeviceFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case online = "在线"
    case offline = "离线"
    case pending = "待审批"
    case routers = "路由/出口"
    case updates = "有更新"
    case expiring = "密钥将过期"

    var id: String { rawValue }
}

struct DevicesListView: View {
    @Environment(AppState.self) private var appState
    @State private var searchText = ""
    @State private var filter: DeviceFilter = .all
    @State private var deviceToDelete: TSDevice?
    @State private var isLoading = false

    private var filteredDevices: [TSDevice] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return appState.devices.filter { d in
            let matchesFilter: Bool = {
                switch filter {
                case .all: return true
                case .online: return d.isOnline
                case .offline: return !d.isOnline
                case .pending: return !d.isAuthorized
                case .routers: return !d.allAdvertisedRoutes.isEmpty
                case .updates: return d.updateAvailable == true
                case .expiring: return d.isKeyExpiringSoon || d.isKeyExpired
                }
            }()
            guard matchesFilter else { return false }
            guard !q.isEmpty else { return true }
            return d.name.lowercased().contains(q)
                || d.hostname.lowercased().contains(q)
                || d.addresses.contains { $0.lowercased().contains(q) }
                || (d.user?.lowercased().contains(q) ?? false)
                || (d.tags?.contains { $0.lowercased().contains(q) } ?? false)
        }
        .sorted { lhs, rhs in
            if lhs.isAuthorized != rhs.isAuthorized { return !lhs.isAuthorized }
            if lhs.isOnline != rhs.isOnline { return lhs.isOnline }
            return lhs.shortName.localizedStandardCompare(rhs.shortName) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()

                ScrollView {
                    VStack(spacing: 12) {
                        // Fluid Liquid Glass filter pills
                        GlassEffectContainer(spacing: 8) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(DeviceFilter.allCases) { item in
                                        let isSelected = filter == item
                                        Button {
                                            withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
                                                filter = item
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(item.rawValue)
                                                    .font(.caption.weight(.semibold))
                                                let count = countFor(item)
                                                if count > 0 && item != .all {
                                                    Text("\(count)")
                                                        .font(.caption2.monospacedDigit())
                                                        .foregroundStyle(isSelected ? .white.opacity(0.9) : .secondary)
                                                }
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .foregroundStyle(isSelected ? .white : .primary)
                                            .glassEffect(
                                                isSelected ? .regular.tint(.accentColor).interactive() : .regular.interactive(),
                                                in: .capsule
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 2)
                            }
                        }

                        let results = filteredDevices
                        if results.isEmpty {
                            GlassEmptyState(
                                systemImage: "server.rack",
                                title: appState.devices.isEmpty ? "暂无设备" : "没有匹配的设备",
                                message: appState.devices.isEmpty ? "下拉刷新拉取你的 Tailnet 设备列表。" : "试试清除搜索关键词或切换筛选条件。"
                            )
                            .padding(.horizontal, 16)
                            .padding(.top, 20)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(results) { device in
                                    NavigationLink(value: device) {
                                        DeviceRowCard(device: device)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        if let ipv4 = device.ipv4 {
                                            Button {
                                                appState.copyToClipboard(ipv4, label: "IPv4")
                                            } label: {
                                                Label("复制 IPv4", systemImage: "doc.on.doc")
                                            }
                                        }
                                        Button {
                                            appState.copyToClipboard(device.name, label: "MagicDNS")
                                        } label: {
                                            Label("复制域名", systemImage: "globe")
                                        }
                                        Button {
                                            Task { await toggleAuthorize(device) }
                                        } label: {
                                            Label(
                                                device.isAuthorized ? "取消授权" : "批准加入",
                                                systemImage: device.isAuthorized ? "hand.raised" : "checkmark.shield"
                                            )
                                        }
                                        Divider()
                                        Button(role: .destructive) {
                                            deviceToDelete = device
                                        } label: {
                                            Label("删除设备", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.bottom, 28)
                }
                .refreshable {
                    await reload()
                }
            }
            .navigationTitle("设备 (\(appState.devices.count))")
            .searchable(text: $searchText, prompt: "搜索设备名、IP、用户、tag")
            .navigationDestination(for: TSDevice.self) { device in
                DeviceDetailView(deviceId: device.id, initialDevice: device)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await reload() }
                    } label: {
                        if isLoading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }
                }
            }
            .alert(
                "删除设备？",
                isPresented: Binding(get: { deviceToDelete != nil }, set: { if !$0 { deviceToDelete = nil } }),
                presenting: deviceToDelete
            ) { device in
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) {
                    Task { await deleteDevice(device) }
                }
            } message: { device in
                Text("将从 Tailnet 永久移除 \(device.shortName) (\(device.ipv4 ?? "-"))。")
            }
        }
    }

    private func countFor(_ f: DeviceFilter) -> Int {
        switch f {
        case .all: return appState.devices.count
        case .online: return appState.onlineDevicesCount
        case .offline: return appState.devices.count - appState.onlineDevicesCount
        case .pending: return appState.pendingDevicesCount
        case .routers: return appState.counts.routers
        case .updates: return appState.updatesAvailableCount
        case .expiring: return appState.expiringSoonKeysCount
        }
    }

    private func reload() async {
        isLoading = true
        defer { isLoading = false }
        await appState.refreshDevices()
    }

    private func toggleAuthorize(_ device: TSDevice) async {
        do {
            try await appState.api.setDeviceAuthorized(id: device.id, authorized: !device.isAuthorized)
            appState.showToast(device.isAuthorized ? "已取消授权" : "已批准 \(device.shortName)")
            await reload()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func deleteDevice(_ device: TSDevice) async {
        do {
            try await appState.api.deleteDevice(id: device.id)
            appState.showToast("已删除 \(device.shortName)")
            await reload()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

struct DeviceRowCard: View {
    let device: TSDevice

    var body: some View {
        GlassCard(cornerRadius: 20, padding: 14, tint: !device.isAuthorized ? .orange.opacity(0.08) : nil, interactive: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        Image(systemName: device.osSymbolName)
                            .font(.title3)
                            .foregroundStyle(device.isOnline ? Color.accentColor : .secondary)
                            .frame(width: 40, height: 40)
                            .background((device.isOnline ? Color.accentColor : Color.gray).opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        StatusDot(color: device.isOnline ? .green : .gray, pulse: device.isOnline)
                            .offset(x: 2, y: 2)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(device.shortName)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if !device.isAuthorized {
                                StatusBadge(text: "待审批", color: .orange)
                            }
                        }
                        Text(device.ipv4 ?? "无 IPv4")
                            .font(.subheadline.monospaced())
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                // Wrapped Status Badges (prevents right-edge clipping)
                FlowLayout(spacing: 6) {
                    StatusBadge(text: device.osDisplayName, color: .secondary)
                    if let v = device.clientVersion, !v.isEmpty {
                        StatusBadge(text: "v\(v)", color: device.updateAvailable == true ? .orange : .blue)
                    }
                    if device.advertisesExitNode {
                        StatusBadge(text: device.exitNodeEnabled ? "Exit Node ✓" : "Exit Node 待批", color: device.exitNodeEnabled ? .purple : .orange)
                    }
                    if !device.subnetAdvertisedRoutes.isEmpty {
                        StatusBadge(text: "\(device.subnetAdvertisedRoutes.count) 子网", color: device.pendingRoutes.isEmpty ? .teal : .orange)
                    }
                    if device.keyExpiryDisabled == true {
                        StatusBadge(text: "永不过期", color: .green)
                    } else if device.isKeyExpired {
                        StatusBadge(text: "密钥已过期", color: .red)
                    } else if device.isKeyExpiringSoon {
                        StatusBadge(text: "即将过期", color: .orange)
                    }
                    ForEach(device.tags ?? [], id: \.self) { tag in
                        StatusBadge(text: tag, color: .indigo)
                    }
                }
            }
        }
    }
}
