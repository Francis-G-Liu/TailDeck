import SwiftUI

struct TailnetSettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var original: TSTailnetSettings?
    @State private var saving = false
    @State private var settings = TSTailnetSettings()
    @State private var contacts: TSContacts?
    @State private var editingContactType: TSContactType?
    @State private var contactEmailInput = ""

    var body: some View {
        ZStack {
            LiquidBackdrop()
            Form {
                Section("设备与审批") {
                    Toggle("新设备加入需审批", isOn: boolBinding(\.devicesApprovalOn))
                    Toggle("自动更新客户端", isOn: boolBinding(\.devicesAutoUpdatesOn))
                    Stepper(
                        "默认密钥有效期：\(settings.devicesKeyDurationDays ?? 180) 天",
                        value: Binding(get: { settings.devicesKeyDurationDays ?? 180 }, set: { settings.devicesKeyDurationDays = $0 }),
                        in: 1...180,
                        step: 15
                    )
                }

                Section("成员与网络") {
                    Toggle("新成员加入需审批", isOn: boolBinding(\.usersApprovalOn))
                    Picker("允许加入外部 Tailnet", selection: Binding(
                        get: { settings.usersRoleAllowedToJoinExternalTailnets ?? "none" },
                        set: { settings.usersRoleAllowedToJoinExternalTailnets = $0 }
                    )) {
                        ForEach(TSTailnetSettings.externalJoinRoles, id: \.id) { Text($0.label).tag($0.id) }
                    }
                    Toggle("网络流量日志采集", isOn: boolBinding(\.networkFlowLoggingOn))
                    Toggle("设备姿态身份信息采集", isOn: boolBinding(\.postureIdentityCollectionOn))
                    Toggle("HTTPS 证书自动签发", isOn: boolBinding(\.httpsEnabled))
                    Picker("路由选择策略", selection: Binding(
                        get: { settings.routeSelection ?? "active-passive-failover" },
                        set: { settings.routeSelection = $0 }
                    )) {
                        ForEach(TSTailnetSettings.routeSelectionOptions, id: \.id) { Text($0.label).tag($0.id) }
                    }
                }

                Section {
                    Button {
                        Task { await saveSettings() }
                    } label: {
                        Label("保存全局 Tailnet 设置", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(original == nil || settings == original || saving)

                if let contacts {
                    Section("组织联系人") {
                        contactRow(.account, entry: contacts.account)
                        contactRow(.support, entry: contacts.support)
                        contactRow(.security, entry: contacts.security)
                    }
                }
            }
            .disabled(saving)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("全局设置与联系人")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .alert("修改联系人邮箱", isPresented: Binding(get: { editingContactType != nil }, set: { if !$0 { editingContactType = nil } })) {
            TextField("邮箱地址", text: $contactEmailInput)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
            Button("取消", role: .cancel) {}
            Button("保存") {
                if let type = editingContactType {
                    Task {
                        do {
                            try await appState.api.updateContact(type: type, email: contactEmailInput)
                            appState.showToast("已更新 \(type.rawValue) 联系人")
                            contacts = try await appState.api.getContacts()
                        } catch {
                            appState.showToast(error.localizedDescription, isError: true)
                        }
                    }
                }
            }
        }
    }

    private func boolBinding(_ kp: WritableKeyPath<TSTailnetSettings, Bool?>) -> Binding<Bool> {
        Binding(get: { settings[keyPath: kp] ?? false }, set: { settings[keyPath: kp] = $0 })
    }

    private func contactRow(_ type: TSContactType, entry: TSContactEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(type.title).font(.subheadline.weight(.semibold))
                Spacer()
                if entry.needsVerification == true {
                    StatusBadge(text: "待验证", color: .orange)
                }
            }
            Text(entry.email).font(.caption.monospaced()).foregroundStyle(.secondary)
            HStack {
                Button("修改") {
                    contactEmailInput = entry.email
                    editingContactType = type
                }
                .font(.caption.weight(.semibold))
                if entry.needsVerification == true {
                    Button("重发验证邮件") {
                        Task {
                            do { try await appState.api.resendContactVerification(type: type) }
                            catch { appState.showToast(error.localizedDescription, isError: true); return }
                            appState.showToast("已重发验证邮件")
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        let client = appState.api
        async let current = client.getTailnetSettings()
        async let addresses = client.getContacts()
        do {
            settings = try await current
            original = settings
        } catch { appState.showToast(error.localizedDescription, isError: true) }
        do { contacts = try await addresses } catch { appState.showToast(error.localizedDescription, isError: true) }
    }

    private func saveSettings() async {
        guard let original, !saving, settings != original else { return }
        saving = true
        defer { saving = false }
        do {
            let changes = settings.changes(from: original)
            settings = try await appState.api.updateTailnetSettings(changes)
            self.original = settings
            appState.showToast("Tailnet 设置已保存")
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}
