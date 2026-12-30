import Foundation

// MARK: - Date Parsing Helpers

enum TSDateParser {
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let standard = Date.ISO8601FormatStyle()
    private static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.unitsStyle = .short
        return formatter
    }()
    private static let short: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    static func parse(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        return try? (string.contains(".") ? fractional : standard).parse(string)
    }

    static func isoString(from date: Date) -> String { standard.format(date) }

    static func relativeString(from date: Date?) -> String {
        guard let date else { return "未知" }
        return relative.localizedString(for: date, relativeTo: Date())
    }

    static func shortDateTime(from date: Date?) -> String {
        guard let date else { return "-" }
        return short.string(from: date)
    }
}

// MARK: - Flexible JSON Value

enum JSONValue: Codable, Equatable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let number = try? container.decode(Double.self) {
            self = .number(number)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([JSONValue].self) {
            self = .array(array)
        } else if let object = try? container.decode([String: JSONValue].self) {
            self = .object(object)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .number(let n): try container.encode(n)
        case .bool(let b): try container.encode(b)
        case .object(let o): try container.encode(o)
        case .array(let a): try container.encode(a)
        case .null: try container.encodeNil()
        }
    }

    var displayString: String {
        switch self {
        case .string(let s): return s
        case .number(let n):
            if n.rounded() == n { return String(Int(n)) }
            return String(n)
        case .bool(let b): return b ? "true" : "false"
        case .array(let arr): return arr.map(\.displayString).joined(separator: ", ")
        case .object(let dict):
            let pairs = dict.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.displayString)" }
            return "{\(pairs.joined(separator: ", "))}"
        case .null: return "null"
        }
    }
}

// MARK: - Devices

struct TSDevicesResponse: Codable, Sendable {
    let devices: [TSDevice]
}

