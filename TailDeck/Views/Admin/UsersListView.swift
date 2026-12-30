import SwiftUI

struct UsersListView: View {
    @Environment(AppState.self) private var appState
    @State private var users: [TSUser] = []
    @State private var searchText = ""
    @State private var userToDelete: TSUser?

    private var filtered: [TSUser] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return users }
        return users.filter {
            $0.effectiveName.lowercased().contains(q) || ($0.loginName?.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(filtered) { u in
                        GlassCard(cornerRadius: 20, padding: 14, tint: u.isNeedsApproval ? .orange.opacity(0.08) : nil) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(u.effectiveName).font(.headline)
                                        Text(u.loginName ?? u.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    StatusBadge(
                                        text: u.isNeedsApproval ? "待审批" : (u.isSuspended ? "已停用" : "活跃"),
                                        color: u.isNeedsApproval ? .orange : (u.isSuspended ? .red : .green)
                                    )
                                }

                                HStack(spacing: 6) {
                                    StatusBadge(text: u.role ?? "member", color: .blue)
                                    StatusBadge(text: "\(u.deviceCount ?? 0) 台设备", color: .secondary)
                                }

                                HStack(spacing: 8) {
                                    if u.isNeedsApproval {
                                        Button("批准") { Task { await runAction(u) { try await appState.api.approveUser(id: u.id) } } }
                                            .buttonStyle(.glassProminent).controlSize(.small)
                                    }
                                    if u.isSuspended {
                                        Button("恢复") { Task { await runAction(u) { try await appState.api.restoreUser(id: u.id) } } }
                                            .buttonStyle(.glassProminent).controlSize(.small)
                                    } else {
                                        Button("停用") { Task { await runAction(u) { try await appState.api.suspendUser(id: u.id) } } }
                                            .buttonStyle(.glass).controlSize(.small)
                                    }
                                    Menu("改角色") {
                                        ForEach(TSUser.availableRoles, id: \.id) { r in
                                            Button(r.label) {
                                                Task { await runAction(u) { try await appState.api.setUserRole(id: u.id, role: r.id) } }
                                            }
                                        }
                                    }
                                    .buttonStyle(.glass)
                                    .controlSize(.small)

                                    Spacer()
                                    Button(role: .destructive) { userToDelete = u } label: { Image(systemName: "trash") }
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
        .navigationTitle("成员管理")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "搜索成员名或邮箱")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { UserInvitesView() } label: { Image(systemName: "envelope.badge.plus") }
            }
        }
        .task { await load() }
        .alert("删除成员？", isPresented: Binding(get: { userToDelete != nil }, set: { if !$0 { userToDelete = nil } }), presenting: userToDelete) { u in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                Task { await runAction(u) { try await appState.api.deleteUser(id: u.id) } }
            }
        } message: { u in
            Text("永久移除 \(u.effectiveName) 及其关联密钥。")
        }
    }

    private func load() async {
        await appState.refreshUsers()
        users = appState.users
    }

    private func runAction(_ user: TSUser, _ op: () async throws -> Void) async {
        do {
            try await op()
            appState.showToast("已更新 \(user.effectiveName)")
            await load()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}
