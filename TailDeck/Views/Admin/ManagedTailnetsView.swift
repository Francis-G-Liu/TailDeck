import SwiftUI

struct ManagedTailnetsView: View {
    @Environment(AppState.self) private var appState
    @State private var tailnets: [TSManagedTailnet] = []
    @State private var pendingDelete: TSManagedTailnet?
    @State private var confirmation = ""
    @State private var showCreate = false
    @State private var displayName = ""
    @State private var newlyCreated: TSManagedTailnet?

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 12) {
                    GlassCard(cornerRadius: 18, padding: 12, tint: .indigo.opacity(0.08)) {
                        Text("列表包含原始网络。只应删除确认属于 API-only 的网络。新建网络的 OAuth Secret 仅返回一次。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if tailnets.isEmpty {
                        GlassEmptyState(
                            systemImage: "square.stack.3d.up",
                            title: "暂无组织 Tailnet",
                            message: "点击右上角 + 创建一个隔离网络。",
                            actionTitle: "新建 Tailnet",
                            action: { showCreate = true }
                        )
                    } else {
                        ForEach(tailnets) { t in
                            GlassCard(cornerRadius: 20, padding: 14) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(t.displayName ?? t.id).font(.headline)
                                        Text(t.dnsName ?? t.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button(role: .destructive) {
                                        confirmation = ""
                                        pendingDelete = t
                                    } label: { Image(systemName: "trash") }
                                    .buttonStyle(.glass).controlSize(.small)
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
        .navigationTitle("API-only Tailnets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCreate = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await load() }
        .alert("永久删除 Tailnet？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { target in
            TextField("输入 Tailnet ID", text: $confirmation).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("取消", role: .cancel) {}
            Button("永久删除", role: .destructive) {
                guard confirmation == target.id else { return }
                Task {
                    do {
                        try await appState.api.deleteTailnet(id: target.id)
                        appState.showToast("已删除 \(target.displayName ?? target.id)")
                        await load()
                    } catch { appState.showToast(error.localizedDescription, isError: true) }
                }
            }
            .disabled(confirmation != target.id)
        } message: { target in
            Text("将永久删除 \(target.displayName ?? target.id) 的全部设备、用户和配置。请输入 \(target.id) 确认。")
        }
        .alert("创建 API-only Tailnet", isPresented: $showCreate) {
            TextField("显示名称", text: $displayName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                Task {
                    do {
                        let created = try await appState.api.createOrganizationTailnet(displayName: displayName)
                        displayName = ""
                        newlyCreated = created
                        await load()
                    } catch {
                        appState.showToast(error.localizedDescription, isError: true)
                    }
                }
            }
        }
        .sheet(item: $newlyCreated) { created in
            NavigationStack {
                VStack(spacing: 16) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 48)).foregroundStyle(.green)
                    Text((created.alreadyExists == true ? "已存在 " : "已创建 ") + (created.displayName ?? created.id)).font(.title3.bold())
                    GlassCard(cornerRadius: 18, padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            CopyableValueRow(label: "DNS", value: created.dnsName ?? "-")
                            if let oauth = created.oauthClient {
                                CopyableValueRow(label: "Client ID", value: oauth.id)
                                if let sec = oauth.secret {
                                    CopyableValueRow(label: "Secret", value: sec)
                                }
                            }
                        }
                    }
                    .padding(.horizontal)

                    if appState.activeProfile?.isDemo == false, let oauth = created.oauthClient, let sec = oauth.secret {
                        Button {
                            let profile = TailnetProfile(
                                name: created.displayName ?? created.id,
                                tailnet: created.id,
                                baseURL: appState.activeProfile?.baseURL ?? "https://api.tailscale.com",
                                authMethod: .oauth,
                                oauthClientId: oauth.id
                            )
                            do { try appState.saveProfile(profile, apiKey: nil, oauthSecret: sec) }
                            catch { appState.showToast(error.localizedDescription, isError: true); return }
                            appState.showToast("已存为新 Profile 并切换")
                            newlyCreated = nil
                        } label: {
                            Label("一键保存为控制台 Profile", systemImage: "plus.square.on.square")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .padding(.horizontal)
                    }
                    Spacer()
                }
                .padding(.top, 32)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { newlyCreated = nil }
                    }
                }
            }
        }
    }

    private func load() async {
        let client = appState.api
        do {
            var results: [TSManagedTailnet] = []
            var cursor: String?
            var seen = Set<String>()
            repeat {
                let page = try await client.listOrganizationTailnets(cursor: cursor)
                results += page.tailnets
                cursor = page.nextCursor
                guard let next = cursor, !next.isEmpty else { break }
                guard seen.insert(next).inserted else { throw TSAPIError.decodingError("分页游标重复") }
            } while !Task.isCancelled
            if !Task.isCancelled { tailnets = results }
        } catch { appState.showToast(error.localizedDescription, isError: true) }
    }
}
