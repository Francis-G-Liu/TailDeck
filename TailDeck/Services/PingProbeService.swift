import Foundation
import Network
import os

struct TSPingSample: Identifiable, Sendable {
    let id = UUID()
    let sequence: Int
    let latencyMs: Double?
    let errorMessage: String?
    let timestamp: Date

    var succeeded: Bool { latencyMs != nil }
}

struct TSPingSummary: Sendable {
    let samples: [TSPingSample]

    var succeededLatencies: [Double] {
        samples.compactMap(\.latencyMs)
    }

    var minMs: Double? { succeededLatencies.min() }
    var maxMs: Double? { succeededLatencies.max() }

    var avgMs: Double? {
        guard !succeededLatencies.isEmpty else { return nil }
        return succeededLatencies.reduce(0, +) / Double(succeededLatencies.count)
    }

    var jitterMs: Double? {
        guard succeededLatencies.count >= 2 else { return nil }
        var totalDiff = 0.0
        for i in 1..<succeededLatencies.count {
            totalDiff += abs(succeededLatencies[i] - succeededLatencies[i - 1])
        }
        return totalDiff / Double(succeededLatencies.count - 1)
    }

    var lossPercent: Double {
        guard !samples.isEmpty else { return 0 }
        let failed = samples.filter { !$0.succeeded }.count
        return Double(failed) / Double(samples.count) * 100.0
    }
}

enum PingProbeService {
    private static let queue = DispatchQueue(label: "com.taildeck.ping", qos: .userInitiated)
    /// Performs a single TCP handshake RTT probe using Network.framework.
    static func tcpPing(
        host: String,
        port: UInt16,
        timeoutSeconds: TimeInterval = 2.0,
        sequence: Int
    ) async -> TSPingSample {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            return TSPingSample(sequence: sequence, latencyMs: nil, errorMessage: "端口无效", timestamp: Date())
        }

        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            return TSPingSample(sequence: sequence, latencyMs: nil, errorMessage: "目标地址为空", timestamp: Date())
        }

        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(trimmedHost), port: nwPort)
        let parameters = NWParameters.tcp
        let connection = NWConnection(to: endpoint, using: parameters)
        let start = DispatchTime.now().uptimeNanoseconds
        let settled = OSAllocatedUnfairLock(initialState: false)

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let finish: @Sendable (Double?, String?) -> Void = { latencyMs, error in
                    let shouldResume = settled.withLock { flag -> Bool in
                        if flag { return false }
                        flag = true
                        return true
                    }
                    guard shouldResume else { return }
                    connection.stateUpdateHandler = nil
                    connection.cancel()
                    continuation.resume(
                        returning: TSPingSample(
                            sequence: sequence,
                            latencyMs: latencyMs,
                            errorMessage: error,
                            timestamp: Date()
                        )
                    )
                }

                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        let rtt = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                        finish(rtt, nil)
                    case .failed(let err):
                        finish(nil, conciseError(err))
                    case .cancelled:
                        finish(nil, "已取消")
                    default:
                        break
                    }
                }

                connection.start(queue: queue)

                queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                    finish(nil, "请求超时")
                }
            }
        } onCancel: {
            connection.cancel()
        }
    }

    /// Generates a realistic simulated ping sample for Demo Mode.
    static func simulatedPing(
        device: TSDevice,
        sequence: Int
    ) async -> TSPingSample {
        guard device.isOnline else {
            try? await Task.sleep(for: .milliseconds(450))
            return TSPingSample(sequence: sequence, latencyMs: nil, errorMessage: "设备离线（超时）", timestamp: Date())
        }

        let baseLatency: Double = {
            if let derp = device.clientConnectivity?.derp,
               let lat = device.clientConnectivity?.latency?[derp]?.latencyMs {
                return max(4.0, lat)
            }
            return 28.0
        }()

        let jitter = Double.random(in: -3.5...6.5)
        let rtt = max(1.8, baseLatency + jitter)
        let delayMs = min(380, max(120, Int(rtt * 4)))
        try? await Task.sleep(for: .milliseconds(delayMs))

        return TSPingSample(
            sequence: sequence,
            latencyMs: rtt,
            errorMessage: nil,
            timestamp: Date()
        )
    }

    private static func conciseError(_ error: NWError) -> String {
        switch error {
        case .posix(let code):
            switch code {
            case .ECONNREFUSED: return "端口拒绝连接"
            case .ETIMEDOUT: return "连接超时"
            case .EHOSTUNREACH, .ENETUNREACH: return "目标不可达"
            default: return "网络错误 (\(code.rawValue))"
            }
        case .dns:
            return "DNS 解析失败"
        default:
            return "连接失败"
        }
    }
}