struct TSDevice: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var nodeId: String?
    var name: String
    var hostname: String
    var addresses: [String]
    var user: String?
    var os: String?
    var clientVersion: String?
    var updateAvailable: Bool?
    var authorized: Bool?
    var isExternal: Bool?
    var blocksIncomingConnections: Bool?
    var connectedToControl: Bool?
    var lastSeen: String?
    var created: String?
    var expires: String?
    var keyExpiryDisabled: Bool?
    var tags: [String]?
    var advertisedRoutes: [String]?
    var enabledRoutes: [String]?
    var machineKey: String?
    var nodeKey: String?
    var tailnetLockKey: String?
    var clientConnectivity: TSClientConnectivity?

    enum CodingKeys: String, CodingKey {
        case id, nodeId, name, hostname, addresses, user, os, clientVersion
        case updateAvailable, authorized, isExternal, blocksIncomingConnections
        case connectedToControl, lastSeen, created, expires, keyExpiryDisabled
        case tags, advertisedRoutes, enabledRoutes, machineKey, nodeKey
        case tailnetLockKey, clientConnectivity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        nodeId = try c.decodeIfPresent(String.self, forKey: .nodeId)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        hostname = try c.decodeIfPresent(String.self, forKey: .hostname) ?? ""
        addresses = try c.decodeIfPresent([String].self, forKey: .addresses) ?? []
        user = try c.decodeIfPresent(String.self, forKey: .user)
        os = try c.decodeIfPresent(String.self, forKey: .os)
        clientVersion = try c.decodeIfPresent(String.self, forKey: .clientVersion)
        updateAvailable = try c.decodeIfPresent(Bool.self, forKey: .updateAvailable)
        authorized = try c.decodeIfPresent(Bool.self, forKey: .authorized)
        isExternal = try c.decodeIfPresent(Bool.self, forKey: .isExternal)
        blocksIncomingConnections = try c.decodeIfPresent(Bool.self, forKey: .blocksIncomingConnections)
        connectedToControl = try c.decodeIfPresent(Bool.self, forKey: .connectedToControl)
        lastSeen = try c.decodeIfPresent(String.self, forKey: .lastSeen)
        created = try c.decodeIfPresent(String.self, forKey: .created)
        expires = try c.decodeIfPresent(String.self, forKey: .expires)
        keyExpiryDisabled = try c.decodeIfPresent(Bool.self, forKey: .keyExpiryDisabled)
        tags = try c.decodeIfPresent([String].self, forKey: .tags)
        advertisedRoutes = try c.decodeIfPresent([String].self, forKey: .advertisedRoutes)
        enabledRoutes = try c.decodeIfPresent([String].self, forKey: .enabledRoutes)
        machineKey = try c.decodeIfPresent(String.self, forKey: .machineKey)
        nodeKey = try c.decodeIfPresent(String.self, forKey: .nodeKey)
        tailnetLockKey = try c.decodeIfPresent(String.self, forKey: .tailnetLockKey)
        clientConnectivity = try c.decodeIfPresent(TSClientConnectivity.self, forKey: .clientConnectivity)
    }

    init(
        id: String,
        nodeId: String? = nil,
        name: String,
        hostname: String,
        addresses: [String],
        user: String? = nil,
        os: String? = nil,
        clientVersion: String? = nil,
        updateAvailable: Bool? = false,
        authorized: Bool? = true,
        isExternal: Bool? = false,
        blocksIncomingConnections: Bool? = false,
        connectedToControl: Bool? = false,
        lastSeen: String? = nil,
        created: String? = nil,
        expires: String? = nil,
        keyExpiryDisabled: Bool? = false,
        tags: [String]? = nil,
        advertisedRoutes: [String]? = nil,
        enabledRoutes: [String]? = nil,
        machineKey: String? = nil,
        nodeKey: String? = nil,
        tailnetLockKey: String? = nil,
        clientConnectivity: TSClientConnectivity? = nil
    ) {
        self.id = id
        self.nodeId = nodeId
        self.name = name
        self.hostname = hostname
        self.addresses = addresses
        self.user = user
        self.os = os
        self.clientVersion = clientVersion
        self.updateAvailable = updateAvailable
        self.authorized = authorized
        self.isExternal = isExternal
        self.blocksIncomingConnections = blocksIncomingConnections
        self.connectedToControl = connectedToControl
        self.lastSeen = lastSeen
        self.created = created
        self.expires = expires
        self.keyExpiryDisabled = keyExpiryDisabled
        self.tags = tags
        self.advertisedRoutes = advertisedRoutes
        self.enabledRoutes = enabledRoutes
        self.machineKey = machineKey
        self.nodeKey = nodeKey
        self.tailnetLockKey = tailnetLockKey
        self.clientConnectivity = clientConnectivity
    }

    var shortName: String {
        if let first = name.split(separator: ".").first, !first.isEmpty {
            return String(first)
        }
        return hostname.isEmpty ? id : hostname
    }

    var ipv4: String? {
        addresses.first { !$0.contains(":") }
    }

    var ipv6: String? {
        addresses.first { $0.contains(":") }
    }

    var isOnline: Bool {
        if let connectedToControl { return connectedToControl }
        guard let date = lastSeenDate else { return false }
        return Date().timeIntervalSince(date) < 300
    }

    var isAuthorized: Bool {
        authorized ?? true
    }

    var lastSeenDate: Date? {
        TSDateParser.parse(lastSeen)
    }

    var createdDate: Date? {
        TSDateParser.parse(created)
    }

    var expiresDate: Date? {
        TSDateParser.parse(expires)
    }

    var isKeyExpiringSoon: Bool {
        if keyExpiryDisabled == true { return false }
        guard let date = expiresDate else { return false }
        let interval = date.timeIntervalSinceNow
        return interval > 0 && interval < 14 * 86400
    }

    var isKeyExpired: Bool {
        if keyExpiryDisabled == true { return false }
        guard let date = expiresDate else { return false }
        return date.timeIntervalSinceNow <= 0
    }

    var allAdvertisedRoutes: [String] {
        advertisedRoutes ?? []
    }

    var allEnabledRoutes: [String] {
        enabledRoutes ?? []
    }

    var advertisesExitNode: Bool {
        let adv = Set(allAdvertisedRoutes)
        return adv.contains("0.0.0.0/0") || adv.contains("::/0")
    }

    var exitNodeEnabled: Bool {
        let en = Set(allEnabledRoutes)
        return en.contains("0.0.0.0/0") || en.contains("::/0")
    }

    var subnetAdvertisedRoutes: [String] {
        allAdvertisedRoutes.filter { $0 != "0.0.0.0/0" && $0 != "::/0" }
    }

    var pendingRoutes: [String] {
        let enabled = Set(allEnabledRoutes)
        return allAdvertisedRoutes.filter { !enabled.contains($0) }
    }

    var osSymbolName: String {
        switch (os ?? "").lowercased() {
        case "ios": return "iphone"
        case "ipados": return "ipad"
        case "macos", "darwin": return "laptopcomputer"
        case "linux": return "server.rack"
        case "windows": return "desktopcomputer"
        case "android": return "smartphone"
        case "tvos": return "appletv"
        case "freebsd", "openbsd": return "terminal"
        default: return "cpu"
        }
    }

    var osDisplayName: String {
        switch (os ?? "").lowercased() {
        case "ios": return "iOS"
        case "ipados": return "iPadOS"
        case "macos": return "macOS"
        case "linux": return "Linux"
        case "windows": return "Windows"
        case "android": return "Android"
        case "tvos": return "tvOS"
        default: return (os?.isEmpty == false ? os! : "未知")
        }
    }
}

