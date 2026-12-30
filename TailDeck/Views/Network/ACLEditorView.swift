import SwiftUI

struct ACLEditorView: View {
    @Environment(AppState.self) private var appState
    @State private var content = ""
    @State private var etag: String?
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var validationResult: TSACLValidateResult?
    @State private var showPreviewSheet = false
    @State private var previewTarget = ""
    @State private var previewType = "user"
    @State private var previewMatches: [TSACLPreviewMatch] = []

    var body: some View {
        ZStack {
            LiquidBackdrop()

            VStack(spacing: 12) {
                // Status strip
                GlassCard(cornerRadius: 16, padding: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("HuJSON 策略文件")
                                .font(.subheadline.weight(.semibold))
                            Text(etag.map { "ETag: \($0)" } ?? "ETag: 未加载")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("预览规则") {
                            showPreviewSheet = true
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)

                if let result = validationResult {
                    GlassCard(cornerRadius: 14, padding: 10, tint: result.isValid ? .green.opacity(0.14) : .red.opacity(0.14)) {
                        HStack(spacing: 8) {
                            Image(systemName: result.isValid ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(result.isValid ? .green : .red)
                            Text(result.message)
                                .font(.caption)
                                .foregroundStyle(.primary)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 16)
                }

                // Monospace HuJSON Editor inside Glass surface
                TextEditor(text: $content)
                    .disabled(isLoading || isSaving)
                    .font(.footnote.monospaced())
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
                    .padding(.horizontal, 16)

                // Floating Glass Action Bar
                GlassEffectContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            Task { await validate() }
                        } label: {
                            Label("校验", systemImage: "checkmark.seal")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .disabled(isSaving || content.isEmpty)

                        Button {
                            Task { await save() }
                        } label: {
                            Label(isSaving ? "保存中…" : "安全保存", systemImage: "arrow.up.doc.fill")
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(isSaving || content.isEmpty)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
        }
        .navigationTitle("ACL 策略")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await load() }
                } label: {
                    if isLoading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    appState.copyToClipboard(content, label: "ACL 策略")
                } label: {
                    Image(systemName: "doc.on.doc")
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showPreviewSheet) {
            NavigationStack {
                Form {
                    Section("预览参数（实验性端点）") {
                        Picker("类型", selection: $previewType) {
                            Text("用户 (user)").tag("user")
                            Text("IP / 地址 (ipport)").tag("ipport")
                        }
                        .pickerStyle(.segmented)
                        TextField("用户邮箱或 IP:端口", text: $previewTarget)
                            .textInputAutocapitalization(.never)
                            .font(.body.monospaced())
                        Button("运行规则预览") {
                            Task { await runPreview() }
                        }
                    }
                    Section("命中结果 (\(previewMatches.count))") {
                        if previewMatches.isEmpty {
                            Text("暂无结果，点击上方按钮查询。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(previewMatches) { m in
                                VStack(alignment: .leading, spacing: 4) {
                                    if let users = m.users {
                                        Text("Users: \(users.joined(separator: ", "))")
                                            .font(.caption.monospaced().weight(.semibold))
                                    }
                                    if let ports = m.ports {
                                        Text("Ports: \(ports.joined(separator: ", "))")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    if let via = m.via, !via.isEmpty {
                                        Text("Via: \(via.joined(separator: ", "))")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.teal)
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("ACL 规则预览")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showPreviewSheet = false }
                    }
                }
            }
        }
    }

    private func load() async {
        guard !isSaving, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let doc = try await appState.api.getACL()
            content = doc.content
            etag = doc.etag
            validationResult = nil
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func validate() async {
        do {
            let draft = content
            let result = try await appState.api.validateACL(content: draft)
            if draft == content { validationResult = result }
        } catch {
            validationResult = TSACLValidateResult(isValid: false, message: error.localizedDescription)
        }
    }

    private func save() async {
        guard !isLoading, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let client = appState.api
            let session = appState.sessionID
            let draft = content
            let version = etag
            let validation = try await client.validateACL(content: draft)
            guard session == appState.sessionID else { return }
            guard validation.isValid else { validationResult = validation; return }
            let doc = try await client.setACL(content: draft, ifMatch: version)
            content = doc.content
            etag = doc.etag
            validationResult = TSACLValidateResult(isValid: true, message: "已成功保存到 Tailscale")
            appState.showToast("ACL 策略已更新")
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func runPreview() async {
        do {
            let resp = try await appState.api.previewACL(type: previewType, previewFor: previewTarget, content: content)
            previewMatches = resp.matches ?? []
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}
