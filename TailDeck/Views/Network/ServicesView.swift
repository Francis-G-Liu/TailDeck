import SwiftUI

struct ServicesView: View {
    @Environment(AppState.self) private var appState
    @State private var services: [TSService] = []
    @State private var isLoading = false
    @State private var showEditor = false
    @State private var editingService: TSService?
    @State private var serviceToDelete: TSService?

    var body: some View {
        ZStack {
            LiquidBackdrop()

            ScrollView {
                VStack(spacing: 12) {
                    GlassCard(cornerRadius: 18, padding: 12, tint: .purple.opacity(0.08)) {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.purple)
                            Text("Tailscale Services 通过 TailVIP 虚拟 IP 解耦物理节点。Discovered 采集开关目前仅 Web 后台部分可见。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if services.isEmpty && !isLoading {
                        GlassEmptyState(
                            systemImage: "shippingbox",
                            title: "暂无 Services",
                            message: "点击右上角 + 创建你的第一个 TailVIP 虚拟服务。",
                            actionTitle: "新建 Service",
                            action: { editingService = nil; showEditor = true }
                        )
                    } else {
                        ForEach(services) { svc in
                            NavigationLink(value: svc) {
                                GlassCard(cornerRadius: 20, padding: 15, tint: .purple.opacity(0.05), interactive: true) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(svc.effectiveTitle)
                                                    .font(.headline)
                                                    .foregroundStyle(.primary)
                                                Text(svc.name)
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(.purple)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.tertiary)
                                        }

                                        HStack(spacing: 6) {
                                            StatusBadge(text: svc.primaryVIP, color: .blue)
                                            if let ports = svc.ports, !ports.isEmpty {
                                                StatusBadge(text: ports.joined(separator: ", "), color: .teal)
                                            }
                                            ForEach(svc.tags ?? [], id: \.self) { t in
                                                StatusBadge(text: t, color: .indigo)
                                            }
                                        }

                                        if let comment = svc.comment, !comment.isEmpty {
                                            Text(comment)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    editingService = svc
                                    showEditor = true
                                } label: {
                                    Label("编辑 Service", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    serviceToDelete = svc
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await loadServices() }
        }
        .navigationTitle("Services")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: TSService.self) { svc in
            ServiceDetailView(service: svc) {
                Task { await loadServices() }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingService = nil
                    showEditor = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task { await loadServices() }
        .sheet(isPresented: $showEditor) {
            ServiceEditorSheet(existing: editingService) {
                await loadServices()
            }
        }
        .alert(
            "删除 Service？",
            isPresented: Binding(get: { serviceToDelete != nil }, set: { if !$0 { serviceToDelete = nil } }),
            presenting: serviceToDelete
        ) { svc in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                Task {
                    do { try await appState.api.deleteService(name: svc.name) }
                    catch { appState.showToast(error.localizedDescription, isError: true); return }
                    appState.showToast("已删除 \(svc.name)")
                    await loadServices()
                }
            }
        } message: { svc in
            Text("将永久删除虚拟服务 \(svc.name)。")
        }
    }

    private func loadServices() async {
        isLoading = true
        defer { isLoading = false }
        await appState.refreshServices()
        services = appState.services
    }
}

struct ServiceDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State var service: TSService
    let onChanged: () -> Void

    @State private var hosts: [TSServiceHostDevice] = []
    @State private var showEdit = false

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 14) {
                    GlassCard(cornerRadius: 22, padding: 16, tint: .purple.opacity(0.08)) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(service.effectiveTitle)
                                .font(.title3.bold())
                            CopyableValueRow(label: "服务名", value: service.name)
                            ForEach(service.addrs ?? [], id: \.self) { addr in
                                CopyableValueRow(label: "TailVIP", value: addr)
                            }
                            if let ports = service.ports, !ports.isEmpty {
                                HStack {
                                    Text("端口").font(.subheadline).foregroundStyle(.secondary)
                                    Spacer()
                                    Text(ports.joined(separator: ", ")).font(.subheadline.monospaced())
                                }
                            }
                            if let comment = service.comment, !comment.isEmpty {
                                Text(comment).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }

                    GlassCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("承载 Host 节点 (\(hosts.count))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            if hosts.isEmpty {
                                Text("暂无节点发布此服务。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(hosts) { host in
                                    Toggle(isOn: Binding(
                                        get: { host.approved == true },
                                        set: { val in Task { await toggleHost(host, approved: val) } }
                                    )) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(host.name ?? host.nodeId)
                                                .font(.subheadline.weight(.medium))
                                            Text(host.addresses?.first ?? host.nodeId)
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if let annotations = service.annotations, !annotations.isEmpty {
                        GlassCard(cornerRadius: 20, padding: 16) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Annotations 注释")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                ForEach(annotations.keys.sorted(), id: \.self) { k in
                                    HStack {
                                        Text(k).font(.caption.monospaced()).foregroundStyle(.secondary)
                                        Spacer()
                                        Text(annotations[k] ?? "").font(.caption.monospaced())
                                    }
                                }
                            }
                        }
                    }

                    Button(role: .destructive) {
                        Task {
                            do {
                                try await appState.api.deleteService(name: service.name)
                                appState.showToast("已删除 \(service.name)")
                                onChanged()
                                dismiss()
                            } catch {
                                appState.showToast(error.localizedDescription, isError: true)
                            }
                        }
                    } label: {
                        Label("删除 Service", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .tint(.red)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await reload() }
        }
        .navigationTitle(service.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") { showEdit = true }
            }
        }
        .task { await reload() }
        .sheet(isPresented: $showEdit) {
            ServiceEditorSheet(existing: service) {
                await reload()
                onChanged()
            }
        }
    }