struct TSClientConnectivity: Codable, Hashable, Sendable {
    var endpoints: [String]?
    var derp: String?
    var mappingVariesByDestIP: Bool?
    var latency: [String: TSDERPLatency]?
}

struct TSDERPLatency: Codable, Hashable, Sendable {
    var preferred: Bool?
    var latencyMs: Double?
}

struct TSDeviceRoutes: Codable, Equatable, Sendable {
    var advertisedRoutes: [String]
    var enabledRoutes: [String]

    enum CodingKeys: String, CodingKey {
        case advertisedRoutes, enabledRoutes
    }

    init(advertisedRoutes: [String] = [], enabledRoutes: [String] = []) {
        self.advertisedRoutes = advertisedRoutes
        self.enabledRoutes = enabledRoutes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        advertisedRoutes = try c.decodeIfPresent([String].self, forKey: .advertisedRoutes) ?? []
        enabledRoutes = try c.decodeIfPresent([String].self, forKey: .enabledRoutes) ?? []
    }
}

struct TSDeviceAttributesResponse: Codable, Equatable, Sendable {
    var attributes: [String: JSONValue]

    init(attributes: [String: JSONValue] = [:]) {
        self.attributes = attributes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        attributes = try c.decodeIfPresent([String: JSONValue].self, forKey: .attributes) ?? [:]
    }

    enum CodingKeys: String, CodingKey {
        case attributes
    }
}

struct TSDeviceAttributeRequest: Codable, Sendable {
    var value: JSONValue
    var expiry: String?
    var comment: String?
}

// MARK: - Device Invites

struct TSDeviceInvite: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var created: String?
    var tailnetId: Int?
    var deviceId: Int?
    var sharerId: Int?
    var email: String?
    var inviteUrl: String?
    var accepted: Bool?
    var acceptedBy: TSInviteAcceptedBy?
    var lastEmailSentAt: String?
    var multiUse: Bool?
    var allowExitNode: Bool?

    enum CodingKeys: String, CodingKey {
        case id, created, tailnetId, deviceId, sharerId, email, inviteUrl
        case accepted, acceptedBy, lastEmailSentAt, multiUse, allowExitNode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int.self, forKey: .id) {
            id = String(n)
        } else {
            throw TSAPIError.decodingError("邀请缺少 ID")
        }
        created = try c.decodeIfPresent(String.self, forKey: .created)
        tailnetId = try c.decodeIfPresent(Int.self, forKey: .tailnetId)
        deviceId = try c.decodeIfPresent(Int.self, forKey: .deviceId)
        sharerId = try c.decodeIfPresent(Int.self, forKey: .sharerId)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        inviteUrl = try c.decodeIfPresent(String.self, forKey: .inviteUrl)
        accepted = try c.decodeIfPresent(Bool.self, forKey: .accepted)
        acceptedBy = try c.decodeIfPresent(TSInviteAcceptedBy.self, forKey: .acceptedBy)
        lastEmailSentAt = try c.decodeIfPresent(String.self, forKey: .lastEmailSentAt)
        multiUse = try c.decodeIfPresent(Bool.self, forKey: .multiUse)
        allowExitNode = try c.decodeIfPresent(Bool.self, forKey: .allowExitNode)
    }

    init(
        id: String,
        created: String? = nil,
        email: String? = nil,
        inviteUrl: String? = nil,
        accepted: Bool? = false,
        multiUse: Bool? = false,
        allowExitNode: Bool? = false
    ) {
        self.id = id
        self.created = created
        self.email = email
        self.inviteUrl = inviteUrl
        self.accepted = accepted
        self.multiUse = multiUse
        self.allowExitNode = allowExitNode
    }
}

