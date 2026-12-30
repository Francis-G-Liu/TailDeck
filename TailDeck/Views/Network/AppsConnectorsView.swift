import SwiftUI

struct AppsConnectorsView: View {
    @Environment(AppState.self) private var appState
    @State private var aclDoc: TSACLDocument?
    @State private var apps: [TSAppConnector] = []
    @State private var isLoading = false
    @State private var showEditor = false
    @State private var editingApp: TSAppConnector?

    private var connectorDevices: [TSDevice] {
        let allTags = Set(apps.flatMap(\.connectors))
        return appState.devices.filter { d in
            guard let tags = d.tags else { return false }
            return !allTags.isDisjoint(with: Set(tags))
        }
    }

    var body: some View {
        ZStack {
            LiquidBackdrop()

            ScrollView {
                VStack(spacing: 14) {
                    GlassCard(cornerRadius: 18, padding: 12, tint: .indigo.opacity(0.08)) {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.indigo)
                            Text("官方 API v2 无独立 /apps 接口。本页通过 ACL nodeAttrs[\"tailscale.com/app-connectors\"] 实时读写，保存前自动校验并携带 ETag 防冲突。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if apps.isEmpty && !isLoading {
                        GlassEmptyState(
                            systemImage: "app.connected.to.app.below.fill",
                            title: "暂无 App Connectors",
                            message: "添加 SaaS 预设应用或自定义域名，将其流量路由至指定的 Connector 节点。",
                            actionTitle: "添加 App",
                            action: { editingApp = nil; showEditor = true }
                        )
                    } else {
                        ForEach(apps) { app in
                            GlassCard(cornerRadius: 20, padding: 15, tint: .indigo.opacity(0.05)) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(app.name)
                                            .font(.headline)
                                        if let preset = app.presetAppID, !preset.isEmpty {
                                            StatusBadge(text: preset.uppercased(), color: .indigo)
                                        }
                                        Spacer()
                                        Button {
                                            editingApp = app
                                            showEditor = true
                                        } label: {
                                            Image(systemName: "pencil")
                                        }
                                        .buttonStyle(.glass)
                                        .controlSize(.small)

                                        Button(role: .destructive) {
                                            Task { await deleteApp(app) }
                                        } label: {
                                            Image(systemName: "trash")
                                        }
                                        .buttonStyle(.glass)
                                        .controlSize(.small)
                                    }

                                    if !app.connectors.isEmpty {
                                        HStack(spacing: 6) {
                                            Text("Connector:").font(.caption2).foregroundStyle(.secondary)
                                            ForEach(app.connectors, id: \.self) { TagChip(tag: $0) }
                                        }
                                    }

                                    if !app.domains.isEmpty {
                                        Text(app.domains.joined(separator: "  ·  "))
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    if !app.routes.isEmpty {
                                        Text("CIDR: \(app.routes.joined(separator: ", "))")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.teal)
                                    }
                                }
                            }
                        }
                    }

                    // Active Connector Nodes
                    if !connectorDevices.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("关联的 Connector 节点")
                                .font(.headline)
                                .padding(.horizontal, 4)

                            ForEach(connectorDevices) { dev in
                                GlassCard(cornerRadius: 18, padding: 12) {
                                    HStack {
                                        Image(systemName: dev.osSymbolName)
                                            .foregroundStyle(.indigo)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(dev.shortName).font(.subheadline.weight(.semibold))
                                            Text("\(dev.ipv4 ?? "-") · \(dev.allEnabledRoutes.count)/\(dev.allAdvertisedRoutes.count) 路由启用")
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        StatusDot(color: dev.isOnline ? .green : .gray, pulse: dev.isOnline)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await load() }
        }
        .navigationTitle("Apps (Connectors)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingApp = nil
                    showEditor = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showEditor) {
            AppConnectorEditorSheet(existing: editingApp, suggestedTags: appState.knownTags) { saved in
                await saveApp(saved)
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let doc = try await appState.api.getACL()
            aclDoc = doc
            apps = TSAppConnectorParser.parse(from: doc.content)
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func saveApp(_ app: TSAppConnector) async {
        var nextApps = apps
        if let idx = nextApps.firstIndex(where: { $0.id == app.id }) {
            nextApps[idx] = app
        } else {
            nextApps.append(app)
        }
        await persistApps(nextApps, toast: "已保存 App \(app.name)")
    }

    private func deleteApp(_ app: TSAppConnector) async {
        let nextApps = apps.filter { $0.id != app.id }
        await persistApps(nextApps, toast: "已移除 App \(app.name)")
    }

    private func persistApps(_ nextApps: [TSAppConnector], toast: String) async {
        guard let doc = aclDoc else { return }
        do {
            let updatedHuJSON = try TSAppConnectorParser.applying(nextApps, to: doc.content)
            let session = appState.sessionID
            let client = appState.api
            let validation = try await client.validateACL(content: updatedHuJSON)
            guard validation.isValid else {
                appState.showToast("ACL 校验未通过：\(validation.message)", isError: true)
                return
            }
            guard session == appState.sessionID else { return }
            let saved = try await client.setACL(content: updatedHuJSON, ifMatch: doc.etag)
            aclDoc = saved
            apps = TSAppConnectorParser.parse(from: saved.content)
            appState.showToast(toast)
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct AppConnectorEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let existing: TSAppConnector?
    let suggestedTags: [String]
    let onSave: (TSAppConnector) async -> Void

    @State private var name = ""
    @State private var presetAppID = ""
    @State private var connectorsText = "tag:app-connector"
    @State private var domainsText = ""
    @State private var routesText = ""
    @State private var targetText = "*"

    var body: some View {
        NavigationStack {
            Form {
                Section("基本配置") {
                    TextField("应用名（如 github-corp）", text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("SaaS 预设（可选）", selection: $presetAppID) {
                        Text("自定义域名").tag("")
                        ForEach(TSAppConnector.presetApps, id: \.id) { preset in
                            Text(preset.label).tag(preset.id)
                        }
                    }
                    .onChange(of: presetAppID) { _, newValue in
                        if let found = TSAppConnector.presetApps.first(where: { $0.id == newValue }) {
                            if name.isEmpty { name = "\(found.id)-connector" }
                            if domainsText.isEmpty { domainsText = found.sampleDomains.joined(separator: ", ") }
                        }
                    }
                }
                Section("连接器与路由规则（逗号分隔）") {
                    TextField("Connector Tags（如 tag:app-connector）", text: $connectorsText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                    TextField("域名（如 *.example.com, api.foo.com）", text: $domainsText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                    TextField("CIDR 路由（可选，如 10.20.0.0/16）", text: $routesText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                    TextField("Target（默认 *）", text: $targetText)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                }
            }
            .navigationTitle(existing == nil ? "添加 App Connector" : "编辑 App Connector")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("校验并保存") {
                        let app = TSAppConnector(
                            id: existing?.id ?? UUID().uuidString,
                            name: name.trimmingCharacters(in: .whitespaces),
                            connectors: split(connectorsText),
                            domains: split(domainsText),
                            routes: split(routesText),
                            presetAppID: presetAppID.isEmpty ? nil : presetAppID,
                            target: split(targetText).isEmpty ? ["*"] : split(targetText)
                        )
                        Task {
                            await onSave(app)
                            dismiss()
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || split(connectorsText).isEmpty)
                }
            }
            .onAppear {
                if let e = existing {
                    name = e.name
                    presetAppID = e.presetAppID ?? ""
                    connectorsText = e.connectors.joined(separator: ", ")
                    domainsText = e.domains.joined(separator: ", ")
                    routesText = e.routes.joined(separator: ", ")
                    targetText = e.target.joined(separator: ", ")
                }
            }
        }
    }

    private func split(_ raw: String) -> [String] {
        raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
