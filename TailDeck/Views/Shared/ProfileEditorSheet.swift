import SwiftUI

struct ProfileEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let existingProfile: TailnetProfile?

    @State private var name: String = ""
    @State private var tailnet: String = "-"
    @State private var baseURL: String = "https://api.tailscale.com"
    @State private var authMethod: TSAuthMethod = .oauth
    @State private var oauthClientId: String = ""
    @State private var oauthSecret: String = ""
    @State private var apiKey: String = ""
    @State private var isTesting = false
    @State private var testStatus: (ok: Bool, message: String)?

    init(existingProfile: TailnetProfile?) {
        self.existingProfile = existingProfile
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    LabeledContent("名称") {
                        TextField("如 个人网络", text: $name)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Tailnet") {
                        TextField("默认 -", text: $tailnet)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.body.monospaced())
                    }
                    LabeledContent("API 地址") {
                        TextField("https://api.tailscale.com", text: $baseURL)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.footnote.monospaced())
                    }
                }

                if buildProfile().apiEndpoint == nil {
                    Text("请输入有效的 HTTPS API 地址，不含用户名、密码、查询或片段。").foregroundStyle(.red)
                } else if existingProfile != nil && !canReuse {
                    Text("地址或认证信息已变更，请重新输入凭据。").foregroundStyle(.orange)
                }
                Section {
                    Picker("认证方式", selection: $authMethod) {
                        ForEach(TSAuthMethod.allCases) { method in
                            Text(method.title).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(authMethod.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if authMethod == .oauth {
                        TextField("OAuth Client ID", text: $oauthClientId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.body.monospaced())
                        SecureField(!canReuse ? "OAuth Client Secret (tskey-client-...)" : "留空保留现有 Secret", text: $oauthSecret)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField(!canReuse ? "API Access Token (tskey-api-...)" : "留空保留现有 Token", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                } header: {
                    Text("认证凭据（加密存入 iOS Keychain）")
                }

                Section {
                    Button {
                        Task { await testConnection() }
                    } label: {
                        HStack {
                            Label(isTesting ? "正在验证连接…" : "测试 API 连接", systemImage: "antenna.radiowaves.left.and.right")
                                .foregroundStyle((isTesting || !canSubmit) ? Color.secondary : Color.accentColor)
                            Spacer()
                            if isTesting { ProgressView() }
                        }
                    }
                    .disabled(isTesting || !canSubmit)

                    if let testStatus {
                        HStack(spacing: 8) {
                            Image(systemName: testStatus.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(testStatus.ok ? .green : .red)
                            Text(testStatus.message)
                                .font(.caption)
                                .foregroundStyle(testStatus.ok ? .green : .red)
                        }
                    }
                }

                if authMethod == .oauth {
                    Section("按需选择 OAuth Scopes（优先只读）") {
                        ForEach(TailnetProfile.recommendedScopes, id: \.scope) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.scope)
                                    .font(.caption.monospaced().weight(.semibold))
                                Text(item.reason)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 1)
                        }
                    }
                }
            }
            .navigationTitle(existingProfile == nil ? "添加 Tailnet" : "编辑 Tailnet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSubmit)
                }
            }
            .onChange(of: baseURL) { _, _ in
                oauthSecret = ""
                apiKey = ""
                testStatus = nil
            }
            .onChange(of: authMethod) { _, _ in
                oauthSecret = ""
                apiKey = ""
                testStatus = nil
            }
            .onAppear {
                if let p = existingProfile {
                    name = p.name
                    tailnet = p.tailnet
                    baseURL = p.baseURL
                    authMethod = p.authMethod
                    oauthClientId = p.oauthClientId
                }
            }
        }
    }

    private var canReuse: Bool {
        guard let existingProfile else { return false }
        return buildProfile(id: existingProfile.id).mayReuseCredential(from: existingProfile)
    }

    private var canSubmit: Bool {
        let profile = buildProfile()
        guard !profile.name.isEmpty, profile.apiEndpoint != nil, !isTesting else { return false }
        if authMethod == .oauth && profile.oauthClientId.isEmpty { return false }
        let credential = authMethod == .oauth ? oauthSecret : apiKey
        return canReuse || !credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func buildProfile(id: UUID = UUID()) -> TailnetProfile {
        TailnetProfile(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            tailnet: tailnet,
            baseURL: baseURL,
            authMethod: authMethod,
            oauthClientId: oauthClientId.trimmingCharacters(in: .whitespacesAndNewlines),
            isDemo: false
        )
    }

    private func testConnection() async {
        isTesting = true
        testStatus = nil
        defer { isTesting = false }

        let tempProfile = buildProfile(id: existingProfile?.id ?? UUID())
        let input = (authMethod == .oauth ? oauthSecret : apiKey).trimmingCharacters(in: .whitespacesAndNewlines)
        let value = input.isEmpty && canReuse ? KeychainService.loadSecret(for: tempProfile) : input
        let client = TailscaleAPIClient(profile: tempProfile, apiKey: authMethod == .apiKey ? value : nil,
                                        oauthClientSecret: authMethod == .oauth ? value : nil)
        do {
            let devices = try await client.listDevices()
            testStatus = (true, "连接成功！读取到 \(devices.count) 台设备。")
        } catch {
            testStatus = (false, error.localizedDescription)
        }
    }

    private func save() {
        let profile = buildProfile(id: existingProfile?.id ?? UUID())
        do {
            try appState.saveProfile(profile, apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                     oauthSecret: oauthSecret.trimmingCharacters(in: .whitespacesAndNewlines))
            appState.showToast("已保存 \(profile.name)")
            dismiss()
        } catch {
            testStatus = (false, error.localizedDescription)
        }
    }
}