struct TSInviteAcceptedBy: Codable, Hashable, Sendable {
    var id: Int?
    var loginName: String?
    var profilePicUrl: String?
}

struct TSCreateDeviceInviteRequest: Codable, Sendable {
    var email: String?
    var multiUse: Bool
    var allowExitNode: Bool
}

// MARK: - DNS

struct TSDNSNameservers: Codable, Equatable, Sendable {
    var dns: [String]
}

struct TSDNSPreferences: Codable, Equatable, Sendable {
    var magicDNS: Bool
}

struct TSDNSSearchPaths: Codable, Equatable, Sendable {
    var searchPaths: [String]
}

struct TSDNSConfigurationSnapshot: Equatable, Sendable {
    var magicDNS: Bool
    var nameservers: [String]
    var searchPaths: [String]
    var splitDNS: [String: [String]]

    static let empty = TSDNSConfigurationSnapshot(
        magicDNS: true,
        nameservers: [],
        searchPaths: [],
        splitDNS: [:]
    )
}

// MARK: - ACL Policy

struct TSACLDocument: Equatable, Sendable {
    var content: String
    var etag: String?
}

struct TSACLValidateResult: Equatable, Sendable {
    var isValid: Bool
    var message: String
}

struct TSACLPreviewRule: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(src.joined(separator: ","))|\(dst.joined(separator: ","))" }
    var src: [String]
    var dst: [String]
    var proto: String?
    var action: String?

    enum CodingKeys: String, CodingKey {
        case src, dst, proto, action
    }
}

struct TSACLPreviewResponse: Codable, Sendable {
    var matches: [TSACLPreviewMatch]?
    var type: String?
    var previewFor: String?
}

struct TSACLPreviewMatch: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(users?.joined() ?? "")-\(ports?.joined() ?? "")-\(lineNumber ?? 0)" }
    var users: [String]?
    var ports: [String]?
    var via: [String]?
    var lineNumber: Int?
}

// MARK: - Auth & API Keys

struct TSKeysResponse: Codable, Sendable {
    var keys: [TSKey]
}

struct TSKey: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var key: String?
    var keyType: String?
    var description: String?
    var created: String?
    var expires: String?
    var revoked: String?
    var invalid: Bool?
    var userId: String?
    var capabilities: TSKeyCapabilities?

    enum CodingKeys: String, CodingKey {
        case id, key, keyType, description, created, expires, revoked, invalid, userId, capabilities
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        keyType = try c.decodeIfPresent(String.self, forKey: .keyType)
        key = try c.decodeIfPresent(String.self, forKey: .key)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        created = try c.decodeIfPresent(String.self, forKey: .created)
        expires = try c.decodeIfPresent(String.self, forKey: .expires)
        revoked = try c.decodeIfPresent(String.self, forKey: .revoked)
        invalid = try c.decodeIfPresent(Bool.self, forKey: .invalid)
        userId = try c.decodeIfPresent(String.self, forKey: .userId)
        capabilities = try c.decodeIfPresent(TSKeyCapabilities.self, forKey: .capabilities)
    }

    init(
        id: String,
        key: String? = nil,
        description: String? = nil,
        created: String? = nil,
        expires: String? = nil,
        revoked: String? = nil,
        invalid: Bool? = false,
        userId: String? = nil,
        capabilities: TSKeyCapabilities? = nil
    ) {
        self.id = id
        self.key = key
        self.description = description
        self.created = created
        self.expires = expires
        self.revoked = revoked
        self.invalid = invalid
        self.userId = userId
        self.capabilities = capabilities
    }

    var isAuthKey: Bool {
        keyType.map { $0 == "auth" } ?? (capabilities?.devices?.create != nil)
    }

    var keyTypeLabel: String {
        if isAuthKey { return "Auth Key" }
        if keyType == "federated" { return "Federated" }
        if keyType == "client" { return "OAuth" }
        if keyType == "api" { return "API Token" }
        if id.hasPrefix("k") && (description?.lowercased().contains("oauth") ?? false) {
            return "OAuth"
        }
        return "API / Trust"
    }

    var isExpiredOrRevoked: Bool {
        if revoked != nil { return true }
        if invalid == true { return true }
        if let date = TSDateParser.parse(expires), date.timeIntervalSinceNow <= 0 {
            return true
        }
        return false
    }

    var expiresDate: Date? { TSDateParser.parse(expires) }
    var createdDate: Date? { TSDateParser.parse(created) }
}

