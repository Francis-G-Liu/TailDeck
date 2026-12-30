import Foundation

enum TSAuthMethod: String, Codable, CaseIterable, Identifiable, Sendable {
    case oauth = "oauth"
    case apiKey = "apiKey"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .oauth: return "OAuth 客户端（推荐）"
        case .apiKey: return "API Access Token"
        }
    }

    var subtitle: String {
        switch self {
        case .oauth: return "凭据永不过期，App 自动续签 1 小时短期令牌，支持精细权限 Scope。"
        case .apiKey: return "格式 tskey-api-...，最长有效期 90 天，配置简单适合快速体验。"
        }
    }
}

struct TailnetProfile: Codable, Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    var name: String
    var tailnet: String // "-" or e.g. "example.com" / "tailnet-1234.ts.net"
    var baseURL: String // default "https://api.tailscale.com"
    var authMethod: TSAuthMethod
    var oauthClientId: String // non-secret identifier
    var isDemo: Bool

    init(
        id: UUID = UUID(),
        name: String,
        tailnet: String = "-",
        baseURL: String = "https://api.tailscale.com",
        authMethod: TSAuthMethod = .oauth,
        oauthClientId: String = "",
        isDemo: Bool = false
    ) {
        self.id = id
        self.name = name
        self.tailnet = tailnet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "-" : tailnet
        self.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "https://api.tailscale.com" : baseURL
        self.authMethod = authMethod
        self.oauthClientId = oauthClientId
        self.isDemo = isDemo
    }

    // Bind saved credentials to the exact API endpoint, including any reverse-proxy prefix.
    var apiEndpoint: String? {
        let input = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: input, encodingInvalidCharacters: false),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              !parts.path.contains("\\"), !parts.percentEncodedPath.contains("%"),
              !parts.path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }),
              (1...65535).contains(parts.port ?? 443) else { return nil }
        parts.scheme = "https"
        parts.host = host.lowercased()
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        if !parts.path.hasSuffix("/api/v2") { parts.path += "/api/v2" }
        return parts.url?.absoluteString
    }

    func mayReuseCredential(from old: TailnetProfile) -> Bool {
        id == old.id && apiEndpoint != nil && apiEndpoint == old.apiEndpoint &&
        authMethod == old.authMethod && (authMethod != .oauth || oauthClientId == old.oauthClientId)
    }

    static let demo = TailnetProfile(
        id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
        name: "演示网络 (Demo)",
        tailnet: "demo.ts.net",
        baseURL: "https://api.tailscale.com",
        authMethod: .oauth,
        oauthClientId: "demo-client",
        isDemo: true
    )

    static let recommendedScopes: [(scope: String, reason: String)] = [
        ("devices:core", "设备列表、审批、重命名、标签、密钥过期、IP"),
        ("devices:routes", "子网路由与 Exit Node 启用/禁用"),
        ("devices:posture_attributes", "读取与设置设备姿态属性"),
        ("device_invites", "查询与撤销设备分享，创建需用户 API Token"),
        ("dns", "MagicDNS、全局 DNS、搜索域与 Split DNS"),
        ("policy_file", "读取、校验、预览与更新 ACL 策略"),
        ("auth_keys", "创建、查看与吊销 Auth Key"),
        ("users", "成员审批、停用、恢复、改角色、删除。邀请需用户 API Token"),
        ("feature_settings", "功能设置、路由策略与设备姿态集成"),
        ("networking_settings", "HTTPS 证书等网络设置"),
        ("account_settings", "组织联系人"),
        ("services", "服务与主机审批"),
        ("log_streaming", "日志流与 AWS External ID"),
        ("tailnets", "组织 Tailnet 列表与创建"),
        ("oauth_keys", "OAuth 客户端"),
        ("federated_keys", "联邦身份"),
        ("webhooks", "创建、编辑、测试、轮换密钥与删除 Webhook"),
        ("logs:configuration:read", "查看配置审计日志"),
        ("logs:network:read", "查看网络流量日志"),
        ("logs:network", "切换网络流量日志采集")
    ]
}
