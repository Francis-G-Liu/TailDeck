import Foundation

// MARK: - Tailscale Services (TailVIPs)

struct TSServicesResponse: Codable, Sendable {
    var vipServices: [TSService]

    enum CodingKeys: String, CodingKey {
        case vipServices
        case services
    }

    init(vipServices: [TSService] = []) {
        self.vipServices = vipServices
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let vips = try c.decodeIfPresent([TSService].self, forKey: .vipServices) {
            vipServices = vips
        } else if let svcs = try c.decodeIfPresent([TSService].self, forKey: .services) {
            vipServices = svcs
        } else {
            vipServices = []
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(vipServices, forKey: .vipServices)
    }
}

struct TSService: Codable, Identifiable, Hashable, Sendable {
    var id: String { name }
    var name: String
    var displayName: String?
    var addrs: [String]?
    var comment: String?
    var annotations: [String: String]?
    var ports: [String]?
    var tags: [String]?
    var serviceType: String?

    init(
        name: String,
        displayName: String? = nil,
        addrs: [String]? = nil,
        comment: String? = nil,
        annotations: [String: String]? = nil,
        ports: [String]? = nil,
        tags: [String]? = nil,
        serviceType: String? = nil
    ) {
        self.name = name
        self.displayName = displayName
        self.addrs = addrs
        self.comment = comment
        self.annotations = annotations
        self.ports = ports
        self.tags = tags
        self.serviceType = serviceType
    }

    var effectiveTitle: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return name
    }

    var primaryVIP: String {
        addrs?.first ?? "自动分配"
    }
}

struct TSServiceDevicesResponse: Decodable, Sendable {
    var devices: [TSServiceHostDevice]
    enum CodingKeys: String, CodingKey { case hosts, devices }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        devices = try c.decodeIfPresent([TSServiceHostDevice].self, forKey: .hosts)
            ?? c.decodeIfPresent([TSServiceHostDevice].self, forKey: .devices) ?? []
    }
}

struct TSServiceHostDevice: Codable, Identifiable, Hashable, Sendable {
    var id: String { nodeId }
    var nodeId: String
    var name: String?
    var addresses: [String]?
    var approved: Bool?
    var status: String?

    init(nodeId: String, name: String? = nil, addresses: [String]? = nil, approved: Bool? = false, status: String? = nil) {
        self.nodeId = nodeId
        self.name = name
        self.addresses = addresses
        self.approved = approved
        self.status = status
    }

    enum CodingKeys: String, CodingKey {
        case nodeId, id, name, addresses, approved, status, stableNodeID, approvalLevel, configured
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nodeId = try c.decodeIfPresent(String.self, forKey: .stableNodeID)
            ?? c.decodeIfPresent(String.self, forKey: .nodeId) ?? c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        addresses = try c.decodeIfPresent([String].self, forKey: .addresses)
        approved = try c.decodeIfPresent(Bool.self, forKey: .approved)
        if let level = try c.decodeIfPresent(String.self, forKey: .approvalLevel) {
            approved = level == "approved:auto" || level == "approved:manual"
        }
        status = try c.decodeIfPresent(String.self, forKey: .configured) ?? c.decodeIfPresent(String.self, forKey: .status)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(nodeId, forKey: .nodeId)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(addresses, forKey: .addresses)
        try c.encodeIfPresent(approved, forKey: .approved)
        try c.encodeIfPresent(status, forKey: .status)
    }
}

struct TSServiceApprovalResponse: Codable, Sendable {
    var approved: Bool
    var autoApproved: Bool?
}

// MARK: - Apps (App Connectors via ACL nodeAttrs)

struct TSAppConnector: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var connectors: [String]
    var domains: [String]
    var routes: [String]
    var presetAppID: String?
    var target: [String]

    init(
        id: String = UUID().uuidString,
        name: String,
        connectors: [String] = [],
        domains: [String] = [],
        routes: [String] = [],
        presetAppID: String? = nil,
        target: [String] = ["*"]
    ) {
        self.id = id
        self.name = name
        self.connectors = connectors
        self.domains = domains
        self.routes = routes
        self.presetAppID = presetAppID
        self.target = target
    }

    static let presetApps: [(id: String, label: String, sampleDomains: [String])] = [
        ("github", "GitHub", ["github.com", "*.github.com", "*.githubusercontent.com"]),
        ("aws", "AWS Console", ["*.amazonaws.com", "aws.amazon.com"]),
        ("gcp", "Google Cloud", ["*.googleapis.com", "console.cloud.google.com"]),
        ("azure", "Microsoft Azure", ["*.azure.com", "portal.azure.com"]),
        ("salesforce", "Salesforce", ["*.salesforce.com", "*.force.com"]),
        ("slack", "Slack", ["*.slack.com", "slack.com"]),
        ("atlassian", "Atlassian (Jira/Confluence)", ["*.atlassian.net", "*.atlassian.com"]),
        ("openai", "OpenAI API", ["api.openai.com", "platform.openai.com"])
    ]
}

