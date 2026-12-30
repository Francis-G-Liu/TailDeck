import Foundation

enum MockData {
    static let now = Date()

    static func iso(_ offsetSeconds: TimeInterval) -> String {
        TSDateParser.isoString(from: now.addingTimeInterval(offsetSeconds))
    }

    static let sampleDevices: [TSDevice] = [
        TSDevice(
            id: "dev-1001",
            nodeId: "nHomelabRouter01",
            name: "pve-router.demo.ts.net",
            hostname: "pve-router",
            addresses: ["100.64.0.10", "fd7a:115c:a1e0::10"],
            user: "admin@demo.example",
            os: "linux",
            clientVersion: "1.82.0",
            updateAvailable: false,
            authorized: true,
            connectedToControl: true,
            lastSeen: iso(-30),
            created: iso(-86400 * 120),
            expires: iso(86400 * 365),
            keyExpiryDisabled: true,
            tags: ["tag:router", "tag:app-connector"],
            advertisedRoutes: ["192.168.10.0/24", "10.0.0.0/16", "0.0.0.0/0", "::/0"],
            enabledRoutes: ["192.168.10.0/24", "0.0.0.0/0", "::/0"],
            tailnetLockKey: "nlpub:9f28b1c4e60a...81fe",
            clientConnectivity: TSClientConnectivity(
                endpoints: ["203.0.113.18:41641", "192.168.10.2:41641"],
                derp: "hkg",
                mappingVariesByDestIP: false,
                latency: [
                    "hkg": TSDERPLatency(preferred: true, latencyMs: 18.4),
                    "tok": TSDERPLatency(preferred: false, latencyMs: 52.1),
                    "sin": TSDERPLatency(preferred: false, latencyMs: 41.7)
                ]
            )
        ),
        TSDevice(
            id: "dev-1002",
            nodeId: "nMacBookProM4",
            name: "francis-mbp.demo.ts.net",
            hostname: "francis-mbp",
            addresses: ["100.64.0.21", "fd7a:115c:a1e0::21"],
            user: "francis@demo.example",
            os: "macos",
            clientVersion: "1.80.3",
            updateAvailable: true,
            authorized: true,
            connectedToControl: true,
            lastSeen: iso(-10),
            created: iso(-86400 * 65),
            expires: iso(86400 * 7),
            keyExpiryDisabled: false,
            tags: nil,
            advertisedRoutes: [],
            enabledRoutes: [],
            clientConnectivity: TSClientConnectivity(derp: "hkg", latency: ["hkg": TSDERPLatency(preferred: true, latencyMs: 22.8)])
        ),
        TSDevice(
            id: "dev-1003",
            nodeId: "nTokyoExit02",
            name: "tyo-edge-02.demo.ts.net",
            hostname: "tyo-edge-02",
            addresses: ["100.64.0.35", "fd7a:115c:a1e0::35"],
            user: "tagged-devices",
            os: "linux",
            clientVersion: "1.82.0",
            updateAvailable: false,
            authorized: true,
            connectedToControl: true,
            lastSeen: iso(-5),
            created: iso(-86400 * 40),
            expires: iso(86400 * 140),
            keyExpiryDisabled: true,
            tags: ["tag:exit", "tag:svc-host"],
            advertisedRoutes: ["0.0.0.0/0", "::/0", "172.16.8.0/24"],
            enabledRoutes: ["0.0.0.0/0", "::/0"],
            clientConnectivity: TSClientConnectivity(derp: "tok", latency: ["tok": TSDERPLatency(preferred: true, latencyMs: 8.2)])
        ),
        TSDevice(
            id: "dev-1004",
            nodeId: "nNewNASBox",
            name: "synology-nas.demo.ts.net",
            hostname: "synology-nas",
            addresses: ["100.64.0.50", "fd7a:115c:a1e0::50"],
            user: "ops@demo.example",
            os: "linux",
            clientVersion: "1.78.1",
            updateAvailable: true,
            authorized: false,
            connectedToControl: true,
            lastSeen: iso(-120),
            created: iso(-3600 * 2),
            expires: iso(86400 * 179),
            keyExpiryDisabled: false,
            tags: ["tag:storage"],
            advertisedRoutes: ["192.168.50.0/24"],
            enabledRoutes: []
        ),
        TSDevice(
            id: "dev-1005",
            nodeId: "niPhone16Pro",
            name: "iphone-16-pro.demo.ts.net",
            hostname: "iphone-16-pro",
            addresses: ["100.64.0.61", "fd7a:115c:a1e0::61"],
            user: "francis@demo.example",
            os: "ios",
            clientVersion: "1.82.0",
            updateAvailable: false,
            authorized: true,
            connectedToControl: false,
            lastSeen: iso(-3600 * 5),
            created: iso(-86400 * 210),
            expires: iso(86400 * 88),
            keyExpiryDisabled: false
        ),
        TSDevice(
            id: "dev-1006",
            nodeId: "nOfficeWinPC",
            name: "office-workstation.demo.ts.net",
            hostname: "office-workstation",
            addresses: ["100.64.0.77"],
            user: "alice@demo.example",
            os: "windows",
            clientVersion: "1.76.0",
            updateAvailable: true,
            authorized: true,
            connectedToControl: false,
            lastSeen: iso(-86400 * 2),
            created: iso(-86400 * 90),
            expires: iso(-86400 * 3),
            keyExpiryDisabled: false
        )
    ]