struct TSKeyCapabilities: Codable, Hashable, Sendable {
    var devices: TSKeyDeviceCapabilities?
}

struct TSKeyDeviceCapabilities: Codable, Hashable, Sendable {
    var create: TSKeyCreateDeviceCapabilities?
}

struct TSKeyCreateDeviceCapabilities: Codable, Hashable, Sendable {
    var reusable: Bool?
    var ephemeral: Bool?
    var preauthorized: Bool?
    var tags: [String]?
}

struct TSCreateKeyRequest: Codable, Sendable {
    var expirySeconds: Int
    var description: String?
    var capabilities: TSCreateKeyCapabilities
}

struct TSCreateKeyCapabilities: Codable, Sendable {
    var devices: TSCreateKeyDevices
}

struct TSCreateKeyDevices: Codable, Sendable {
    var create: TSCreateKeyDeviceCreate
}

struct TSCreateKeyDeviceCreate: Codable, Sendable {
    var reusable: Bool
    var ephemeral: Bool
    var preauthorized: Bool
    var tags: [String]?
}

// MARK: - Users & User Invites

struct TSUsersResponse: Codable, Sendable {
    var users: [TSUser]
}

struct TSUser: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var displayName: String?
    var loginName: String?
    var profilePicUrl: String?
    var tailnetId: String?
    var created: String?
    var type: String?
    var role: String?
    var status: String?
    var deviceCount: Int?
    var lastSeen: String?
    var currentlyConnected: Bool?

    enum CodingKeys: String, CodingKey {
        case id, displayName, loginName, profilePicUrl, tailnetId, created
        case type, role, status, deviceCount, lastSeen, currentlyConnected
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        loginName = try c.decodeIfPresent(String.self, forKey: .loginName)
        profilePicUrl = try c.decodeIfPresent(String.self, forKey: .profilePicUrl)
        tailnetId = try c.decodeIfPresent(String.self, forKey: .tailnetId)
        created = try c.decodeIfPresent(String.self, forKey: .created)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        role = try c.decodeIfPresent(String.self, forKey: .role)
        status = try c.decodeIfPresent(String.self, forKey: .status)
        deviceCount = try c.decodeIfPresent(Int.self, forKey: .deviceCount)
        lastSeen = try c.decodeIfPresent(String.self, forKey: .lastSeen)
        currentlyConnected = try c.decodeIfPresent(Bool.self, forKey: .currentlyConnected)
    }

    init(
        id: String,
        displayName: String? = nil,
        loginName: String? = nil,
        type: String? = "member",
        role: String? = "member",
        status: String? = "active",
        deviceCount: Int? = 0,
        lastSeen: String? = nil,
        currentlyConnected: Bool? = false
    ) {
        self.id = id
        self.displayName = displayName
        self.loginName = loginName
        self.type = type
        self.role = role
        self.status = status
        self.deviceCount = deviceCount
        self.lastSeen = lastSeen
        self.currentlyConnected = currentlyConnected
    }

    var effectiveName: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return loginName ?? id
    }

    var isNeedsApproval: Bool {
        let s = (status ?? "").lowercased()
        return s == "needs-approval" || s == "needsapproval"
    }

    var isSuspended: Bool {
        (status ?? "").lowercased() == "suspended"
    }

    static let availableRoles: [(id: String, label: String)] = [
        ("member", "成员 (member)"),
        ("admin", "管理员 (admin)"),
        ("it-admin", "IT 管理员 (it-admin)"),
        ("network-admin", "网络管理员 (network-admin)"),
        ("billing-admin", "账单管理员 (billing-admin)"),
        ("auditor", "审计员 (auditor)")
    ]
}