// MARK: - Device Posture Integrations

struct TSPostureIntegrationsResponse: Codable, Sendable {
    var integrations: [TSPostureIntegration]

    init(integrations: [TSPostureIntegration] = []) {
        self.integrations = integrations
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        integrations = try c.decodeIfPresent([TSPostureIntegration].self, forKey: .integrations) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case integrations
    }
}

struct TSPostureIntegration: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var provider: String
    var cloudId: String?
    var clientId: String?
    var tenantId: String?
    var configUpdated: String?
    var status: TSPostureIntegrationStatus?

    init(
        id: String = UUID().uuidString,
        provider: String,
        cloudId: String? = nil,
        clientId: String? = nil,
        tenantId: String? = nil,
        configUpdated: String? = nil,
        status: TSPostureIntegrationStatus? = nil
    ) {
        self.id = id
        self.provider = provider
        self.cloudId = cloudId
        self.clientId = clientId
        self.tenantId = tenantId
        self.configUpdated = configUpdated
        self.status = status
    }

    enum CodingKeys: String, CodingKey {
        case id, provider, cloudId, clientId, tenantId, configUpdated, status
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        provider = try c.decodeIfPresent(String.self, forKey: .provider) ?? "custom"
        cloudId = try c.decodeIfPresent(String.self, forKey: .cloudId)
        clientId = try c.decodeIfPresent(String.self, forKey: .clientId)
        tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId)
        configUpdated = try c.decodeIfPresent(String.self, forKey: .configUpdated)
        status = try c.decodeIfPresent(TSPostureIntegrationStatus.self, forKey: .status)
    }

    static let providers: [(id: String, label: String)] = [
        ("falcon", "CrowdStrike Falcon"),
        ("intune", "Microsoft Intune"),
        ("jamfpro", "Jamf Pro"),
        ("kandji", "Kandji"),
        ("kolide", "Kolide"),
        ("sentinelone", "SentinelOne")
    ]

    var providerDisplayName: String {
        Self.providers.first { $0.id == provider.lowercased() }?.label ?? provider
    }
}

struct TSPostureIntegrationStatus: Codable, Hashable, Sendable {
    enum CodingKeys: String, CodingKey {
        case lastSynced = "lastSync"
        case providerStatus, matchedCount, possibleMatchedCount, error
    }
    var lastSynced: String?
    var providerStatus: String?
    var matchedCount: Int?
    var possibleMatchedCount: Int?
    var error: String?
}

struct TSCreatePostureIntegrationRequest: Codable, Sendable {
    var provider: String
    var cloudId: String?
    var clientId: String
    var clientSecret: String
    var tenantId: String?
}

struct TSUpdatePostureIntegrationRequest: Codable, Sendable {
    var cloudId: String?
    var clientId: String?
    var clientSecret: String?
    var tenantId: String?
}

// MARK: - Log Streaming

enum TSLogStreamType: String, CaseIterable, Identifiable, Sendable {
    case configuration = "configuration"
    case network = "network"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .configuration: return "配置审计日志流"
        case .network: return "网络流量日志流"
        }
    }
}

struct TSLogStreamConfig: Codable, Equatable, Sendable {
    var logType: String?
    var destinationType: String
    var url: String?
    var user: String?
    var token: String?
    var s3Bucket: String?
    var s3Region: String?
    var s3AuthenticationType: String?
    var s3RoleArn: String?
    var s3ExternalId: String?
    var s3KeyPrefix: String?
    var gcsCredentials: String?
    var gcsBucket: String?
    var uploadPeriodMinutes: Int?
    var compressionFormat: String?

