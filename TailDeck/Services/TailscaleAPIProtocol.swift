import Foundation

protocol TailscaleAPIProtocol: Sendable {
    // 1. Devices
    func listDevices() async throws -> [TSDevice]
    func getDevice(id: String) async throws -> TSDevice
    func deleteDevice(id: String) async throws
    func setDeviceAuthorized(id: String, authorized: Bool) async throws
    func renameDevice(id: String, name: String) async throws
    func setDeviceIPv4(id: String, ipv4: String) async throws
    func setDeviceTags(id: String, tags: [String]) async throws
    func setDeviceKeyExpiryDisabled(id: String, disabled: Bool) async throws
    func expireDeviceKey(id: String) async throws

    // 2. Routes & Exit Nodes
    func getDeviceRoutes(id: String) async throws -> TSDeviceRoutes
    func setDeviceRoutes(id: String, routes: [String]) async throws -> TSDeviceRoutes

    // 3. Tailscale Services (TailVIPs)
    func listServices() async throws -> [TSService]
    func getService(name: String) async throws -> TSService
    func upsertService(_ service: TSService) async throws -> TSService
    func deleteService(name: String) async throws
    func listServiceDevices(name: String) async throws -> [TSServiceHostDevice]
    func getServiceDeviceApproval(serviceName: String, nodeId: String) async throws -> Bool
    func setServiceDeviceApproval(serviceName: String, nodeId: String, approved: Bool) async throws -> Bool

    // 5. Device Posture Attributes & Integrations
    func getDeviceAttributes(id: String) async throws -> [String: JSONValue]
    func setDeviceAttribute(id: String, key: String, request: TSDeviceAttributeRequest) async throws
    func deleteDeviceAttribute(id: String, key: String) async throws
    func listPostureIntegrations() async throws -> [TSPostureIntegration]
    func createPostureIntegration(_ request: TSCreatePostureIntegrationRequest) async throws -> TSPostureIntegration
    func updatePostureIntegration(id: String, _ request: TSUpdatePostureIntegrationRequest) async throws -> TSPostureIntegration
    func deletePostureIntegration(id: String) async throws

    // 6. Device Invites
    func listDeviceInvites(deviceId: String) async throws -> [TSDeviceInvite]
    func createDeviceInvite(deviceId: String, _ request: TSCreateDeviceInviteRequest) async throws -> TSDeviceInvite
    func getDeviceInvite(id: String) async throws -> TSDeviceInvite
    func deleteDeviceInvite(id: String) async throws
    func resendDeviceInvite(id: String) async throws
    func acceptDeviceInvite(inviteUrl: String) async throws

    // 7. DNS
    func getDNSSnapshot() async throws -> TSDNSConfigurationSnapshot
    func setMagicDNS(_ enabled: Bool) async throws
    func setGlobalNameservers(_ nameservers: [String]) async throws
    func setSearchPaths(_ searchPaths: [String]) async throws
    func setSplitDNS(_ splitDNS: [String: [String]]) async throws
    func getDNSConfiguration() async throws -> TSDNSConfiguration
    func setDNSConfiguration(_ config: TSDNSConfiguration) async throws

    // 8. ACL Policy
    func getACL() async throws -> TSACLDocument
    func setACL(content: String, ifMatch: String?) async throws -> TSACLDocument
    func validateACL(content: String) async throws -> TSACLValidateResult
    func previewACL(type: String, previewFor: String, content: String) async throws -> TSACLPreviewResponse

    // 9. Keys, OAuth Clients & Federated Identity
    func listKeys() async throws -> [TSKey]
    func getKey(id: String) async throws -> TSKey
    func createAuthKey(_ request: TSCreateKeyRequest) async throws -> TSKey
    func createOAuthOrFederatedKey(_ request: TSCreateOAuthOrFederatedKeyRequest) async throws -> TSKey
    func updateKey(id: String, _ request: TSUpdateKeyRequest) async throws -> TSKey
    func deleteKey(id: String) async throws

    // 10. Users & User Invites
    func listUsers() async throws -> [TSUser]
    func getUser(id: String) async throws -> TSUser
    func approveUser(id: String) async throws
    func suspendUser(id: String) async throws
    func restoreUser(id: String) async throws
    func setUserRole(id: String, role: String) async throws
    func deleteUser(id: String) async throws
    func listUserInvites() async throws -> [TSUserInvite]
    func createUserInvite(_ request: TSCreateUserInviteRequest) async throws -> TSUserInvite
    func resendUserInvite(id: String) async throws
    func deleteUserInvite(id: String) async throws

    // 11. Tailnet Settings & Contacts
    func getTailnetSettings() async throws -> TSTailnetSettings
    func updateTailnetSettings(_ settings: TSTailnetSettings) async throws -> TSTailnetSettings
    func getContacts() async throws -> TSContacts
    func updateContact(type: TSContactType, email: String) async throws
    func resendContactVerification(type: TSContactType) async throws

    // 12. Webhooks
    func listWebhooks() async throws -> [TSWebhook]
    func getWebhook(id: String) async throws -> TSWebhook
    func createWebhook(_ request: TSCreateWebhookRequest) async throws -> TSWebhook
    func updateWebhook(id: String, _ request: TSUpdateWebhookRequest) async throws -> TSWebhook
    func deleteWebhook(id: String) async throws
    func testWebhook(id: String) async throws
    func rotateWebhookSecret(id: String) async throws -> TSWebhook

    // 13. Logging, Log Streaming & AWS External ID
    func getConfigurationLogs(start: Date, end: Date) async throws -> [TSConfigLogEntry]
    func getNetworkLogs(start: Date, end: Date) async throws -> [TSNetworkLogEntry]
    func getLogStream(type: TSLogStreamType) async throws -> TSLogStreamConfig?
    func setLogStream(type: TSLogStreamType, config: TSLogStreamConfig) async throws -> TSLogStreamConfig
    func deleteLogStream(type: TSLogStreamType) async throws
    func createAWSExternalID() async throws -> TSAWSExternalIDResponse
    func validateAWSTrustPolicy(id: String, roleArn: String) async throws -> TSValidateAWSTrustPolicyResponse

    // 14. Organizations & API-only Tailnets
    func listOrganizationTailnets(cursor: String?) async throws -> TSOrganizationsTailnetsResponse
    func createOrganizationTailnet(displayName: String) async throws -> TSManagedTailnet
    func deleteTailnet(id: String) async throws
}
