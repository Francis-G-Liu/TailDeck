import Foundation

actor MockTailscaleClient: TailscaleAPIProtocol {
    private var devices: [TSDevice] = MockData.sampleDevices
    private var services: [TSService] = MockData.sampleServices
    private var serviceHosts: [String: [TSServiceHostDevice]] = MockData.sampleServiceHosts
    private var aclContent: String = MockData.sampleACL
    private var aclVersion: Int = 1
    private var dnsConfig: TSDNSConfiguration = MockData.sampleDNSConfig
    private var keys: [TSKey] = MockData.sampleKeys
    private var users: [TSUser] = MockData.sampleUsers
    private var userInvites: [TSUserInvite] = MockData.sampleUserInvites
    private var deviceInvites: [String: [TSDeviceInvite]] = MockData.sampleDeviceInvites
    private var postureIntegrations: [TSPostureIntegration] = MockData.samplePostureIntegrations
    private var deviceAttributes: [String: [String: JSONValue]] = [
        "dev-1001": ["custom:env": .string("production"), "custom:rack": .number(4), "node:os": .string("linux")],
        "dev-1002": ["custom:compliant": .bool(true), "node:os": .string("macos")]
    ]
    private var webhooks: [TSWebhook] = MockData.sampleWebhooks
    private var settings: TSTailnetSettings = MockData.sampleSettings
    private var contacts: TSContacts = MockData.sampleContacts
    private var configLogs: [TSConfigLogEntry] = MockData.sampleConfigLogs
    private var networkLogs: [TSNetworkLogEntry] = MockData.sampleNetworkLogs
    private var logStreams: [TSLogStreamType: TSLogStreamConfig] = [
        .configuration: TSLogStreamConfig(
            logType: "configuration",
            destinationType: "s3",
            s3Bucket: "demo-tailscale-audit-logs",
            s3Region: "ap-northeast-1",
            uploadPeriodMinutes: 5,
            compressionFormat: "zstd"
        )
    ]
    private var managedTailnets: [TSManagedTailnet] = MockData.sampleManagedTailnets

    private func latency() async {
        try? await Task.sleep(for: .milliseconds(160))
    }

    private func appendLog(action: String, targetName: String, targetType: String, property: String, detail: String? = nil) {
        configLogs.insert(
            TSConfigLogEntry(
                eventTime: TSDateParser.isoString(from: Date()),
                origin: "TAILDECK_DEMO",
                action: action,
                actor: TSLogActor(loginName: "francis@demo.example", type: "user", displayName: "Francis Liu"),
                target: TSLogTarget(id: UUID().uuidString, name: targetName, type: targetType, property: property),
                old: nil,
                new: detail.map { .string($0) }
            ),
            at: 0
        )
    }

    // 1. Devices
    func listDevices() async throws -> [TSDevice] { await latency(); return devices }
    func getDevice(id: String) async throws -> TSDevice {
        await latency()
        guard let d = devices.first(where: { $0.id == id }) else { throw TSAPIError.notFound("设备不存在") }
        return d
    }
    func deleteDevice(id: String) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            let name = devices[idx].name
            devices.remove(at: idx)
            appendLog(action: "DELETE", targetName: name, targetType: "NODE", property: "device")
        }
    }
    func setDeviceAuthorized(id: String, authorized: Bool) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            devices[idx].authorized = authorized
            appendLog(action: "UPDATE", targetName: devices[idx].name, targetType: "NODE", property: "authorized", detail: "\(authorized)")
        }
    }
    func renameDevice(id: String, name: String) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            let clean = name.contains(".") ? name : "\(name).demo.ts.net"
            devices[idx].name = clean
            appendLog(action: "UPDATE", targetName: clean, targetType: "NODE", property: "name")
        }
    }
    func setDeviceIPv4(id: String, ipv4: String) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            let ipv6 = devices[idx].addresses.filter { $0.contains(":") }
            devices[idx].addresses = [ipv4] + ipv6
            appendLog(action: "UPDATE", targetName: devices[idx].name, targetType: "NODE", property: "ip", detail: ipv4)
        }
    }
    func setDeviceTags(id: String, tags: [String]) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            devices[idx].tags = tags
            appendLog(action: "UPDATE", targetName: devices[idx].name, targetType: "NODE", property: "tags", detail: tags.joined(separator: ", "))
        }
    }
    func setDeviceKeyExpiryDisabled(id: String, disabled: Bool) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            devices[idx].keyExpiryDisabled = disabled
            appendLog(action: "UPDATE", targetName: devices[idx].name, targetType: "NODE", property: "keyExpiryDisabled", detail: "\(disabled)")
        }
    }
    func expireDeviceKey(id: String) async throws {
        await latency()
        if let idx = devices.firstIndex(where: { $0.id == id }) {
            devices[idx].expires = TSDateParser.isoString(from: Date().addingTimeInterval(-60))
            devices[idx].keyExpiryDisabled = false
            appendLog(action: "EXPIRE", targetName: devices[idx].name, targetType: "NODE", property: "key")
        }
    }

    // 2. Routes
    func getDeviceRoutes(id: String) async throws -> TSDeviceRoutes {
        await latency()
        guard let d = devices.first(where: { $0.id == id }) else { return TSDeviceRoutes() }
        return TSDeviceRoutes(advertisedRoutes: d.allAdvertisedRoutes, enabledRoutes: d.allEnabledRoutes)
    }
    func setDeviceRoutes(id: String, routes: [String]) async throws -> TSDeviceRoutes {
        await latency()
        guard let idx = devices.firstIndex(where: { $0.id == id }) else { throw TSAPIError.notFound("设备不存在") }
        devices[idx].enabledRoutes = routes
        appendLog(action: "UPDATE", targetName: devices[idx].name, targetType: "NODE", property: "routes", detail: routes.joined(separator: ", "))
        return TSDeviceRoutes(advertisedRoutes: devices[idx].allAdvertisedRoutes, enabledRoutes: routes)
    }

    // 3. Services
    func listServices() async throws -> [TSService] { await latency(); return services }
    func getService(name: String) async throws -> TSService {
        await latency()
        guard let s = services.first(where: { $0.name == name }) else { throw TSAPIError.notFound("服务不存在") }
        return s
    }
    func upsertService(_ service: TSService) async throws -> TSService {
        await latency()
        var copy = service
        if copy.addrs == nil || copy.addrs?.isEmpty == true {
            copy.addrs = ["100.64.100.\(Int.random(in: 10...200))"]
        }
        if let idx = services.firstIndex(where: { $0.name == copy.name }) {
            services[idx] = copy
        } else {
            services.append(copy)
            serviceHosts[copy.name] = []
        }
        appendLog(action: "UPSERT", targetName: copy.name, targetType: "SERVICE", property: "vip")
        return copy
    }
    func deleteService(name: String) async throws {
        await latency()
        services.removeAll { $0.name == name }
        serviceHosts.removeValue(forKey: name)
        appendLog(action: "DELETE", targetName: name, targetType: "SERVICE", property: "vip")
    }
    func listServiceDevices(name: String) async throws -> [TSServiceHostDevice] {
        await latency()
        return serviceHosts[name] ?? []
    }
    func getServiceDeviceApproval(serviceName: String, nodeId: String) async throws -> Bool {
        await latency()
        return serviceHosts[serviceName]?.first(where: { $0.nodeId == nodeId })?.approved ?? false
    }
    func setServiceDeviceApproval(serviceName: String, nodeId: String, approved: Bool) async throws -> Bool {
        await latency()
        if let idx = serviceHosts[serviceName]?.firstIndex(where: { $0.nodeId == nodeId }) {
            serviceHosts[serviceName]?[idx].approved = approved
            serviceHosts[serviceName]?[idx].status = approved ? "online" : "pending"
        }
        appendLog(action: "UPDATE", targetName: "\(serviceName)/\(nodeId)", targetType: "SERVICE", property: "approved", detail: "\(approved)")
        return approved
    }

    // 5. Posture
    func getDeviceAttributes(id: String) async throws -> [String: JSONValue] {
        await latency()
        return deviceAttributes[id] ?? [:]
    }
    func setDeviceAttribute(id: String, key: String, request: TSDeviceAttributeRequest) async throws {
        await latency()
        var attrs = deviceAttributes[id] ?? [:]
        attrs[key] = request.value
        deviceAttributes[id] = attrs
        appendLog(action: "UPDATE", targetName: id, targetType: "NODE_ATTR", property: key, detail: request.value.displayString)
    }
    func deleteDeviceAttribute(id: String, key: String) async throws {
        await latency()
        deviceAttributes[id]?.removeValue(forKey: key)
    }
    func listPostureIntegrations() async throws -> [TSPostureIntegration] { await latency(); return postureIntegrations }
    func createPostureIntegration(_ request: TSCreatePostureIntegrationRequest) async throws -> TSPostureIntegration {
        await latency()
        let item = TSPostureIntegration(
            id: "pi-\(Int.random(in: 200...999))",
            provider: request.provider,
            cloudId: request.cloudId,
            clientId: request.clientId,
            tenantId: request.tenantId,
            configUpdated: TSDateParser.isoString(from: Date()),
            status: TSPostureIntegrationStatus(lastSynced: TSDateParser.isoString(from: Date()), providerStatus: "active", matchedCount: 2)
        )
        postureIntegrations.append(item)
        return item
    }
    func updatePostureIntegration(id: String, _ request: TSUpdatePostureIntegrationRequest) async throws -> TSPostureIntegration {
        await latency()
        guard let idx = postureIntegrations.firstIndex(where: { $0.id == id }) else { throw TSAPIError.notFound("集成不存在") }
        if let cid = request.cloudId { postureIntegrations[idx].cloudId = cid }
        if let cl = request.clientId { postureIntegrations[idx].clientId = cl }
        if let t = request.tenantId { postureIntegrations[idx].tenantId = t }
        postureIntegrations[idx].configUpdated = TSDateParser.isoString(from: Date())
        return postureIntegrations[idx]
    }
    func deletePostureIntegration(id: String) async throws {
        await latency()
        postureIntegrations.removeAll { $0.id == id }
    }

    // 6. Device Invites
    func listDeviceInvites(deviceId: String) async throws -> [TSDeviceInvite] {
        await latency()
        return deviceInvites[deviceId] ?? []
    }
    func createDeviceInvite(deviceId: String, _ request: TSCreateDeviceInviteRequest) async throws -> TSDeviceInvite {
        await latency()
        let invite = TSDeviceInvite(
            id: "di-\(Int.random(in: 400...999))",
            created: TSDateParser.isoString(from: Date()),
            email: request.email,
            inviteUrl: "https://login.tailscale.com/admin/invite/demo-\(Int.random(in: 1000...9999))",
            accepted: false,
            multiUse: request.multiUse,
            allowExitNode: request.allowExitNode
        )
        deviceInvites[deviceId, default: []].append(invite)
        return invite
    }
    func getDeviceInvite(id: String) async throws -> TSDeviceInvite {
        await latency()
        for list in deviceInvites.values {
            if let item = list.first(where: { $0.id == id }) { return item }
        }
        throw TSAPIError.notFound("邀请不存在")
    }
    func deleteDeviceInvite(id: String) async throws {
        await latency()
        for key in deviceInvites.keys {
            deviceInvites[key]?.removeAll { $0.id == id }
        }
    }
    func resendDeviceInvite(id: String) async throws { await latency() }
    func acceptDeviceInvite(inviteUrl: String) async throws {
        await latency()
        appendLog(action: "ACCEPT", targetName: inviteUrl, targetType: "DEVICE_INVITE", property: "accept")
    }

    // 7. DNS
    func getDNSSnapshot() async throws -> TSDNSConfigurationSnapshot {
        await latency()
        let split = (dnsConfig.splitDNS ?? [:]).mapValues { $0.map(\.address) }
        return TSDNSConfigurationSnapshot(
            magicDNS: dnsConfig.preferences?.magicDNS ?? true,
            nameservers: (dnsConfig.nameservers ?? []).map(\.address),
            searchPaths: dnsConfig.searchPaths ?? [],
            splitDNS: split
        )
    }
    func setMagicDNS(_ enabled: Bool) async throws {
        await latency()
        var prefs = dnsConfig.preferences ?? TSDNSConfigurationPreferences()
        prefs.magicDNS = enabled
        dnsConfig.preferences = prefs
        appendLog(action: "UPDATE", targetName: "DNS", targetType: "TAILNET", property: "magicDNS", detail: "\(enabled)")
    }
    func setGlobalNameservers(_ nameservers: [String]) async throws {
        await latency()
        dnsConfig.nameservers = nameservers.map { TSDNSNameserverEntry(address: $0) }
    }
    func setSearchPaths(_ searchPaths: [String]) async throws {
        await latency()
        dnsConfig.searchPaths = searchPaths
    }
    func setSplitDNS(_ splitDNS: [String: [String]]) async throws {
        await latency()
        dnsConfig.splitDNS = splitDNS.mapValues { $0.map { TSDNSNameserverEntry(address: $0) } }
    }
    func getDNSConfiguration() async throws -> TSDNSConfiguration { await latency(); return dnsConfig }
    func setDNSConfiguration(_ config: TSDNSConfiguration) async throws {
        await latency()
        dnsConfig = config
        appendLog(action: "UPDATE", targetName: "DNS Configuration", targetType: "TAILNET", property: "overrideLocalDNS", detail: "\(config.preferences?.overrideLocalDNS ?? false)")
    }

    // 8. ACL
    func getACL() async throws -> TSACLDocument {
        await latency()
        return TSACLDocument(content: aclContent, etag: "W/\"demo-v\(aclVersion)\"")
    }
    func setACL(content: String, ifMatch: String?) async throws -> TSACLDocument {
        await latency()
        if let ifMatch, ifMatch != "W/\"demo-v\(aclVersion)\"" {
            throw TSAPIError.conflict("演示环境 ETag 版本不匹配，请先刷新")
        }
        aclContent = content
        aclVersion += 1
        appendLog(action: "UPDATE", targetName: "policy.hujson", targetType: "ACL", property: "policy", detail: "v\(aclVersion)")
        return TSACLDocument(content: content, etag: "W/\"demo-v\(aclVersion)\"")
    }
    func validateACL(content: String) async throws -> TSACLValidateResult {
        await latency()
        let stripped = TSAppConnectorParser.stripHuJSON(content)
        guard let data = stripped.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data)) != nil else {
            return TSACLValidateResult(isValid: false, message: "JSON / HuJSON 语法错误，请检查括号或引号")
        }
        return TSACLValidateResult(isValid: true, message: "演示模式：HuJSON 语法校验通过 ✓")
    }
    func previewACL(type: String, previewFor: String, content: String) async throws -> TSACLPreviewResponse {
        await latency()
        return TSACLPreviewResponse(
            matches: [
                TSACLPreviewMatch(users: [previewFor], ports: ["*:443", "192.168.10.0/24:*"], via: ["tag:router"], lineNumber: 31),
                TSACLPreviewMatch(users: [previewFor], ports: ["svc:prod-api:443"], via: nil, lineNumber: 36)
            ],
            type: type,
            previewFor: previewFor
        )
    }

    // 9. Keys
    func listKeys() async throws -> [TSKey] { await latency(); return keys }
    func getKey(id: String) async throws -> TSKey {
        await latency()
        guard let k = keys.first(where: { $0.id == id }) else { throw TSAPIError.notFound("密钥不存在") }
        return k
    }
    func createAuthKey(_ request: TSCreateKeyRequest) async throws -> TSKey {
        await latency()
        let suffix = String(UUID().uuidString.prefix(8)).lowercased()
        let key = TSKey(
            id: "kDemo\(Int.random(in: 100...999))CNTRL",
            key: "tskey-auth-kDemo\(suffix)-DEMOONLY000000000",
            description: request.description,
            created: TSDateParser.isoString(from: Date()),
            expires: TSDateParser.isoString(from: Date().addingTimeInterval(TimeInterval(request.expirySeconds))),
            userId: "u-1001",
            capabilities: TSKeyCapabilities(
                devices: TSKeyDeviceCapabilities(
                    create: TSKeyCreateDeviceCapabilities(
                        reusable: request.capabilities.devices.create.reusable,
                        ephemeral: request.capabilities.devices.create.ephemeral,
                        preauthorized: request.capabilities.devices.create.preauthorized,
                        tags: request.capabilities.devices.create.tags
                    )
                )
            )
        )
        var metadata = key
        metadata.key = nil
        keys.insert(metadata, at: 0)
        appendLog(action: "CREATE", targetName: key.description ?? key.id, targetType: "KEY", property: "auth_key")
        return key
    }
    func createOAuthOrFederatedKey(_ request: TSCreateOAuthOrFederatedKeyRequest) async throws -> TSKey {
        await latency()
        let isOAuth = request.keyType == "client"
        var key = TSKey(
            id: "\(isOAuth ? "kOAuth" : "kFed")\(Int.random(in: 100...999))CNTRL",
            key: isOAuth ? "tskey-client-demo-\(UUID().uuidString.prefix(12).lowercased())" : nil,
            description: request.description ?? (isOAuth ? "OAuth Client" : "Federated Identity"),
            created: TSDateParser.isoString(from: Date()),
            expires: nil,
            userId: "u-1001"
        )
        key.keyType = request.keyType
        var metadata = key
        metadata.key = nil
        keys.insert(metadata, at: 0)
        appendLog(action: "CREATE", targetName: key.description ?? key.id, targetType: "KEY", property: request.keyType)
        return key
    }
    func updateKey(id: String, _ request: TSUpdateKeyRequest) async throws -> TSKey {
        await latency()
        guard let idx = keys.firstIndex(where: { $0.id == id }) else { throw TSAPIError.notFound("密钥不存在") }
        if let desc = request.description { keys[idx].description = desc }
        return keys[idx]
    }
    func deleteKey(id: String) async throws {
        await latency()
        keys.removeAll { $0.id == id }
        appendLog(action: "REVOKE", targetName: id, targetType: "KEY", property: "delete")
    }

    // 10. Users & Invites
    func listUsers() async throws -> [TSUser] { await latency(); return users }
    func getUser(id: String) async throws -> TSUser {
        await latency()
        guard let u = users.first(where: { $0.id == id }) else { throw TSAPIError.notFound("用户不存在") }
        return u
    }
    func approveUser(id: String) async throws {
        await latency()
        if let idx = users.firstIndex(where: { $0.id == id }) { users[idx].status = "active" }
    }
    func suspendUser(id: String) async throws {
        await latency()
        if let idx = users.firstIndex(where: { $0.id == id }) { users[idx].status = "suspended" }
    }
    func restoreUser(id: String) async throws {
        await latency()
        if let idx = users.firstIndex(where: { $0.id == id }) { users[idx].status = "active" }
    }
    func setUserRole(id: String, role: String) async throws {
        await latency()
        if let idx = users.firstIndex(where: { $0.id == id }) { users[idx].role = role }
    }
    func deleteUser(id: String) async throws {
        await latency()
        users.removeAll { $0.id == id }
    }
    func listUserInvites() async throws -> [TSUserInvite] { await latency(); return userInvites }
    func createUserInvite(_ request: TSCreateUserInviteRequest) async throws -> TSUserInvite {
        await latency()
        let item = TSUserInvite(id: "ui-\(Int.random(in: 100...999))", role: request.role, email: request.email, inviteUrl: "https://login.tailscale.com/uinv/demo", lastEmailSentAt: TSDateParser.isoString(from: Date()))
        userInvites.insert(item, at: 0)
        return item
    }
    func resendUserInvite(id: String) async throws { await latency() }
    func deleteUserInvite(id: String) async throws {
        await latency()
        userInvites.removeAll { $0.id == id }
    }

    // 11. Settings & Contacts
    func getTailnetSettings() async throws -> TSTailnetSettings { await latency(); return settings }
    func updateTailnetSettings(_ newSettings: TSTailnetSettings) async throws -> TSTailnetSettings {
        await latency()
        if let value = newSettings.devicesApprovalOn { settings.devicesApprovalOn = value }
        if let value = newSettings.devicesAutoUpdatesOn { settings.devicesAutoUpdatesOn = value }
        if let value = newSettings.devicesKeyDurationDays { settings.devicesKeyDurationDays = value }
        if let value = newSettings.usersApprovalOn { settings.usersApprovalOn = value }
        if let value = newSettings.usersRoleAllowedToJoinExternalTailnets { settings.usersRoleAllowedToJoinExternalTailnets = value }
        if let value = newSettings.networkFlowLoggingOn { settings.networkFlowLoggingOn = value }
        if let value = newSettings.routeSelection { settings.routeSelection = value }
        if let value = newSettings.postureIdentityCollectionOn { settings.postureIdentityCollectionOn = value }
        if let value = newSettings.httpsEnabled { settings.httpsEnabled = value }
        appendLog(action: "UPDATE", targetName: "tailnet-settings", targetType: "TAILNET", property: "settings")
        return settings
    }
    func getContacts() async throws -> TSContacts { await latency(); return contacts }
    func updateContact(type: TSContactType, email: String) async throws {
        await latency()
        switch type {
        case .account: contacts.account = TSContactEntry(email: email, needsVerification: true)
        case .support: contacts.support = TSContactEntry(email: email, needsVerification: true)
        case .security: contacts.security = TSContactEntry(email: email, needsVerification: true)
        }
    }
    func resendContactVerification(type: TSContactType) async throws { await latency() }

    // 12. Webhooks
    func listWebhooks() async throws -> [TSWebhook] { await latency(); return webhooks }
    func getWebhook(id: String) async throws -> TSWebhook {
        await latency()
        guard let w = webhooks.first(where: { $0.endpointId == id }) else { throw TSAPIError.notFound("Webhook 不存在") }
        return w
    }
    func createWebhook(_ request: TSCreateWebhookRequest) async throws -> TSWebhook {
        await latency()
        let w = TSWebhook(
            endpointId: "wh-\(Int.random(in: 300...999))",
            endpointUrl: request.endpointUrl,
            providerType: request.providerType,
            creatorLoginName: "francis@demo.example",
            created: TSDateParser.isoString(from: Date()),
            subscriptions: request.subscriptions,
            secret: "tskey-webhook-demo-\(UUID().uuidString.prefix(8).lowercased())"
        )
        var metadata = w
        metadata.secret = nil
        webhooks.insert(metadata, at: 0)
        return w
    }
    func updateWebhook(id: String, _ request: TSUpdateWebhookRequest) async throws -> TSWebhook {
        await latency()
        guard let idx = webhooks.firstIndex(where: { $0.endpointId == id }) else { throw TSAPIError.notFound("Webhook 不存在") }
        webhooks[idx].subscriptions = request.subscriptions
        return webhooks[idx]
    }
    func deleteWebhook(id: String) async throws {
        await latency()
        webhooks.removeAll { $0.endpointId == id }
    }
    func testWebhook(id: String) async throws { await latency() }
    func rotateWebhookSecret(id: String) async throws -> TSWebhook {
        await latency()
        guard let idx = webhooks.firstIndex(where: { $0.endpointId == id }) else { throw TSAPIError.notFound("Webhook 不存在") }
        var rotated = webhooks[idx]
        rotated.secret = "tskey-webhook-rotated-\(UUID().uuidString.prefix(8).lowercased())"
        return rotated
    }

    // 13. Logs & Stream
    func getConfigurationLogs(start: Date, end: Date) async throws -> [TSConfigLogEntry] { await latency(); return configLogs }
    func getNetworkLogs(start: Date, end: Date) async throws -> [TSNetworkLogEntry] { await latency(); return networkLogs }
    func getLogStream(type: TSLogStreamType) async throws -> TSLogStreamConfig? { await latency(); return logStreams[type] }
    func setLogStream(type: TSLogStreamType, config: TSLogStreamConfig) async throws -> TSLogStreamConfig {
        await latency()
        var metadata = config
        metadata.token = nil
        metadata.gcsCredentials = nil
        logStreams[type] = metadata
        return metadata
    }
    func deleteLogStream(type: TSLogStreamType) async throws {
        await latency()
        logStreams.removeValue(forKey: type)
    }
    func createAWSExternalID() async throws -> TSAWSExternalIDResponse {
        await latency()
        return TSAWSExternalIDResponse(externalId: "ts-ext-\(UUID().uuidString.prefix(12).lowercased())", tailscaleAwsAccountId: "123456789012")
    }
    func validateAWSTrustPolicy(id: String, roleArn: String) async throws -> TSValidateAWSTrustPolicyResponse {
        await latency()
        return TSValidateAWSTrustPolicyResponse(valid: roleArn.hasPrefix("arn:aws:iam::"), message: roleArn.hasPrefix("arn:aws:iam::") ? "Trust Policy 校验通过（演示）" : "Role ARN 应以 arn:aws:iam:: 开头")
    }

    // 14. Organizations & API-only Tailnets
    func listOrganizationTailnets(cursor: String?) async throws -> TSOrganizationsTailnetsResponse {
        await latency()
        return TSOrganizationsTailnetsResponse(tailnets: managedTailnets, nextCursor: nil)
    }
    func createOrganizationTailnet(displayName: String) async throws -> TSManagedTailnet {
        await latency()
        let t = TSManagedTailnet(
            id: "T-demo-\(Int.random(in: 100...999))",
            displayName: displayName,
            dnsName: "tail-\(UUID().uuidString.prefix(6).lowercased()).ts.net",
            orgName: "demo.example",
            created: TSDateParser.isoString(from: Date()),
            isApiOnly: true,
            oauthClient: TSCreatedTailnetOAuth(id: "kClientDemo", secret: "tskey-client-demo-secret-once")
        )
        managedTailnets.insert(t, at: 0)
        return t
    }
    func deleteTailnet(id: String) async throws {
        await latency()
        managedTailnets.removeAll { $0.id == id }
    }
}