    static let sampleServices: [TSService] = [
        TSService(
            name: "svc:prod-api",
            displayName: "生产环境 API 网关",
            addrs: ["100.64.100.1", "fd7a:115c:a1e0:ab12::1"],
            comment: "统一对外暴露的内部 REST / gRPC 入口",
            annotations: ["env": "prod", "owner": "platform"],
            ports: ["tcp:443", "tcp:8443"],
            tags: ["tag:svc-host"],
            serviceType: "http"
        ),
        TSService(
            name: "svc:home-media",
            displayName: "Jellyfin 家庭媒体中心",
            addrs: ["100.64.100.2", "fd7a:115c:a1e0:ab12::2"],
            comment: "自动在多台节点间切换",
            annotations: ["tier": "homelab"],
            ports: ["tcp:8096"],
            tags: ["tag:router"],
            serviceType: "http"
        )
    ]

    static let sampleServiceHosts: [String: [TSServiceHostDevice]] = [
        "svc:prod-api": [
            TSServiceHostDevice(nodeId: "nTokyoExit02", name: "tyo-edge-02.demo.ts.net", addresses: ["100.64.0.35"], approved: true, status: "online"),
            TSServiceHostDevice(nodeId: "nHomelabRouter01", name: "pve-router.demo.ts.net", addresses: ["100.64.0.10"], approved: false, status: "pending")
        ],
        "svc:home-media": [
            TSServiceHostDevice(nodeId: "nHomelabRouter01", name: "pve-router.demo.ts.net", addresses: ["100.64.0.10"], approved: true, status: "online")
        ]
    ]

    static let sampleACL: String = """
{
  // TailDeck 示例 ACL 策略（HuJSON）
  "tagOwners": {
    "tag:router": ["autogroup:admin"],
    "tag:exit": ["autogroup:admin"],
    "tag:app-connector": ["autogroup:admin"],
    "tag:svc-host": ["autogroup:admin"],
    "tag:storage": ["autogroup:admin"]
  },
  "nodeAttrs": [
    {
      "target": ["*"],
      "app": {
        "tailscale.com/app-connectors": [
          {
            "name": "github-corp",
            "connectors": ["tag:app-connector"],
            "domains": ["github.com", "*.githubusercontent.com"],
            "presetAppID": "github"
          },
          {
            "name": "internal-saas",
            "connectors": ["tag:app-connector"],
            "domains": ["erp.internal.example", "*.bi.example"],
            "routes": ["10.20.0.0/16"]
          }
        ]
      }
    }
  ],
  "grants": [
    {
      "src": ["autogroup:member"],
      "dst": ["*"],
      "ip": ["*"]
    },
    {
      "src": ["autogroup:member"],
      "dst": ["svc:prod-api"],
      "ip": ["tcp:443"]
    }
  ],
  "ssh": [
    {
      "action": "check",
      "src": ["autogroup:member"],
      "dst": ["autogroup:self"],
      "users": ["autogroup:nonroot", "root"]
    }
  ]
}
"""