struct TSUserInvite: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var role: String?
    var tailnetId: Int?
    var inviterId: Int?
    var email: String?
    var lastEmailSentAt: String?
    var inviteUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, role, tailnetId, inviterId, email, lastEmailSentAt, inviteUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int.self, forKey: .id) {
            id = String(n)
        } else {
            throw TSAPIError.decodingError("邀请缺少 ID")
        }
        role = try c.decodeIfPresent(String.self, forKey: .role)
        tailnetId = try c.decodeIfPresent(Int.self, forKey: .tailnetId)
        inviterId = try c.decodeIfPresent(Int.self, forKey: .inviterId)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        lastEmailSentAt = try c.decodeIfPresent(String.self, forKey: .lastEmailSentAt)
        inviteUrl = try c.decodeIfPresent(String.self, forKey: .inviteUrl)
    }

    init(id: String, role: String? = "member", email: String? = nil, inviteUrl: String? = nil, lastEmailSentAt: String? = nil) {
        self.id = id
        self.role = role
        self.email = email
        self.inviteUrl = inviteUrl
        self.lastEmailSentAt = lastEmailSentAt
    }
}

struct TSCreateUserInviteRequest: Codable, Sendable {
    var email: String
    var role: String
}

// MARK: - Tailnet Settings

struct TSTailnetSettings: Codable, Equatable, Sendable {
    var devicesApprovalOn: Bool?
    var devicesAutoUpdatesOn: Bool?
    var devicesKeyDurationDays: Int?
    var usersApprovalOn: Bool?
    var usersRoleAllowedToJoinExternalTailnets: String?
    var networkFlowLoggingOn: Bool?
    var regionalRoutingOn: Bool?
    var routeSelection: String?
    var postureIdentityCollectionOn: Bool?
    var httpsEnabled: Bool?

    // PATCH only edited fields. routeSelection and the legacy regionalRoutingOn are mutually exclusive.
    func changes(from original: Self) -> Self {
        var changes = Self()
        if devicesApprovalOn != original.devicesApprovalOn { changes.devicesApprovalOn = devicesApprovalOn }
        if devicesAutoUpdatesOn != original.devicesAutoUpdatesOn { changes.devicesAutoUpdatesOn = devicesAutoUpdatesOn }
        if devicesKeyDurationDays != original.devicesKeyDurationDays { changes.devicesKeyDurationDays = devicesKeyDurationDays }
        if usersApprovalOn != original.usersApprovalOn { changes.usersApprovalOn = usersApprovalOn }
        if usersRoleAllowedToJoinExternalTailnets != original.usersRoleAllowedToJoinExternalTailnets { changes.usersRoleAllowedToJoinExternalTailnets = usersRoleAllowedToJoinExternalTailnets }
        if networkFlowLoggingOn != original.networkFlowLoggingOn { changes.networkFlowLoggingOn = networkFlowLoggingOn }
        if routeSelection != original.routeSelection { changes.routeSelection = routeSelection }
        if postureIdentityCollectionOn != original.postureIdentityCollectionOn { changes.postureIdentityCollectionOn = postureIdentityCollectionOn }
        if httpsEnabled != original.httpsEnabled { changes.httpsEnabled = httpsEnabled }
        return changes
    }

    static let externalJoinRoles: [(id: String, label: String)] = [
        ("none", "禁止任何人 (none)"),
        ("admin", "仅管理员 (admin)"),
        ("member", "所有成员 (member)")
    ]

