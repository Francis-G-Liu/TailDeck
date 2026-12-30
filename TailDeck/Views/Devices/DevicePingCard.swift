import SwiftUI

struct DevicePingCard: View {
    @Environment(AppState.self) private var appState
    let device: TSDevice

    @State private var useMagicDNS = false
    @State private var portText = "443"
    @State private var probeCount = 6
    @State private var samples: [TSPingSample] = []
    @State private var isRunning = false
    @State private var pingTask: Task<Void, Never>?

    private let quickPorts = ["443", "80", "22", "8080"]
    private let countPresets = [4, 6, 10]

    private var summary: TSPingSummary {
        TSPingSummary(samples: samples)
    }

    private var targetHost: String {
        if useMagicDNS { return device.name }
        return device.ipv4 ?? device.name
    }

    private var sortedDERPLatencies: [(region: String, entry: TSDERPLatency)] {
        guard let map = device.clientConnectivity?.latency, !map.isEmpty else { return [] }
        return map.map { (region: $0.key, entry: $0.value) }
            .sorted { lhs, rhs in
                if (lhs.entry.preferred == true) != (rhs.entry.preferred == true) {
                    return lhs.entry.preferred == true
                }
                return (lhs.entry.latencyMs ?? .infinity) < (rhs.entry.latencyMs ?? .infinity)
            }
    }

    var body: some View {
        GlassCard(cornerRadius: 20, padding: 16, tint: .teal.opacity(0.05)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Ping 延迟测速", systemImage: "waveform.path.ecg")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if isRunning {
                        let prefix = appState.activeProfile?.isDemo == true ? "演示 · 探测中" : "探测中"
                        StatusBadge(text: "\(prefix) \(samples.count)/\(probeCount)", color: .teal)
                    } else if appState.activeProfile?.isDemo == true {
                        StatusBadge(text: "演示模拟", color: .purple)
                    }
                }