    static let sampleDNSConfig = TSDNSConfiguration(
        nameservers: [
            TSDNSNameserverEntry(address: "1.1.1.1", useWithExitNode: true),
            TSDNSNameserverEntry(address: "223.5.5.5", useWithExitNode: false)
        ],
        splitDNS: [
            "corp.internal": [TSDNSNameserverEntry(address: "192.168.10.53", useWithExitNode: false)],
            "home.arpa": [TSDNSNameserverEntry(address: "192.168.10.1", useWithExitNode: false)]
        ],
        searchPaths: ["demo.ts.net", "corp.internal"],
        preferences: TSDNSConfigurationPreferences(magicDNS: true, overrideLocalDNS: false)
    )

    static let sampleKeys: [TSKey] = [
        TSKey(
            id: "kAuth001CNTRL",
            description: "K8s 节点自动注册（可复用）",
            created: iso(-86400 * 14),
            expires: iso(86400 * 76),
            userId: "u-1001",
            capabilities: TSKeyCapabilities(
                devices: TSKeyDeviceCapabilities(
                    create: TSKeyCreateDeviceCapabilities(reusable: true, ephemeral: true, preauthorized: true, tags: ["tag:svc-host"])
                )
            )
        ),
        TSKey(
            id: "kAuth002CNTRL",
            description: "临时测试机一次性 Key",
            created: iso(-86400 * 2),
            expires: iso(86400 * 5),
            userId: "u-1001",
            capabilities: TSKeyCapabilities(
                devices: TSKeyDeviceCapabilities(
                    create: TSKeyCreateDeviceCapabilities(reusable: false, ephemeral: false, preauthorized: false, tags: nil)
                )
            )
        ),
        TSKey(
            id: "kOAuth009CNTRL",
            description: "OAuth Client - TailDeck iOS 控制台",
            created: iso(-86400 * 60),
            expires: nil,
            userId: "u-1001",
            capabilities: nil
        ),
        TSKey(
            id: "kFed012CNTRL",
            description: "GitHub Actions 联邦身份 (CI/CD)",
            created: iso(-86400 * 20),
            expires: nil,
            userId: "u-1001",
            capabilities: nil
        )
    ]

    static let sampleUsers: [TSUser] = [
        TSUser(id: "u-1001", displayName: "Francis Liu", loginName: "francis@demo.example", type: "member", role: "admin", status: "active", deviceCount: 3, lastSeen: iso(-10), currentlyConnected: true),
        TSUser(id: "u-1002", displayName: "Alice Wang", loginName: "alice@demo.example", type: "member", role: "network-admin", status: "active", deviceCount: 1, lastSeen: iso(-86400 * 2), currentlyConnected: false),
        TSUser(id: "u-1003", displayName: "Bob Chen", loginName: "bob@demo.example", type: "member", role: "member", status: "needs-approval", deviceCount: 0, lastSeen: iso(-1800), currentlyConnected: false),
        TSUser(id: "u-1004", displayName: "Contractor Guest", loginName: "guest@vendor.example", type: "shared", role: "auditor", status: "suspended", deviceCount: 1, lastSeen: iso(-86400 * 15), currentlyConnected: false)
    ]

    static let sampleUserInvites: [TSUserInvite] = [
        TSUserInvite(id: "ui-901", role: "member", email: "newdev@demo.example", inviteUrl: "https://login.tailscale.com/uinv/demo901", lastEmailSentAt: iso(-3600 * 6))
    ]

    static let sampleDeviceInvites: [String: [TSDeviceInvite]] = [
        "dev-1001": [
            TSDeviceInvite(id: "di-301", created: iso(-86400 * 3), email: "friend@example.com", inviteUrl: "https://login.tailscale.com/admin/invite/demo301", accepted: false, multiUse: false, allowExitNode: true)
        ]
    ]

    static let samplePostureIntegrations: [TSPostureIntegration] = [
        TSPostureIntegration(
            id: "pi-101",
            provider: "falcon",
            cloudId: "falcon.demo.example",
            clientId: "tailscale-sync",
            configUpdated: iso(-86400 * 5),
            status: TSPostureIntegrationStatus(lastSynced: iso(-300), providerStatus: "active", matchedCount: 4, possibleMatchedCount: 1)
        )
    ]