    private func reload() async {
        let client = appState.api
        let name = service.name
        async let updated = client.getService(name: name)
        async let list = client.listServiceDevices(name: name)
        do { service = try await updated } catch { appState.showToast(error.localizedDescription, isError: true) }
        do { hosts = try await list } catch { appState.showToast(error.localizedDescription, isError: true) }
    }

    private func toggleHost(_ host: TSServiceHostDevice, approved: Bool) async {
        do {
            let result = try await appState.api.setServiceDeviceApproval(serviceName: service.name, nodeId: host.nodeId, approved: approved)
            if let idx = hosts.firstIndex(where: { $0.nodeId == host.nodeId }) {
                hosts[idx].approved = result
            }
            appState.showToast(result ? "已批准 Host 节点" : "已撤销 Host 审批")
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct ServiceEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let existing: TSService?
    let onSaved: () async -> Void

    @State private var name = "svc:"
    @State private var displayName = ""
    @State private var portsText = "tcp:443"
    @State private var tagsText = ""
    @State private var comment = ""
    @State private var addrsText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("服务标识") {
                    TextField("svc:my-service", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .disabled(existing != nil)
                    TextField("显示名称", text: $displayName)
                    TextField("备注说明", text: $comment)
                }
                Section("网络配置（逗号分隔）") {
                    TextField("端口（如 tcp:443, tcp:8443）", text: $portsText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                    TextField("标签（如 tag:svc-host）", text: $tagsText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                    TextField("TailVIP 地址（留空自动分配）", text: $addrsText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                }
            }
            .navigationTitle(existing == nil ? "新建 Service" : "编辑 Service")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let e = existing {
                    name = e.name
                    displayName = e.displayName ?? ""
                    portsText = (e.ports ?? []).joined(separator: ", ")
                    tagsText = (e.tags ?? []).joined(separator: ", ")
                    addrsText = (e.addrs ?? []).joined(separator: ", ")
                    comment = e.comment ?? ""
                }
            }
        }
    }

    private func splitList(_ raw: String) -> [String] {
        raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private func save() async {
        var finalName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !finalName.hasPrefix("svc:") { finalName = "svc:\(finalName)" }
        let svc = TSService(
            name: finalName,
            displayName: displayName.isEmpty ? nil : displayName,
            addrs: addrsText.isEmpty ? nil : splitList(addrsText),
            comment: comment.isEmpty ? nil : comment,
            annotations: existing?.annotations,
            ports: splitList(portsText),
            tags: splitList(tagsText),
            serviceType: existing?.serviceType
        )
        do {
            _ = try await appState.api.upsertService(svc)
            appState.showToast("已保存 \(finalName)")
            await onSaved()
            dismiss()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}
