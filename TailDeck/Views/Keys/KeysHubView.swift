import SwiftUI

enum KeysSegment: String, CaseIterable, Identifiable {
    case auth = "Auth Keys"
    case trust = "OAuth / 联邦"
    case invites = "邀请"

    var id: String { rawValue }
}

struct KeysHubView: View {
    @Environment(AppState.self) private var appState
    @State private var segment: KeysSegment = .auth
    @State private var keys: [TSKey] = []
    @State private var showCreateAuthKey = false
    @State private var showCreateTrustKey = false
    @State private var showAcceptInvite = false
    @State private var keyToRevoke: TSKey?
    @State private var acceptURL = ""
    @State private var isLoading = false

    private var authKeys: [TSKey] { keys.filter(\.isAuthKey) }
    private var trustKeys: [TSKey] { keys.filter { !$0.isAuthKey } }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()

                ScrollView {
                    VStack(spacing: 14) {
                        Picker("分类", selection: $segment) {
                            ForEach(KeysSegment.allCases) { seg in
                                Text(seg.rawValue).tag(seg)
                            }
                        }
                        .pickerStyle(.segmented)

                        switch segment {
                        case .auth:
                            authKeysSection
                        case .trust:
                            trustKeysSection
                        case .invites:
                            invitesSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .refreshable { await loadKeys() }
            }
            .navigationTitle("凭据")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showCreateAuthKey = true
                        } label: {
                            Label("新建 Auth Key", systemImage: "key.fill")
                        }
                        Button {
                            showCreateTrustKey = true
                        } label: {
                            Label("新建 OAuth / 联邦身份", systemImage: "person.badge.key.fill")
                        }
                        Button {
                            showAcceptInvite = true
                        } label: {
                            Label("接受设备分享邀请", systemImage: "link.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .task { await loadKeys() }
            .sheet(isPresented: $showCreateAuthKey) {
                CreateAuthKeySheet(suggestedTags: appState.knownTags) { _ in
                    Task { await loadKeys() }
                }
            }
            .sheet(isPresented: $showCreateTrustKey) {
                CreateTrustKeySheet {
                    Task { await loadKeys() }
                }
            }
            .alert("接受设备分享邀请", isPresented: $showAcceptInvite) {
                TextField("粘贴邀请链接或 token", text: $acceptURL)
                    .textInputAutocapitalization(.never)
                Button("取消", role: .cancel) {}
                Button("接受") {
                    Task {
                        let raw = acceptURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !raw.isEmpty else { return }
                        do {
                            try await appState.api.acceptDeviceInvite(inviteUrl: raw)
                            appState.showToast("已接受设备分享邀请")
                            acceptURL = ""
                            await appState.refreshDevices()
                        } catch {
                            appState.showToast(error.localizedDescription, isError: true)
                        }
                    }
                }
            }
            .alert(
                "吊销密钥？",
                isPresented: Binding(get: { keyToRevoke != nil }, set: { if !$0 { keyToRevoke = nil } }),
                presenting: keyToRevoke
            ) { k in
                Button("取消", role: .cancel) {}
                Button("吊销", role: .destructive) {
                    Task {
                        do { try await appState.api.deleteKey(id: k.id) }
                        catch { appState.showToast(error.localizedDescription, isError: true); return }
                        appState.showToast("已吊销 \(k.id)")
                        await loadKeys()
                    }
                }
            } message: { k in
                Text("将永久吊销 \(k.description ?? k.id)，已使用该 Key 的凭据将失效。")
            }
        }
    }

    private var authKeysSection: some View {
        Group {
            if authKeys.isEmpty && !isLoading {
                GlassEmptyState(
                    systemImage: "key.horizontal",
                    title: "暂无 Auth Keys",
                    message: "新建预授权密钥，快速让服务器或容器免交互加入 Tailnet。",
                    actionTitle: "新建 Auth Key",
                    action: { showCreateAuthKey = true }
                )
            } else {
                ForEach(authKeys) { k in
                    GlassCard(cornerRadius: 20, padding: 14, tint: k.isExpiredOrRevoked ? .red.opacity(0.06) : nil) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(k.description?.isEmpty == false ? k.description! : k.id)
                                        .font(.headline)
                                    Text(k.id)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !k.isExpiredOrRevoked {
                                    Button(role: .destructive) {
                                        keyToRevoke = k
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.glass)
                                    .controlSize(.small)
                                }
                            }

                            HStack(spacing: 6) {
                                if k.isExpiredOrRevoked {
                                    StatusBadge(text: "已失效", color: .red)
                                }
                                if let create = k.capabilities?.devices?.create {
                                    if create.reusable == true { StatusBadge(text: "可复用", color: .blue) }
                                    if create.ephemeral == true { StatusBadge(text: "临时节点", color: .teal) }
                                    if create.preauthorized == true { StatusBadge(text: "预授权", color: .green) }
                                    ForEach(create.tags ?? [], id: \.self) { t in
                                        StatusBadge(text: t, color: .indigo)
                                    }
                                }
                            }

                            Text("过期时间：\(TSDateParser.shortDateTime(from: k.expiresDate))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var trustKeysSection: some View {
        Group {
            GlassCard(cornerRadius: 18, padding: 12, tint: .blue.opacity(0.08)) {
                Text("支持管理 OAuth Clients 与 Workload Identity Federation（AWS / GCP / GitHub Actions）。新建后 Secret 仅显示一次。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if trustKeys.isEmpty && !isLoading {
                GlassEmptyState(
                    systemImage: "person.badge.key.fill",
                    title: "暂无 Trust Credentials",
                    message: "点击右上角 + 创建 OAuth Client 或联邦身份。",
                    actionTitle: "新建凭据",
                    action: { showCreateTrustKey = true }
                )
            } else {
                ForEach(trustKeys) { k in
                    GlassCard(cornerRadius: 20, padding: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(k.description ?? k.id)
                                    .font(.headline)
                                Text(k.id)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    StatusBadge(text: k.keyTypeLabel, color: .indigo)
                                    StatusBadge(text: k.expires == nil ? "永不过期" : TSDateParser.shortDateTime(from: k.expiresDate), color: .green)
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                keyToRevoke = k
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.glass)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
    }

    private var invitesSection: some View {
        VStack(spacing: 12) {
            NavigationLink {
                UserInvitesView()
            } label: {
                GlassCard(cornerRadius: 20, padding: 16, interactive: true) {
                    HStack {
                        Image(systemName: "person.crop.circle.badge.plus")
                            .font(.title2)
                            .foregroundStyle(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("用户邀请 (User Invites)").font(.headline).foregroundStyle(.primary)
                            Text("查看、发送、重发或撤销成员邮箱邀请").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                showAcceptInvite = true
            } label: {
                GlassCard(cornerRadius: 20, padding: 16, interactive: true) {
                    HStack {
                        Image(systemName: "link.badge.plus")
                            .font(.title2)
                            .foregroundStyle(.purple)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("接受外部设备分享").font(.headline).foregroundStyle(.primary)
                            Text("输入收到的分享链接将他人节点接入当前 Tailnet").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func loadKeys() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await appState.api.listKeys()
            keys = list
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

struct CreateAuthKeySheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let suggestedTags: [String]
    let onCreated: (TSKey) -> Void

    @State private var description = ""
    @State private var reusable = false
    @State private var ephemeral = false
    @State private var preauthorized = false
    @State private var expiryDays = 90
    @State private var tagsText = ""
    @State private var createdKey: TSKey?
    @State private var isSaving = false

    private let expiryPresets: [(days: Int, label: String)] = [
        (1, "1 天"), (7, "7 天"), (30, "30 天"), (90, "90 天")
    ]

    var body: some View {
        NavigationStack {
            if let key = createdKey {
                VStack(spacing: 18) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.green)
                    Text("Auth Key 已创建")
                        .font(.title2.bold())
                    Text("密钥明文仅显示这一次，请立即复制保存。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    GlassCard(cornerRadius: 18, padding: 14, tint: .green.opacity(0.08)) {
                        Text(key.key ?? "未返回密钥明文，请检查后吊销该记录")
                            .font(.footnote.monospaced())
                            .privacySensitive()
                    }
                    .padding(.horizontal)

                    Button {
                        if let value = key.key { appState.copyToClipboard(value, label: "Auth Key") }
                    } label: {
                        Label("一键复制密钥", systemImage: "doc.on.doc.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(key.key == nil)
                    .padding(.horizontal)

                    Spacer()
                }
                .padding(.top, 36)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            onCreated(key)
                            dismiss()
                        }
                    }
                }
            } else {
                Form {
                    Section("备注与有效期") {
                        TextField("用途描述（如 HomeLab Docker）", text: $description)
                        Picker("过期时间", selection: $expiryDays) {
                            ForEach(expiryPresets, id: \.days) { preset in
                                Text(preset.label).tag(preset.days)
                            }
                        }
                    }
                    Section("能力选项") {
                        Toggle("可复用 (Reusable)", isOn: $reusable)
                        Toggle("临时节点 (Ephemeral)", isOn: $ephemeral)
                        Toggle("自动预授权 (Preauthorized)", isOn: $preauthorized)
                    }
                    Section("绑定标签（逗号分隔，可选）") {
                        TextField("如 tag:server, tag:router", text: $tagsText)
                            .textInputAutocapitalization(.never)
                            .font(.footnote.monospaced())
                        if !suggestedTags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(suggestedTags, id: \.self) { t in
                                        Button(t) {
                                            if tagsText.isEmpty { tagsText = t }
                                            else if !tagsText.contains(t) { tagsText += ", \(t)" }
                                        }
                                        .buttonStyle(.glass)
                                        .controlSize(.mini)
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("新建 Auth Key")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isSaving ? "生成中…" : "生成") { Task { await create() } }
                            .disabled(isSaving)
                    }
                }
            }
        }
    }

    private func create() async {
        isSaving = true
        defer { isSaving = false }
        let tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let req = TSCreateKeyRequest(
            expirySeconds: expiryDays * 86400,
            description: description.isEmpty ? nil : description,
            capabilities: TSCreateKeyCapabilities(
                devices: TSCreateKeyDevices(
                    create: TSCreateKeyDeviceCreate(
                        reusable: reusable,
                        ephemeral: ephemeral,
                        preauthorized: preauthorized,
                        tags: tags.isEmpty ? nil : tags
                    )
                )
            )
        )
        do {
            createdKey = try await appState.api.createAuthKey(req)
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct CreateTrustKeySheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let onCreated: () -> Void

    @State private var keyType = "client"
    @State private var description = ""
    @State private var creating = false
    @State private var scopesText = "devices:core:read"
    @State private var tagsText = ""
    @State private var issuer = "https://token.actions.githubusercontent.com"
    @State private var subject = ""
    @State private var audience = ""
    @State private var createdKey: TSKey?

    var body: some View {
        NavigationStack {
            if let k = createdKey {
                VStack(spacing: 16) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 48)).foregroundStyle(.green)
                    Text("凭据已创建").font(.title2.bold())
                    GlassCard(cornerRadius: 16, padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            CopyableValueRow(label: "ID", value: k.id)
                            if let secret = k.key {
                                CopyableValueRow(label: "Secret", value: secret)
                            }
                        }
                    }
                    .padding(.horizontal)
                    Spacer()
                }
                .padding(.top, 32)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { onCreated(); dismiss() }
                    }
                }
            } else {
                Form {
                    Picker("类型", selection: $keyType) {
                        Text("OAuth Client").tag("client")
                        Text("联邦身份 (Federated)").tag("federated")
                    }
                    .pickerStyle(.segmented)

                    Section("基础配置") {
                        TextField("描述", text: $description)
                        TextField("按需填写 Scopes，逗号分隔", text: $scopesText)
                            .textInputAutocapitalization(.never)
                            .font(.footnote.monospaced())
                        TextField("Tags（逗号分隔，可选）", text: $tagsText)
                            .textInputAutocapitalization(.never)
                            .font(.footnote.monospaced())
                    }
                    if keyType == "federated" {
                        Section("OIDC 联邦声明") {
                            TextField("Issuer URL", text: $issuer)
                                .textInputAutocapitalization(.never)
                                .font(.footnote.monospaced())
                            TextField("Subject 规则", text: $subject)
                                .textInputAutocapitalization(.never)
                                .font(.footnote.monospaced())
                            TextField("Audience（可选）", text: $audience)
                                .textInputAutocapitalization(.never)
                                .font(.footnote.monospaced())
                        }
                    }
                }
                .navigationTitle("新建 Trust Credential")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("创建") {
                            Task {
                                guard !creating else { return }
                                creating = true
                                defer { creating = false }
                                let req = TSCreateOAuthOrFederatedKeyRequest(
                                    keyType: keyType,
                                    description: description.isEmpty ? nil : description,
                                    scopes: scopesText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
                                    tags: tagsText.isEmpty ? nil : tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
                                    issuer: keyType == "federated" ? issuer : nil,
                                    subject: keyType == "federated" ? subject : nil,
                                    audience: (keyType == "federated" && !audience.isEmpty) ? audience : nil
                                )
                                do {
                                    createdKey = try await appState.api.createOAuthOrFederatedKey(req)
                                } catch {
                                    appState.showToast(error.localizedDescription, isError: true)
                                }
                            }
                        }
                        .disabled(creating || scopesText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }
}

struct UserInvitesView: View {
    @Environment(AppState.self) private var appState
    @State private var invites: [TSUserInvite] = []
    @State private var showCreate = false
    @State private var email = ""
    @State private var role = "member"

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 12) {
                    if invites.isEmpty {
                        GlassEmptyState(
                            systemImage: "envelope.open",
                            title: "暂无待处理用户邀请",
                            message: "点击右上角 + 通过邮箱邀请新成员加入 Tailnet。"
                        )
                    } else {
                        ForEach(invites) { inv in
                            GlassCard(cornerRadius: 18, padding: 14) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(inv.email ?? inv.id).font(.headline)
                                        HStack(spacing: 6) {
                                            StatusBadge(text: inv.role ?? "member", color: .blue)
                                            if let sent = TSDateParser.parse(inv.lastEmailSentAt) {
                                                Text(TSDateParser.relativeString(from: sent))
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                    Spacer()
                                    Button {
                                        Task {
                                            do { try await appState.api.resendUserInvite(id: inv.id) }
                                            catch { appState.showToast(error.localizedDescription, isError: true); return }
                                            appState.showToast("已重发邀请邮件")
                                        }
                                    } label: {
                                        Image(systemName: "paperplane")
                                    }
                                    .buttonStyle(.glass)
                                    .controlSize(.small)

                                    Button(role: .destructive) {
                                        Task {
                                            do { try await appState.api.deleteUserInvite(id: inv.id) }
                                            catch { appState.showToast(error.localizedDescription, isError: true); return }
                                            await load()
                                        }
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.glass)
                                    .controlSize(.small)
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
        .navigationTitle("用户邀请")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCreate = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await load() }
        .alert("邀请新成员", isPresented: $showCreate) {
            TextField("邮箱地址", text: $email)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
            Button("取消", role: .cancel) {}
            Button("发送") {
                Task {
                    do {
                        _ = try await appState.api.createUserInvite(TSCreateUserInviteRequest(email: email, role: role))
                        email = ""
                        appState.showToast("已发送邀请")
                        await load()
                    } catch {
                        appState.showToast(error.localizedDescription, isError: true)
                    }
                }
            }
        }
    }

    private func load() async {
        do { invites = try await appState.api.listUserInvites() }
        catch { appState.showToast(error.localizedDescription, isError: true) }
    }
}