    init(
        logType: String? = nil,
        destinationType: String = "s3",
        url: String? = nil,
        user: String? = nil,
        token: String? = nil,
        s3Bucket: String? = nil,
        s3Region: String? = nil,
        s3AuthenticationType: String? = nil,
        s3RoleArn: String? = nil,
        s3ExternalId: String? = nil,
        s3KeyPrefix: String? = nil,
        gcsCredentials: String? = nil,
        gcsBucket: String? = nil,
        uploadPeriodMinutes: Int? = 5,
        compressionFormat: String? = "zstd"
    ) {
        self.logType = logType
        self.destinationType = destinationType
        self.url = url
        self.user = user
        self.token = token
        self.s3Bucket = s3Bucket
        self.s3Region = s3Region
        self.s3AuthenticationType = s3AuthenticationType
        self.s3RoleArn = s3RoleArn
        self.s3ExternalId = s3ExternalId
        self.s3KeyPrefix = s3KeyPrefix
        self.gcsCredentials = gcsCredentials
        self.gcsBucket = gcsBucket
        self.uploadPeriodMinutes = uploadPeriodMinutes
        self.compressionFormat = compressionFormat
    }

    static let destinations: [(id: String, label: String)] = [
        ("s3", "Amazon S3"),
        ("gcs", "Google Cloud Storage"),
        ("crowdstrike", "CrowdStrike"),
        ("splunk", "Splunk HEC"),
        ("datadog", "Datadog"),
        ("elastic", "Elastic"),
        ("panther", "Panther"),
        ("cribl", "Cribl"),
        ("axiom", "Axiom")
    ]

    static let compressionFormats: [String] = ["none", "gzip", "zstd"]
}

// MARK: - AWS External ID

struct TSAWSExternalIDResponse: Codable, Equatable, Sendable {
    var externalId: String
    var tailscaleAwsAccountId: String?
}

struct TSValidateAWSTrustPolicyRequest: Codable, Sendable {
    var roleArn: String
}

struct TSValidateAWSTrustPolicyResponse: Codable, Equatable, Sendable {
    var valid: Bool?
    var message: String?
}

// MARK: - DNS Unified Configuration

struct TSDNSConfigurationPreferences: Codable, Equatable, Sendable {
    var magicDNS: Bool?
    var overrideLocalDNS: Bool?

    init(magicDNS: Bool? = true, overrideLocalDNS: Bool? = false) {
        self.magicDNS = magicDNS
        self.overrideLocalDNS = overrideLocalDNS
    }
}

struct TSDNSConfiguration: Codable, Equatable, Sendable {
    var nameservers: [TSDNSNameserverEntry]?
    var splitDNS: [String: [TSDNSNameserverEntry]]?
    var searchPaths: [String]?
    var preferences: TSDNSConfigurationPreferences?

    init(
        nameservers: [TSDNSNameserverEntry]? = nil,
        splitDNS: [String: [TSDNSNameserverEntry]]? = nil,
        searchPaths: [String]? = nil,
        preferences: TSDNSConfigurationPreferences? = nil
    ) {
        self.nameservers = nameservers
        self.splitDNS = splitDNS
        self.searchPaths = searchPaths
        self.preferences = preferences
    }
}

struct TSDNSNameserverEntry: Codable, Equatable, Hashable, Sendable {
    var address: String
    var useWithExitNode: Bool?

    init(address: String, useWithExitNode: Bool? = false) {
        self.address = address
        self.useWithExitNode = useWithExitNode
    }
}

// MARK: - Keys Extended (OAuth Client / Federated Identity)

struct TSUpdateKeyRequest: Codable, Sendable {
    var description: String?
    var scopes: [String]?
    var tags: [String]?
}

struct TSCreateOAuthOrFederatedKeyRequest: Codable, Sendable {
    var keyType: String // "client" or "federated"
    var description: String?
    var scopes: [String]
    var tags: [String]?
    var issuer: String?
    var subject: String?
    var audience: String?
}

// MARK: - Organizations / API-only Tailnets

struct TSOrganizationsTailnetsResponse: Codable, Sendable {
    var tailnets: [TSManagedTailnet]
    var nextCursor: String?

    init(tailnets: [TSManagedTailnet] = [], nextCursor: String? = nil) {
        self.tailnets = tailnets
        self.nextCursor = nextCursor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tailnets = try c.decodeIfPresent([TSManagedTailnet].self, forKey: .tailnets) ?? []
        nextCursor = try c.decodeIfPresent(String.self, forKey: .nextCursor)
    }

