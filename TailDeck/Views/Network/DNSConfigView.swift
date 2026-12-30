import SwiftUI

struct DNSConfigView: View {
    @Environment(AppState.self) private var appState
    @State private var magicDNS = true
    @State private var overrideLocalDNS = false
    @State private var useWithExitNode = false
    @State private var nameservers: [String] = []
    @State private var searchPaths: [String] = []
    @State private var splitDNS: [String: [String]] = [:]

    @State private var newNS = ""
    @State private var newSearchPath = ""
    @State private var showAddSplit = false
    @State private var isLoading = false
    @State private var ready = false
    @State private var original: TSDNSConfiguration?
    @State private var exitChanged = false

    var body: some View {
        ZStack {
            LiquidBackdrop()

            ScrollView {
                VStack(spacing: 14) {
                    // Core Preferences
                    GlassCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("DNS 偏好设置")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)

                            Toggle(isOn: Binding(get: { magicDNS }, set: { value in
                                Task { await updateMagicDNS(value) }
                            })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("MagicDNS").font(.subheadline.weight(.medium))
                                    Text("自动为 Tailnet 设备注册域名解析").font(.caption).foregroundStyle(.secondary)
                                }
                            }

                            Divider().opacity(0.4)

                            Toggle(isOn: $overrideLocalDNS) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("覆盖本地 DNS (overrideLocalDNS)").font(.subheadline.weight(.medium))
                                    Text("强制所有设备使用下方全局 Nameservers").font(.caption).foregroundStyle(.secondary)
                                }
                            }