    static let routeSelectionOptions: [(id: String, label: String)] = [
        ("active-passive-failover", "主备故障转移"),
        ("regional-routing", "区域路由"),
        ("regional-routing-failover", "区域内故障转移"),
        ("magicroute", "MagicRoute")
    ]
}

// MARK: - Webhooks

struct TSWebhooksResponse: Codable, Sendable {
    var webhooks: [TSWebhook]
}

struct TSWebhook: Codable, Identifiable, Hashable, Sendable {
    var id: String { endpointId }
    let endpointId: String
    var endpointUrl: String
    var providerType: String?
    var creatorLoginName: String?
    var created: String?
    var lastModified: String?
    var subscriptions: [String]
    var secret: String?

    enum CodingKeys: String, CodingKey {
        case endpointId, endpointUrl, providerType, creatorLoginName
        case created, lastModified, subscriptions, secret
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        endpointId = try c.decode(String.self, forKey: .endpointId)
        endpointUrl = try c.decodeIfPresent(String.self, forKey: .endpointUrl) ?? ""
        providerType = try c.decodeIfPresent(String.self, forKey: .providerType)
        creatorLoginName = try c.decodeIfPresent(String.self, forKey: .creatorLoginName)
        created = try c.decodeIfPresent(String.self, forKey: .created)
        lastModified = try c.decodeIfPresent(String.self, forKey: .lastModified)
        subscriptions = try c.decodeIfPresent([String].self, forKey: .subscriptions) ?? []
        secret = try c.decodeIfPresent(String.self, forKey: .secret)
    }

    init(
        endpointId: String,
        endpointUrl: String,
        providerType: String? = nil,
        creatorLoginName: String? = nil,
        created: String? = nil,
        subscriptions: [String],
        secret: String? = nil
    ) {
        self.endpointId = endpointId
        self.endpointUrl = endpointUrl
        self.providerType = providerType
        self.creatorLoginName = creatorLoginName
        self.created = created
        self.subscriptions = subscriptions
        self.secret = secret
    }

    static let providerTypes: [(id: String, label: String)] = [
        ("", "自定义 JSON"),
        ("slack", "Slack"),
        ("discord", "Discord"),
        ("mattermost", "Mattermost"),
        ("googlechat", "Google Chat")
    ]

    static let availableEvents: [(id: String, label: String)] = [
        ("nodeCreated", "新设备加入 (nodeCreated)"),
        ("nodeNeedsApproval", "设备待审批 (nodeNeedsApproval)"),
        ("nodeApproved", "设备已批准 (nodeApproved)"),
        ("nodeKeyExpiringInOneDay", "密钥 24h 后过期"),
        ("nodeKeyExpired", "设备密钥已过期"),
        ("nodeDeleted", "设备已删除 (nodeDeleted)"),
        ("nodeSigned", "设备已签名"),
        ("nodeNeedsSignature", "设备待签名"),
        ("userApproved", "成员已批准"),
        ("policyUpdate", "ACL 策略变更 (policyUpdate)"),
        ("userCreated", "新成员加入 (userCreated)"),
        ("userNeedsApproval", "成员待审批 (userNeedsApproval)"),
        ("userSuspended", "成员已停用 (userSuspended)"),
        ("userRestored", "成员已恢复 (userRestored)"),
        ("userDeleted", "成员已删除 (userDeleted)"),
        ("userRoleUpdated", "成员角色变更"),
        ("subnetIPForwardingNotEnabled", "子网未开启 IP 转发"),
        ("exitNodeIPForwardingNotEnabled", "出口节点未开启 IP 转发")
    ]
}

struct TSCreateWebhookRequest: Codable, Sendable {
    var endpointUrl: String
    var providerType: String?
    var subscriptions: [String]
}

struct TSUpdateWebhookRequest: Codable, Sendable {
    var subscriptions: [String]
}

// MARK: - Contacts

struct TSContacts: Codable, Equatable, Sendable {
    var account: TSContactEntry
    var support: TSContactEntry
    var security: TSContactEntry
}

struct TSContactEntry: Codable, Equatable, Sendable {
    var email: String
    var fallbackEmail: String?
    var needsVerification: Bool?
}

