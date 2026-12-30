import SwiftUI

enum LogsTab: String, CaseIterable, Identifiable {
    case audit = "审计日志"
    case network = "流量日志"
    case stream = "Log Stream"

    var id: String { rawValue }
}

struct LogsAndStreamView: View {
    @Environment(AppState.self) private var appState
    @State private var tab: LogsTab = .audit
    @State private var rangeHours = 24
    @State private var configLogs: [TSConfigLogEntry] = []
    @State private var networkLogs: [TSNetworkLogEntry] = []
    @State private var streamType: TSLogStreamType = .configuration
    @State private var loadedType: TSLogStreamType?
    @State private var busy = false
    @State private var loadID = UUID()
    @State private var streamConfig = TSLogStreamConfig()

    var body: some View {
        ZStack {
            LiquidBackdrop()
            ScrollView {
                LazyVStack(spacing: 14) {
                    Picker("类型", selection: $tab) {
                        ForEach(LogsTab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(busy)

                    if tab != .stream {
                        Picker("时间范围", selection: $rangeHours) {
                            Text("1 小时").tag(1)
                            Text("24 小时").tag(24)
                            Text("7 天").tag(168)
                        }
                        .pickerStyle(.segmented)
                    }

                    switch tab {
                    case .audit:
                        auditList
                    case .network:
                        networkList
                    case .stream:
                        streamEditor
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await load() }
        }
        .navigationTitle("日志与日志流")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(tab.rawValue)-\(rangeHours)-\(streamType.rawValue)") { await load() }
    }

    private var auditList: some View {
        Group {
            if configLogs.isEmpty {
                GlassEmptyState(systemImage: "doc.text", title: "暂无审计日志", message: "请确认时间范围，并确保凭据包含 logs:configuration:read。")
            } else {
                ForEach(configLogs) { log in
                    GlassCard(cornerRadius: 18, padding: 13) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                StatusBadge(text: log.action ?? "EVENT", color: .blue)
                                Text(log.target?.type ?? "").font(.caption2.monospaced()).foregroundStyle(.secondary)
                                Spacer()
                                Text(TSDateParser.relativeString(from: log.date)).font(.caption2).foregroundStyle(.secondary)
                            }
                            Text(log.target?.name ?? log.target?.property ?? "-").font(.subheadline.weight(.semibold))
                            Text("操作者：\(log.actor?.loginName ?? "system") · 来源：\(log.origin ?? "-")")
                                .font(.caption2).foregroundStyle(.secondary)
                            if let newVal = log.new {
                                Text("新值：\(newVal.displayString)").font(.caption2.monospaced()).foregroundStyle(.teal)
                            }
                        }
                    }
                }
            }
        }
    }

    private var networkList: some View {
        Group {
            if networkLogs.isEmpty {
                GlassEmptyState(systemImage: "waveform.path.ecg", title: "暂无网络流量日志", message: "需在 Tailnet 设置开启网络流量日志采集，且具备 logs:network:read 权限。")
            } else {
                ForEach(networkLogs) { entry in
                    GlassCard(cornerRadius: 18, padding: 13) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(entry.nodeId ?? "unknown").font(.subheadline.monospaced().weight(.semibold))
                                Spacer()
                                StatusBadge(text: "\(entry.totalFlows) 条流", color: .purple)
                            }
                            Text(TSDateParser.shortDateTime(from: entry.date)).font(.caption2).foregroundStyle(.secondary)
                            ForEach((entry.virtualTraffic ?? []).prefix(3), id: \.self) { f in
                                Text("\(f.src ?? "") → \(f.dst ?? "")  (TX \(f.txBytes ?? 0)B / RX \(f.rxBytes ?? 0)B)")
                                    .font(.caption2.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private var streamEditor: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Picker("日志流类型", selection: $streamType) {
                    ForEach(TSLogStreamType.allCases) { Text($0.title).tag($0) }
                }
                .disabled(busy)

                Picker("目标平台", selection: Binding(
                    get: { streamConfig.destinationType },
                    set: { destination in
                        if destination != streamConfig.destinationType {
                            streamConfig = TSLogStreamConfig(destinationType: destination)
                        }
                    }
                )) {
                    ForEach(TSLogStreamConfig.destinations, id: \.id) { Text($0.label).tag($0.id) }
                }

                if streamConfig.destinationType == "s3" {
                    TextField("S3 Bucket", text: binding(\.s3Bucket)).textFieldStyle(.roundedBorder)
                    TextField("AWS Region", text: binding(\.s3Region)).textFieldStyle(.roundedBorder)
                    TextField("Role ARN", text: binding(\.s3RoleArn)).textFieldStyle(.roundedBorder)
                    TextField("External ID（可选）", text: binding(\.s3ExternalId)).textFieldStyle(.roundedBorder)
                } else if streamConfig.destinationType == "gcs" {
                    TextField("GCS Bucket", text: binding(\.gcsBucket)).textFieldStyle(.roundedBorder)
                    SecureField("GCS 凭据", text: binding(\.gcsCredentials)).textFieldStyle(.roundedBorder)
                } else {
                    TextField("接收 URL", text: binding(\.url)).textFieldStyle(.roundedBorder)
                    SecureField("Token / Key", text: binding(\.token)).textFieldStyle(.roundedBorder)
                }

                Picker("压缩格式", selection: Binding(
                    get: { streamConfig.compressionFormat ?? "zstd" },
                    set: { streamConfig.compressionFormat = $0 }
                )) {
                    ForEach(TSLogStreamConfig.compressionFormats, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 10) {
                    Button {
                        Task { await updateStream(delete: false) }
                    } label: {
                        Label("保存配置", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)

                    Button(role: .destructive) {
                        Task { await updateStream(delete: true) }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.glass)
                }
                .disabled(loadedType != streamType || busy)
            }
            .disabled(busy)
        }
    }

    private func binding(_ kp: WritableKeyPath<TSLogStreamConfig, String?>) -> Binding<String> {
        Binding(get: { streamConfig[keyPath: kp] ?? "" }, set: { streamConfig[keyPath: kp] = $0.isEmpty ? nil : $0 })
    }

    private func updateStream(delete: Bool) async {
        guard !busy, loadedType == streamType else { return }
        busy = true
        defer { busy = false }
        do {
            if delete {
                try await appState.api.deleteLogStream(type: streamType)
                streamConfig = TSLogStreamConfig()
            } else {
                var payload = streamConfig
                if payload.destinationType == "s3" {
                    guard let role = payload.s3RoleArn, !role.isEmpty else {
                        appState.showToast("请填写 S3 Role ARN", isError: true)
                        return
                    }
                    payload.s3AuthenticationType = "rolearn"
                }
                streamConfig = try await appState.api.setLogStream(type: streamType, config: payload)
            }
            appState.showToast(delete ? "已停用日志流" : "日志流配置已保存")
        } catch { appState.showToast(error.localizedDescription, isError: true) }
    }

    private func load() async {
        guard !busy else { return }
        let requestID = UUID()
        loadID = requestID
        let end = Date()
        let start = end.addingTimeInterval(-Double(rangeHours) * 3600)
        let type = streamType
        configLogs = []
        networkLogs = []
        loadedType = nil
        streamConfig = TSLogStreamConfig()
        do {
            switch tab {
            case .audit:
                let result = try await appState.api.getConfigurationLogs(start: start, end: end)
                if loadID == requestID && !Task.isCancelled { configLogs = result }
            case .network:
                let result = try await appState.api.getNetworkLogs(start: start, end: end)
                if loadID == requestID && !Task.isCancelled { networkLogs = result }
            case .stream:
                let result = try await appState.api.getLogStream(type: type)
                guard loadID == requestID, !Task.isCancelled, type == streamType else { return }
                streamConfig = result ?? TSLogStreamConfig()
                loadedType = type
            }
        } catch {
            if loadID == requestID && !Task.isCancelled { appState.showToast(error.localizedDescription, isError: true) }
        }
    }
}
