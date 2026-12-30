import SwiftUI

struct PostureIntegrationsView: View {
    @Environment(AppState.self) private var appState
    @State private var items: [TSPostureIntegration] = []
    @State private var showAdd = false

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 12) {
                    if items.isEmpty {
                        GlassEmptyState(
                            systemImage: "checkmark.shield",
                            title: "暂无第三方姿态集成",
                            message: "接入 CrowdStrike、Fleet、Intune、Jamf Pro 等平台后，可在 ACL 中按终端合规状态控制访问。",
                            actionTitle: "新增集成",
                            action: { showAdd = true }
                        )
                    } else {
                        ForEach(items) { item in
                            GlassCard(cornerRadius: 20, padding: 15) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(item.providerDisplayName).font(.headline)
                                        Spacer()
                                        StatusBadge(text: item.status?.error?.isEmpty == false ? "同步失败" : (item.status?.providerStatus ?? "已配置"), color: item.status?.error?.isEmpty == false ? .red : .secondary)
                                        Button(role: .destructive) {
                                            Task {
                                                do { try await appState.api.deletePostureIntegration(id: item.id) }
                                                catch { appState.showToast(error.localizedDescription, isError: true); return }
                                                await load()
                                                appState.showToast("已删除集成")
                                            }
                                        } label: { Image(systemName: "trash") }
                                        .buttonStyle(.glass).controlSize(.small)
                                    }
                                    if let cid = item.cloudId {
                                        Text("Cloud: \(cid)").font(.caption.monospaced()).foregroundStyle(.secondary)
                                    }
                                    if let matched = item.status?.matchedCount {
                                        Text("已匹配设备：\(matched) 台").font(.caption).foregroundStyle(.secondary)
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
        .navigationTitle("Posture 集成")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showAdd) {
            AddPostureIntegrationSheet { await load() }
        }
    }

    private func load() async {
        do {
            items = try await appState.api.listPostureIntegrations()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct AddPostureIntegrationSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let onSaved: () async -> Void

    @State private var provider = "falcon"
    @State private var cloudId = ""
    @State private var clientId = ""
    @State private var clientSecret = ""
    @State private var tenantId = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("提供商", selection: $provider) {
                    ForEach(TSPostureIntegration.providers, id: \.id) { Text($0.label).tag($0.id) }
                }
                Section("凭据参数") {
                    TextField("Cloud ID / 实例域名", text: $cloudId).textInputAutocapitalization(.never)
                    TextField("Client ID", text: $clientId).textInputAutocapitalization(.never)
                    SecureField("Client Secret", text: $clientSecret)
                    TextField("Tenant ID（可选）", text: $tenantId).textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("新增 Posture 集成")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        Task {
                            let req = TSCreatePostureIntegrationRequest(
                                provider: provider,
                                cloudId: cloudId.isEmpty ? nil : cloudId,
                                clientId: clientId,
                                clientSecret: clientSecret,
                                tenantId: tenantId.isEmpty ? nil : tenantId
                            )
                            do {
                                _ = try await appState.api.createPostureIntegration(req)
                                appState.showToast("已新增集成")
                                await onSaved()
                                dismiss()
                            } catch {
                                appState.showToast(error.localizedDescription, isError: true)
                            }
                        }
                    }
                    .disabled(clientId.isEmpty || clientSecret.isEmpty)
                }
            }
        }
    }
}