                            .disabled(original == nil)
                            Toggle(isOn: Binding(get: { useWithExitNode }, set: { useWithExitNode = $0; exitChanged = true })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("配合 Exit Node 使用").font(.subheadline.weight(.medium))
                                    Text("启用出口节点时仍保持该 DNS 策略").font(.caption).foregroundStyle(.secondary)
                                }
                            }

                            .disabled(original == nil)
                            Button {
                                Task { await saveUnifiedConfig() }
                            } label: {
                                Label("保存统一 DNS 配置", systemImage: "checkmark.circle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                            .disabled(original == nil)
                            .controlSize(.small)
                        }
                    }

                    // Global Nameservers
                    GlassCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("全局 Nameservers")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)

                            if nameservers.isEmpty {
                                Text("暂无自定义全局 DNS。").font(.caption).foregroundStyle(.secondary)
                            } else {
                                ForEach(nameservers, id: \.self) { ns in
                                    HStack {
                                        Text(ns).font(.subheadline.monospaced())
                                        Spacer()
                                        Button(role: .destructive) {
                                            nameservers.removeAll { $0 == ns }
                                            Task { await saveNameservers() }
                                        } label: {
                                            Image(systemName: "trash").font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            HStack {
                                TextField("添加 IP（如 1.1.1.1）", text: $newNS)
                                    .textInputAutocapitalization(.never)
                                    .font(.subheadline.monospaced())
                                Button("添加") {
                                    let val = newNS.trimmingCharacters(in: .whitespaces)
                                    guard !val.isEmpty, !nameservers.contains(val) else { return }
                                    nameservers.append(val)
                                    newNS = ""
                                    Task { await saveNameservers() }
                                }
                                .buttonStyle(.glassProminent)
                                .controlSize(.small)
                            }
                        }
                    }

                    // Split DNS
                    GlassCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Split DNS（分域解析）")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    showAddSplit = true
                                } label: {
                                    Label("新增", systemImage: "plus")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                            }

                            if splitDNS.isEmpty {
                                Text("暂无 Split DNS 域名规则。").font(.caption).foregroundStyle(.secondary)
                            } else {
                                let domains = splitDNS.keys.sorted()
                                ForEach(domains, id: \.self) { domain in
                                    HStack(alignment: .top) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(domain).font(.subheadline.monospaced().weight(.semibold))
                                            Text((splitDNS[domain] ?? []).joined(separator: ", "))
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button(role: .destructive) {
                                            splitDNS.removeValue(forKey: domain)
                                            Task { await saveSplitDNS() }
                                        } label: {
                                            Image(systemName: "trash").font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    if domain != domains.last {
                                        Divider().opacity(0.35)
                                    }
                                }
                            }
                        }
                    }

                    // Search Paths
                    GlassCard(cornerRadius: 20, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Search Domains（搜索域）")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)

                            if searchPaths.isEmpty {
                                Text("暂无额外搜索域。").font(.caption).foregroundStyle(.secondary)
                            } else {
                                ForEach(searchPaths, id: \.self) { path in
                                    HStack {
                                        Text(path).font(.subheadline.monospaced())
                                        Spacer()
                                        Button(role: .destructive) {
                                            searchPaths.removeAll { $0 == path }
                                            Task { await saveSearchPaths() }
                                        } label: {
                                            Image(systemName: "trash").font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            HStack {
                                TextField("添加域名（如 corp.internal）", text: $newSearchPath)
                                    .textInputAutocapitalization(.never)
                                    .font(.subheadline.monospaced())
                                Button("添加") {
                                    let val = newSearchPath.trimmingCharacters(in: .whitespaces)
                                    guard !val.isEmpty, !searchPaths.contains(val) else { return }
                                    searchPaths.append(val)
                                    newSearchPath = ""
                                    Task { await saveSearchPaths() }
                                }
                                .buttonStyle(.glassProminent)
                                .controlSize(.small)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
                .disabled(!ready || isLoading)
            }
            .refreshable { await load() }
        }
        .navigationTitle("DNS 配置")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(isPresented: $showAddSplit) {
            AddSplitDNSSheet { domain, ips in
                splitDNS[domain] = ips
                Task { await saveSplitDNS() }
            }
        }
    }

    private func apply(_ config: TSDNSConfiguration) {
        original = config
        magicDNS = config.preferences?.magicDNS ?? false
        overrideLocalDNS = config.preferences?.overrideLocalDNS ?? false
        useWithExitNode = config.nameservers?.contains { $0.useWithExitNode == true } ?? false
        exitChanged = false
        nameservers = (config.nameservers ?? []).map(\.address)
        splitDNS = (config.splitDNS ?? [:]).mapValues { $0.map(\.address) }
        searchPaths = config.searchPaths ?? []
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        ready = false
        defer { isLoading = false }
        let client = appState.api
        do {
            do {
                apply(try await client.getDNSConfiguration())
            } catch TSAPIError.notFound {
                // Older servers lack per-resolver preferences. Never synthesize a full replacement.
                let snap = try await client.getDNSSnapshot()
                original = nil
                magicDNS = snap.magicDNS
                nameservers = snap.nameservers
                searchPaths = snap.searchPaths
                splitDNS = snap.splitDNS
            }
            ready = true
        } catch { appState.showToast(error.localizedDescription, isError: true) }
    }

    private func updateMagicDNS(_ enabled: Bool) async {
        guard ready, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await appState.api.setMagicDNS(enabled)
            magicDNS = enabled
            if original != nil {
                if original?.preferences == nil { original?.preferences = .init(magicDNS: enabled, overrideLocalDNS: nil) }
                original?.preferences?.magicDNS = enabled
            }
            appState.showToast(enabled ? "已开启 MagicDNS" : "已关闭 MagicDNS")
        } catch { appState.showToast(error.localizedDescription, isError: true) }
    }

    private enum Section { case global, split, search, preferences }
    private func saveNameservers() async { await save(.global) }
    private func saveSplitDNS() async { await save(.split) }
    private func saveSearchPaths() async { await save(.search) }
    private func saveUnifiedConfig() async { await save(.preferences) }

    private func save(_ section: Section) async {
        guard ready, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let client = appState.api
        let session = appState.sessionID
        do {
            if var config = original {
                let remote = try await client.getDNSConfiguration()
                guard session == appState.sessionID else { return }
                guard remote == config else {
                    apply(remote)
                    appState.showToast("DNS 已在其他位置更改，已重新载入，请重试", isError: true)
                    return
                }
                switch section {
                case .global:
                    config.nameservers = nameservers.map { address in
                        remote.nameservers?.first { $0.address == address } ?? .init(address: address, useWithExitNode: useWithExitNode)
                    }
                case .split:
                    config.splitDNS = [:]
                    for (domain, addresses) in splitDNS {
                        config.splitDNS?[domain] = addresses.map { address in
                            remote.splitDNS?[domain]?.first { $0.address == address } ?? .init(address: address)
                        }
                    }
                case .search:
                    config.searchPaths = searchPaths
                case .preferences:
                    config.preferences = .init(magicDNS: magicDNS, overrideLocalDNS: overrideLocalDNS)
                    if exitChanged {
                        config.nameservers = nameservers.map { .init(address: $0, useWithExitNode: useWithExitNode) }
                    }
                }
                try await client.setDNSConfiguration(config)
                original = config
                if section == .preferences { exitChanged = false }
            } else {
                switch section {
                case .global: try await client.setGlobalNameservers(nameservers)
                case .split: try await client.setSplitDNS(splitDNS)
                case .search: try await client.setSearchPaths(searchPaths)
                case .preferences: return
                }
            }
            appState.showToast("DNS 配置已保存")
        } catch {
            if let original { apply(original) }
            else {
                isLoading = false
                await load()
            }
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct AddSplitDNSSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (String, [String]) -> Void

    @State private var domain = ""
    @State private var servers = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("分域规则") {
                    TextField("域名（如 internal.example.com）", text: $domain)
                        .textInputAutocapitalization(.never)
                        .font(.body.monospaced())
                    TextField("Nameserver IPs（逗号分隔）", text: $servers)
                        .textInputAutocapitalization(.never)
                        .font(.body.monospaced())
                }
            }
            .navigationTitle("新增 Split DNS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let d = domain.trimmingCharacters(in: .whitespaces)
                        let ips = servers.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        guard !d.isEmpty, !ips.isEmpty else { return }
                        onSave(d, ips)
                        dismiss()
                    }
                    .disabled(domain.isEmpty || servers.isEmpty)
                }
            }
        }
    }
}
