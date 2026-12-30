import SwiftUI

struct AllRoutesView: View {
    @Environment(AppState.self) private var appState

    @State private var updating = Set<String>()

    private var routerDevices: [TSDevice] {
        appState.devices.filter { !$0.allAdvertisedRoutes.isEmpty }
    }

    var body: some View {
        ZStack {
            LiquidBackdrop()

            ScrollView {
                LazyVStack(spacing: 12) {
                    let routers = routerDevices
                    if routers.isEmpty {
                        GlassEmptyState(
                            systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                            title: "暂无通告的路由",
                            message: "当设备通告子网 CIDR 或 Exit Node 后，可在此一站式审批。"
                        )
                    } else {
                        ForEach(routers) { device in
                            GlassCard(cornerRadius: 20, padding: 16) {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Image(systemName: device.osSymbolName)
                                            .foregroundStyle(Color.accentColor)
                                        Text(device.shortName)
                                            .font(.headline)
                                        StatusDot(color: device.isOnline ? .green : .gray, pulse: device.isOnline)
                                        Spacer()
                                        Text(device.ipv4 ?? "-")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }

                                    let hasExit = device.advertisesExitNode
                                    if hasExit {
                                        Toggle(isOn: Binding(
                                            get: { device.exitNodeEnabled },
                                            set: { on in Task { await toggleExitNode(device, enabled: on) } }
                                        )) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text("Exit Node")
                                                    .font(.subheadline.weight(.medium))
                                                Text("0.0.0.0/0 · ::/0")
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }

                                    ForEach(device.subnetAdvertisedRoutes, id: \.self) { cidr in
                                        Toggle(isOn: Binding(
                                            get: { device.allEnabledRoutes.contains(cidr) },
                                            set: { on in Task { await toggleSubnet(device, cidr: cidr, enabled: on) } }
                                        )) {
                                            HStack {
                                                Text(cidr)
                                                    .font(.subheadline.monospaced())
                                                if !device.allEnabledRoutes.contains(cidr) {
                                                    StatusBadge(text: "待批", color: .orange)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .disabled(updating.contains(device.id))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await appState.refreshDevices() }
        }
        .navigationTitle("路由 & Exit Nodes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggleExitNode(_ device: TSDevice, enabled: Bool) async {
        var set = Set(device.allEnabledRoutes)
        let exits: Set<String> = ["0.0.0.0/0", "::/0"]
        if enabled {
            for r in device.allAdvertisedRoutes where exits.contains(r) { set.insert(r) }
        } else {
            set.subtract(exits)
        }
        await updateRoutes(device, routes: Array(set).sorted())
    }

    private func toggleSubnet(_ device: TSDevice, cidr: String, enabled: Bool) async {
        var set = Set(device.allEnabledRoutes)
        if enabled { set.insert(cidr) } else { set.remove(cidr) }
        await updateRoutes(device, routes: Array(set).sorted())
    }

    private func updateRoutes(_ device: TSDevice, routes: [String]) async {
        guard updating.insert(device.id).inserted else { return }
        defer { updating.remove(device.id) }
        do {
            _ = try await appState.api.setDeviceRoutes(id: device.id, routes: routes)
            appState.showToast("已更新 \(device.shortName) 路由")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}