    enum CodingKeys: String, CodingKey {
        case tailnets
        case nextCursor = "cursor"
    }
}

struct TSManagedTailnet: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var displayName: String?
    var dnsName: String?
    var orgName: String?
    var created: String?
    var alreadyExists: Bool?
    var isApiOnly: Bool?
    var oauthClient: TSCreatedTailnetOAuth?

    init(
        id: String,
        displayName: String? = nil,
        dnsName: String? = nil,
        orgName: String? = nil,
        created: String? = nil,
        isApiOnly: Bool? = true,
        oauthClient: TSCreatedTailnetOAuth? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.dnsName = dnsName
        self.orgName = orgName
        self.created = created
        self.isApiOnly = isApiOnly
        self.oauthClient = oauthClient
    }

    enum CodingKeys: String, CodingKey {
        case id, displayName, dnsName, orgName, isApiOnly, oauthClient, alreadyExists
        case created = "createdAt"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int.self, forKey: .id) {
            id = String(n)
        } else {
            throw TSAPIError.decodingError("Tailnet 缺少 ID")
        }
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        dnsName = try c.decodeIfPresent(String.self, forKey: .dnsName)
        orgName = try c.decodeIfPresent(String.self, forKey: .orgName)
        created = try c.decodeIfPresent(String.self, forKey: .created)
        alreadyExists = try c.decodeIfPresent(Bool.self, forKey: .alreadyExists)
        isApiOnly = try c.decodeIfPresent(Bool.self, forKey: .isApiOnly)
        oauthClient = try c.decodeIfPresent(TSCreatedTailnetOAuth.self, forKey: .oauthClient)
    }
}

struct TSCreatedTailnetOAuth: Codable, Hashable, Sendable {
    var id: String
    var secret: String?
}

struct TSCreateTailnetRequest: Codable, Sendable {
    var displayName: String
}

// MARK: - HuJSON App Connectors Helper

enum TSAppConnectorParser {
    /// Extracts `tailscale.com/app-connectors` entries from a HuJSON policy file (best-effort comment stripping).
    static func parse(from hujson: String) -> [TSAppConnector] {
        guard let data = stripHuJSON(hujson).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nodeAttrs = root["nodeAttrs"] as? [[String: Any]] else {
            return []
        }

        var result: [TSAppConnector] = []
        for entry in nodeAttrs {
            let target = (entry["target"] as? [String]) ?? ["*"]
            guard let appDict = entry["app"] as? [String: Any],
                  let items = appDict["tailscale.com/app-connectors"] as? [[String: Any]] else {
                continue
            }
            for item in items {
                let name = (item["name"] as? String) ?? "unnamed-app"
                let connectors = (item["connectors"] as? [String]) ?? []
                let domains = (item["domains"] as? [String]) ?? []
                let routes = (item["routes"] as? [String]) ?? []
                let preset = item["presetAppID"] as? String
                result.append(
                    TSAppConnector(
                        id: "\(name)|\(target.joined(separator: ","))",
                        name: name,
                        connectors: connectors,
                        domains: domains,
                        routes: routes,
                        presetAppID: preset,
                        target: target
                    )
                )
            }
        }
        return result
    }