                // Target & Port controls
                if device.ipv4 != nil {
                    Picker("目标地址", selection: $useMagicDNS) {
                        Text("IPv4").tag(false)
                        Text("MagicDNS").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .disabled(isRunning)
                }

                HStack(spacing: 8) {
                    Text("TCP 端口")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("443", text: $portText)
                        .keyboardType(.numberPad)
                        .font(.caption.monospaced())
                        .frame(width: 60)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        .disabled(isRunning)

                    Spacer()

                    ForEach(quickPorts, id: \.self) { p in
                        Button(p) {
                            portText = p
                        }
                        .font(.caption2.monospaced().weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(portText == p ? Color.accentColor.opacity(0.20) : Color.primary.opacity(0.06), in: Capsule())
                        .foregroundStyle(portText == p ? Color.accentColor : .secondary)
                        .buttonStyle(.plain)
                        .disabled(isRunning)
                    }
                }

                HStack(spacing: 10) {
                    Picker("次数", selection: $probeCount) {
                        ForEach(countPresets, id: \.self) { c in
                            Text("\(c) 次").tag(c)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(isRunning)

                    if isRunning {
                        Button {
                            stopPing()
                        } label: {
                            Label("停止", systemImage: "stop.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(minWidth: 92)
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button {
                            startPing()
                        } label: {
                            Label("测延迟", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(minWidth: 92)
                        }
                        .buttonStyle(.glassProminent)
                    }
                }

                // Results summary + mini sparkline bars
                if !samples.isEmpty {
                    HStack(spacing: 8) {
                        statTile("最小", value: formatMs(summary.minMs), color: .green)
                        statTile("平均", value: formatMs(summary.avgMs), color: latencyColor(summary.avgMs))
                        statTile("最大", value: formatMs(summary.maxMs), color: .orange)
                        statTile("丢包", value: "\(Int(summary.lossPercent.rounded()))%", color: summary.lossPercent > 0 ? .red : .secondary)
                    }

                    // Mini bar chart of RTT per sample
                    let maxBar = max(50.0, (summary.maxMs ?? 50.0) * 1.15)
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(samples) { s in
                            VStack(spacing: 3) {
                                if let ms = s.latencyMs {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(latencyColor(ms))
                                        .frame(height: max(8, CGFloat(ms / maxBar) * 44))
                                } else {
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.red.opacity(0.65))
                                        .frame(height: 6)
                                }
                                Text("#\(s.sequence)")
                                    .font(.system(size: 9).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 60, alignment: .bottom)
                    .padding(.vertical, 4)

                    // Recent probe detail lines
                    VStack(spacing: 4) {
                        ForEach(samples.suffix(4)) { s in
                            HStack {
                                Text("第 \(s.sequence) 次")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let ms = s.latencyMs {
                                    Text(String(format: "%.1f ms", ms))
                                        .font(.caption2.monospaced().weight(.semibold))
                                        .foregroundStyle(latencyColor(ms))
                                } else {
                                    Text(s.errorMessage ?? "超时")
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                        }
                    }
                }

                // Cloud-reported DERP latency snapshot
                if !sortedDERPLatencies.isEmpty {
                    Divider().opacity(0.35)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("云端上报 DERP 节点延迟快照")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        let maxDerp = max(40.0, sortedDERPLatencies.compactMap(\.entry.latencyMs).max() ?? 40.0)
                        ForEach(sortedDERPLatencies, id: \.region) { item in
                            HStack(spacing: 8) {
                                HStack(spacing: 4) {
                                    Text(item.region.uppercased())
                                        .font(.caption.monospaced().weight(.semibold))
                                    if item.entry.preferred == true {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.yellow)
                                    }
                                }
                                .frame(width: 56, alignment: .leading)

                                GeometryReader { geo in
                                    let ratio = min(1.0, (item.entry.latencyMs ?? 0) / maxDerp)
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.primary.opacity(0.08))
                                        Capsule()
                                            .fill(latencyColor(item.entry.latencyMs))
                                            .frame(width: max(6, geo.size.width * ratio))
                                    }
                                }
                                .frame(height: 6)

                                Text(formatMs(item.entry.latencyMs))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 58, alignment: .trailing)
                            }
                        }
                    }
                }

                Text(
                    sortedDERPLatencies.isEmpty
                        ? "使用 TCP 握手测量 RTT；当本机已接入同一 Tailnet 时可测得端到端真实延迟。"
                        : "使用 TCP 握手测量 RTT；当本机已接入同一 Tailnet 时可测得端到端真实延迟，否则请参考上方 DERP 快照。"
                )
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .onDisappear { stopPing() }
    }

    private func statTile(_ label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.caption.monospaced().weight(.bold))
                .foregroundStyle(color)
                .lineLimit(1)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func startPing() {
        let parsed = UInt16(portText.trimmingCharacters(in: .whitespaces)) ?? 443
        let port: UInt16 = parsed == 0 ? 443 : parsed
        portText = String(port)
        samples = []
        isRunning = true

        let host = targetHost
        let count = probeCount
        let isDemo = appState.activeProfile?.isDemo == true
        let dev = device

        pingTask = Task {
            for seq in 1...count {
                if Task.isCancelled { break }
                let sample: TSPingSample
                if isDemo {
                    sample = await PingProbeService.simulatedPing(device: dev, sequence: seq)
                } else {
                    sample = await PingProbeService.tcpPing(host: host, port: port, sequence: seq)
                }
                if Task.isCancelled { break }
                withAnimation(.spring(duration: 0.25)) {
                    samples.append(sample)
                }
                if seq < count {
                    try? await Task.sleep(for: .milliseconds(220))
                }
            }
            if !Task.isCancelled { isRunning = false }
        }
    }

    private func stopPing() {
        pingTask?.cancel()
        pingTask = nil
        isRunning = false
    }

    private func formatMs(_ ms: Double?) -> String {
        guard let ms else { return "-" }
        return String(format: "%.1f ms", ms)
    }

    private func latencyColor(_ ms: Double?) -> Color {
        guard let ms else { return .secondary }
        if ms < 40 { return .green }
        if ms < 100 { return .teal }
        if ms < 200 { return .orange }
        return .red
    }
}
