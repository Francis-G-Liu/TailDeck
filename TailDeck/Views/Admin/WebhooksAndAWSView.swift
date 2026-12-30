import SwiftUI

struct WebhooksView: View {
    @Environment(AppState.self) private var appState
    @State private var webhooks: [TSWebhook] = []
    @State private var showCreate = false

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 12) {
                    if webhooks.isEmpty {
                        GlassEmptyState(
                            systemImage: "bell.badge.waveform",
                            title: "暂无 Webhooks",
                            message: "将设备审批、密钥过期、策略变更等事件实时推送到 Slack / Discord / 自定义 URL。",
                            actionTitle: "新建 Webhook",
                            action: { showCreate = true }
                        )
                    } else {
                        ForEach(webhooks) { wh in
                            GlassCard(cornerRadius: 20, padding: 14) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(wh.providerType?.isEmpty == false ? wh.providerType!.capitalized : "自定义 Webhook")
                                            .font(.headline)
                                        Spacer()
                                        StatusBadge(text: "\(wh.subscriptions.count) 事件", color: .orange)
                                    }
                                    Text(URL(string: wh.endpointUrl)?.host ?? "Webhook")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)

                                    HStack(spacing: 8) {
                                        Button("测试推送") {
                                            Task {
                                                do {
                                                    try await appState.api.testWebhook(id: wh.endpointId)
                                                    appState.showToast("已发送测试事件")
                                                } catch {
                                                    appState.showToast(error.localizedDescription, isError: true)
                                                }
                                            }
                                        }
                                        .buttonStyle(.glass).controlSize(.small)

                                        Button("轮换密钥") {
                                            Task {
                                                do {
                                                    let updated = try await appState.api.rotateWebhookSecret(id: wh.endpointId)
                                                    if let s = updated.secret {
                                                        appState.copyToClipboard(s, label: "新 Webhook Secret")
                                                    } else {
                                                        appState.showToast("密钥已轮换")
                                                    }
                                                    await load()
                                                } catch {
                                                    appState.showToast(error.localizedDescription, isError: true)
                                                }
                                            }
                                        }
                                        .buttonStyle(.glass).controlSize(.small)

                                        Spacer()
                                        Button(role: .destructive) {
                                            Task {
                                                do { try await appState.api.deleteWebhook(id: wh.endpointId) }
                                                catch { appState.showToast(error.localizedDescription, isError: true); return }
                                                await load()
                                            }
                                        } label: { Image(systemName: "trash") }
                                        .buttonStyle(.glass).controlSize(.small)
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
        .navigationTitle("Webhooks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCreate = true } label: { Image(systemName: "plus") }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showCreate) {
            CreateWebhookSheet { await load() }
        }
    }

    private func load() async {
        do {
            webhooks = try await appState.api.listWebhooks()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct CreateWebhookSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let onSaved: () async -> Void

    @State private var url = ""
    @State private var provider = ""
    @State private var selectedEvents: Set<String> = ["nodeNeedsApproval", "nodeKeyExpiringInOneDay", "policyUpdate"]

    var body: some View {
        NavigationStack {
            Form {
                Section("目标地址") {
                    TextField("https://example.com/webhook", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .font(.footnote.monospaced())
                    Picker("格式预设", selection: $provider) {
                        ForEach(TSWebhook.providerTypes, id: \.id) { Text($0.label).tag($0.id) }
                    }
                }
                Section("订阅事件 (\(selectedEvents.count))") {
                    ForEach(TSWebhook.availableEvents, id: \.id) { ev in
                        Toggle(ev.label, isOn: Binding(
                            get: { selectedEvents.contains(ev.id) },
                            set: { on in if on { selectedEvents.insert(ev.id) } else { selectedEvents.remove(ev.id) } }
                        ))
                        .font(.caption)
                    }
                }
            }
            .navigationTitle("新建 Webhook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        Task {
                            let req = TSCreateWebhookRequest(
                                endpointUrl: url.trimmingCharacters(in: .whitespaces),
                                providerType: provider.isEmpty ? nil : provider,
                                subscriptions: Array(selectedEvents).sorted()
                            )
                            do {
                                let created = try await appState.api.createWebhook(req)
                                if let s = created.secret {
                                    appState.copyToClipboard(s, label: "Webhook Secret")
                                } else {
                                    appState.showToast("已创建 Webhook")
                                }
                                await onSaved()
                                dismiss()
                            } catch {
                                appState.showToast(error.localizedDescription, isError: true)
                            }
                        }
                    }
                    .disabled(URL(string: url)?.scheme?.lowercased() != "https" || URL(string: url)?.host == nil || selectedEvents.isEmpty)
                }
            }
        }
    }
}

struct AWSExternalIDView: View {
    @Environment(AppState.self) private var appState
    @State private var result: TSAWSExternalIDResponse?
    @State private var roleArn = ""
    @State private var validateResp: TSValidateAWSTrustPolicyResponse?

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                VStack(spacing: 14) {
                    GlassCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("生成 AWS External ID")
                                .font(.headline)
                            Text("用于为 S3 日志流等 AWS 跨账户 IAM 角色创建安全 Trust Policy。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button {
                                Task {
                                    do {
                                        result = try await appState.api.createAWSExternalID()
                                        appState.showToast("已生成 External ID")
                                    } catch {
                                        appState.showToast(error.localizedDescription, isError: true)
                                    }
                                }
                            } label: {
                                Label("创建新的 External ID", systemImage: "plus.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                        }
                    }

                    if let result {
                        GlassCard(cornerRadius: 20, padding: 16, tint: .green.opacity(0.08)) {
                            VStack(alignment: .leading, spacing: 10) {
                                CopyableValueRow(label: "External ID", value: result.externalId)
                                if let acct = result.tailscaleAwsAccountId {
                                    CopyableValueRow(label: "AWS 账户", value: acct)
                                }
                                Divider().opacity(0.4)
                                TextField("输入 IAM Role ARN 校验信任策略", text: $roleArn)
                                    .textInputAutocapitalization(.never)
                                    .font(.caption.monospaced())
                                    .textFieldStyle(.roundedBorder)
                                Button("校验 Trust Policy") {
                                    Task {
                                        do {
                                            validateResp = try await appState.api.validateAWSTrustPolicy(id: result.externalId, roleArn: roleArn)
                                        } catch {
                                            appState.showToast(error.localizedDescription, isError: true)
                                        }
                                    }
                                }
                                .buttonStyle(.glass)
                                .disabled(roleArn.isEmpty)

                                if let validateResp {
                                    StatusBadge(
                                        text: validateResp.message ?? (validateResp.valid == true ? "校验通过" : "校验失败"),
                                        color: validateResp.valid == true ? .green : .red
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .navigationTitle("AWS External ID")
        .navigationBarTitleDisplayMode(.inline)
    }
}