    /// Replace only nodeAttrs. Keep unrelated policy text, sibling capabilities and unknown connector fields.
    static func applying(_ apps: [TSAppConnector], to hujson: String) throws -> String {
        let key = "tailscale.com/app-connectors"
        let invalid = TSAPIError.decodingError("无法安全合并 nodeAttrs，请使用 ACL 编辑器")
        let bytes = Array(hujson.utf8)
        let clean = normalized(bytes)
        guard let root = try JSONSerialization.jsonObject(with: Data(clean)) as? [String: Any],
              let nodes = (root["nodeAttrs"] ?? []) as? [[String: Any]] else { throw invalid }
        var remaining = apps
        var output: [[String: Any]] = []
        var seen = Set<String>()
        var originals: [String: [String: Any]] = [:]
        for var node in nodes {
            guard var capabilities = node["app"] as? [String: Any], let value = capabilities[key] else {
                output.append(node)
                continue
            }
            guard let items = value as? [[String: Any]], let target = node["target"] as? [String], !target.isEmpty else { throw invalid }
            var updated: [[String: Any]] = []
            for item in items {
                guard let name = item["name"] as? String else { throw invalid }
                let id = "\(name)|\(target.joined(separator: ","))"
                guard seen.insert(id).inserted else { throw invalid }
                for field in ["domains", "routes", "connectors"] where item[field] != nil {
                    guard item[field] is [String] else { throw invalid }
                }
                originals[id] = item
                if let index = remaining.firstIndex(where: { $0.id == id && $0.target == target }) {
                    updated.append(fields(remaining.remove(at: index), original: item))
                }
            }
            if updated.isEmpty { capabilities.removeValue(forKey: key) } else { capabilities[key] = updated }
            if capabilities.isEmpty { node.removeValue(forKey: "app") } else { node["app"] = capabilities }
            if node.keys.contains(where: { $0 != "target" }) { output.append(node) }
        }
        for app in remaining {
            guard !app.target.isEmpty else { throw invalid }
            output.append(["target": app.target, "app": [key: [fields(app, original: originals[app.id] ?? [:])]]])
        }
        let replacement = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        var result = bytes
        if root["nodeAttrs"] == nil {
            guard let open = clean.firstIndex(of: 123) else { throw invalid }
            let suffix = root.isEmpty ? "" : ","
            result.insert(contentsOf: Array("\"nodeAttrs\":".utf8) + Array(replacement) + Array(suffix.utf8), at: open + 1)
        } else {
            guard let range = nodeRange(clean) else { throw invalid }
            result.replaceSubrange(range, with: replacement)
        }
        return String(decoding: result, as: UTF8.self)
    }

    private static func fields(_ app: TSAppConnector, original: [String: Any]) -> [String: Any] {
        var item = original
        item["name"] = app.name
        item["connectors"] = app.connectors
        item["domains"] = app.domains.isEmpty ? nil : app.domains
        item["routes"] = app.routes.isEmpty ? nil : app.routes
        item["presetAppID"] = app.presetAppID
        return item
    }

    // ASCII syntax bytes are unambiguous in UTF-8. Masking comments preserves original offsets.
    private static func normalized(_ input: [UInt8]) -> [UInt8] {
        var data = input
        var i = 0, previous = 0
        while i < data.count {
            let byte = data[i]
            if byte == 34 {
                i += 1
                while i < data.count && data[i] != 34 { i += data[i] == 92 ? 2 : 1 }
                guard i < data.count else { return [] }
            } else if byte == 47 && i + 1 < data.count && (data[i + 1] == 47 || data[i + 1] == 42) {
                let start = i
                let line = data[i + 1] == 47
                i += 2
                if line {
                    while i < data.count && data[i] != 10 && data[i] != 13 { i += 1 }
                } else {
                    while i + 1 < data.count && !(data[i] == 42 && data[i + 1] == 47) { i += 1 }
                    guard i + 1 < data.count else { return [] }
                    i += 2
                }
                for j in start..<i { data[j] = 32 }
                continue
            } else if (byte == 93 || byte == 125) && data[previous] == 44 {
                data[previous] = 32
            }
            if byte > 32 { previous = i }
            i += 1
        }
        return data
    }

    private static func nodeRange(_ data: [UInt8]) -> Range<Int>? {
        var i = 0, depth = 0
        var start: Int?
        var range: Range<Int>?
        while i < data.count {
            switch data[i] {
            case 34:
                let key = i
                i += 1
                while i < data.count && data[i] != 34 { i += data[i] == 92 ? 2 : 1 }
                if depth == 1, i < data.count,
                   (try? JSONDecoder().decode(String.self, from: Data(data[key...i]))) == "nodeAttrs" {
                    var j = i + 1
                    while j < data.count && data[j] <= 32 { j += 1 }
                    if j < data.count && data[j] == 58 {
                        j += 1
                        while j < data.count && data[j] <= 32 { j += 1 }
                        guard range == nil, j < data.count, data[j] == 91 else { return nil }
                        start = j
                    }
                }
            case 91, 123: depth += 1
            case 93, 125:
                depth -= 1
                if depth == 1, let index = start {
                    range = index..<(i + 1)
                    start = nil
                }
            default: break
            }
            i += 1
        }
        return range
    }

    static func stripHuJSON(_ input: String) -> String {
        String(decoding: normalized(Array(input.utf8)), as: UTF8.self)
    }
}