    static let sampleWebhooks: [TSWebhook] = [
        TSWebhook(
            endpointId: "wh-201",
            endpointUrl: "https://hooks.slack.com/services/T00/B00/DEMO",
            providerType: "slack",
            creatorLoginName: "francis@demo.example",
            created: iso(-86400 * 30),
            subscriptions: ["nodeNeedsApproval", "nodeKeyExpiringInOneDay", "policyUpdate"],
            secret: "tskey-webhook-demo-secret-xxxx"
        )
    ]

    static let sampleSettings = TSTailnetSettings(
        devicesApprovalOn: true,
        devicesAutoUpdatesOn: true,
        devicesKeyDurationDays: 180,
        usersApprovalOn: true,
        usersRoleAllowedToJoinExternalTailnets: "admin",
        networkFlowLoggingOn: true,
        regionalRoutingOn: true,
        routeSelection: "regional-routing",
        postureIdentityCollectionOn: true,
        httpsEnabled: true
    )

    static let sampleContacts = TSContacts(
        account: TSContactEntry(email: "billing@demo.example", needsVerification: false),
        support: TSContactEntry(email: "ops@demo.example", needsVerification: false),
        security: TSContactEntry(email: "security@demo.example", needsVerification: true)
    )

    static let sampleConfigLogs: [TSConfigLogEntry] = [
        TSConfigLogEntry(
            eventTime: iso(-600),
            origin: "API",
            action: "UPDATE",
            actor: TSLogActor(loginName: "francis@demo.example", type: "user", displayName: "Francis Liu"),
            target: TSLogTarget(id: "dev-1003", name: "tyo-edge-02.demo.ts.net", type: "NODE", property: "routes"),
            old: .array([.string("0.0.0.0/0")]),
            new: .array([.string("0.0.0.0/0"), .string("::/0")])
        ),
        TSConfigLogEntry(
            eventTime: iso(-7200),
            origin: "ADMIN_UI",
            action: "CREATE",
            actor: TSLogActor(loginName: "alice@demo.example", type: "user", displayName: "Alice Wang"),
            target: TSLogTarget(id: "kAuth002CNTRL", name: "临时测试机一次性 Key", type: "KEY", property: "auth_key"),
            old: nil,
            new: .string("reusable=false, ephemeral=false")
        ),
        TSConfigLogEntry(
            eventTime: iso(-86400),
            origin: "API",
            action: "UPDATE",
            actor: TSLogActor(loginName: "francis@demo.example", type: "user", displayName: "Francis Liu"),
            target: TSLogTarget(id: "acl", name: "policy.hujson", type: "ACL", property: "policy"),
            old: nil,
            new: .string("updated grants for svc:prod-api")
        )
    ]

    static let sampleNetworkLogs: [TSNetworkLogEntry] = [
        TSNetworkLogEntry(
            logged: iso(-180),
            nodeId: "nMacBookProM4",
            start: iso(-240),
            end: iso(-180),
            virtualTraffic: [
                TSTrafficFlow(proto: "TCP", src: "100.64.0.21:54321", dst: "100.64.100.1:443", txPkts: 142, rxPkts: 198, txBytes: 18420, rxBytes: 245800)
            ],
            subnetTraffic: [
                TSTrafficFlow(proto: "TCP", src: "100.64.0.21:55120", dst: "192.168.10.50:22", txPkts: 88, rxPkts: 76, txBytes: 9120, rxBytes: 14200)
            ]
        )
    ]

    static let sampleManagedTailnets: [TSManagedTailnet] = [
        TSManagedTailnet(id: "T-demo-prod", displayName: "Prod API Fleet", dnsName: "tail-a1b2c3.ts.net", orgName: "demo.example", created: iso(-86400 * 45), isApiOnly: true),
        TSManagedTailnet(id: "T-demo-ci", displayName: "CI Ephemeral Grid", dnsName: "tail-d4e5f6.ts.net", orgName: "demo.example", created: iso(-86400 * 12), isApiOnly: true)
    ]
}