enum TSContactType: String, CaseIterable, Identifiable, Sendable {
    case account
    case support
    case security

    var id: String { rawValue }

    var title: String {
        switch self {
        case .account: return "账单与账户 (Account)"
        case .support: return "技术支持 (Support)"
        case .security: return "安全告警 (Security)"
        }
    }

    var description: String {
        switch self {
        case .account: return "接收账单、订阅和组织变更通知"
        case .support: return "成员联系管理员或工单支持邮箱"
        case .security: return "接收漏洞、安全与密钥告警邮件"
        }
    }
}

struct TSUpdateContactRequest: Codable, Sendable {
    var email: String
}

// MARK: - Audit & Network Logs

struct TSConfigLogsResponse: Codable, Sendable {
    var logs: [TSConfigLogEntry]
}

struct TSConfigLogEntry: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(eventTime ?? "")-\(action ?? "")-\(target?.id ?? "")-\(actor?.loginName ?? "")" }
    var eventTime: String?
    var origin: String?
    var action: String?
    var actor: TSLogActor?
    var target: TSLogTarget?
    var old: JSONValue?
    var new: JSONValue?

    var date: Date? { TSDateParser.parse(eventTime) }
}

struct TSLogActor: Codable, Hashable, Sendable {
    var id: String?
    var loginName: String?
    var type: String?
    var displayName: String?
}

struct TSLogTarget: Codable, Hashable, Sendable {
    var id: String?
    var name: String?
    var type: String?
    var property: String?
}

struct TSNetworkLogsResponse: Codable, Sendable {
    var logs: [TSNetworkLogEntry]
}

struct TSNetworkLogEntry: Codable, Identifiable, Hashable, Sendable {
    var id: String { "\(logged ?? "")-\(nodeId ?? "")-\(start ?? "")-\(end ?? "")" }
    var logged: String?
    var nodeId: String?
    var start: String?
    var end: String?
    var virtualTraffic: [TSTrafficFlow]?
    var subnetTraffic: [TSTrafficFlow]?
    var exitTraffic: [TSTrafficFlow]?
    var physicalTraffic: [TSTrafficFlow]?

    var date: Date? { TSDateParser.parse(logged ?? start) }
    var totalFlows: Int {
        (virtualTraffic?.count ?? 0) + (subnetTraffic?.count ?? 0) +
        (exitTraffic?.count ?? 0) + (physicalTraffic?.count ?? 0)
    }
}

struct TSTrafficFlow: Codable, Hashable, Sendable {
    var proto: String?
    var src: String?
    var dst: String?
    var txPkts: Int?
    var rxPkts: Int?
    var txBytes: Int?
    var rxBytes: Int?
}

// MARK: - API Error

struct TSAPIErrorPayload: Codable, Sendable {
    var message: String
}

enum TSAPIError: LocalizedError, Sendable {
    case invalidURL
    case unauthorized(String)
    case forbidden(String)
    case notFound(String)
    case conflict(String) // e.g., 412 ETag mismatch on ACL
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case networkError(String)
    case keychain
    case missingCredentials

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "API 地址格式无效"
        case .unauthorized(let msg):
            return "认证失败 (401)：\(msg.isEmpty ? "请检查 API Key 或 OAuth 凭据" : msg)"
        case .forbidden(let msg):
            return "权限不足 (403)：\(msg.isEmpty ? "请检查 OAuth Scope 或密钥权限" : msg)"
        case .notFound(let msg):
            return "未找到资源 (404)：\(msg)"
        case .conflict(let msg):
            return "版本冲突 (412)：\(msg.isEmpty ? "远程 ACL 已被其他地方修改，请刷新后重试" : msg)"
        case .httpError(let code, let msg):
            return "请求失败 (\(code))：\(msg)"
        case .decodingError(let msg):
            return "响应解析失败：\(msg)"
        case .networkError(let msg):
            return "网络错误：\(msg)"
        case .keychain: return "Keychain 写入失败，未切换 Profile"
        case .missingCredentials:
            return "凭据缺失或与当前地址不匹配，请重新输入"
        }
    }
}
