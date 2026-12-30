import Foundation
import os

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor TailscaleAPIClient: TailscaleAPIProtocol {
    private let profile: TailnetProfile
    private let apiKey: String?
    private let oauthClientSecret: String?
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    private let invalidated = OSAllocatedUnfairLock(initialState: false)
    private var tokenRequest: Task<String, Error>?
    private var cachedOAuthToken: String?
    private var tokenExpiresAt: Date = .distantPast

    init(
        profile: TailnetProfile,
        apiKey: String?,
        oauthClientSecret: String?,
        configuration: URLSessionConfiguration = .ephemeral
    ) {
        self.profile = profile
        self.apiKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.oauthClientSecret = oauthClientSecret?.trimmingCharacters(in: .whitespacesAndNewlines)
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 90
        self.session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    deinit { session.invalidateAndCancel() }

    nonisolated func invalidate() {
        invalidated.withLock { $0 = true }
        session.invalidateAndCancel()
    }

    private func endpoint(_ path: String) throws -> URLComponents {
        guard let base = profile.apiEndpoint,
              !path.split(separator: "/", omittingEmptySubsequences: false).dropFirst().contains(where: {
                  $0.isEmpty || $0 == "." || $0 == ".."
              }),
              let components = URLComponents(string: base + path, encodingInvalidCharacters: false) else {
            throw TSAPIError.invalidURL
        }
        return components
    }

    private static let strictPathSegmentAllowed: CharacterSet = {
        var cs = CharacterSet.alphanumerics
        cs.insert(charactersIn: "-._~:")
        return cs
    }()

    private static let formURLEncodedAllowed: CharacterSet = {
        var cs = CharacterSet.alphanumerics
        cs.insert(charactersIn: "-._*")
        return cs
    }()

    private var encodedTailnet: String {
        let raw = profile.tailnet.trimmingCharacters(in: .whitespacesAndNewlines)
        let effective = raw.isEmpty ? "-" : raw
        return encodePathSegment(effective)
    }

    private func encodePathSegment(_ raw: String) -> String {
        guard !raw.contains("/"), !raw.contains("\\"), !raw.contains("%"),
              raw.rangeOfCharacter(from: .controlCharacters) == nil else { return "" }
        return raw.addingPercentEncoding(withAllowedCharacters: Self.strictPathSegmentAllowed) ?? ""
    }

    private func formEncode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: Self.formURLEncodedAllowed) ?? value
    }

    // MARK: - Auth & Request Engine

    private struct OAuthTokenResponse: Codable {
        let access_token: String
        let expires_in: Int?
        let token_type: String?
    }

    private func resolveBearerToken() async throws -> String {
        switch profile.authMethod {
        case .apiKey:
            guard let apiKey, !apiKey.isEmpty else { throw TSAPIError.missingCredentials }
            return apiKey
        case .oauth:
            if let token = cachedOAuthToken, Date().addingTimeInterval(120) < tokenExpiresAt {
                return token
            }
            if let tokenRequest { return try await tokenRequest.value }
            let task = Task { try await exchangeToken() }
            tokenRequest = task
            defer { tokenRequest = nil }
            return try await task.value
        }
    }

    private func exchangeToken(target: String? = nil) async throws -> String {
        let clientId = profile.oauthClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientId.isEmpty, let secret = oauthClientSecret, !secret.isEmpty else {
            throw TSAPIError.missingCredentials
        }
        guard let url = try endpoint("/oauth/token").url else { throw TSAPIError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var fields = [
            "grant_type=client_credentials",
            "client_id=\(formEncode(clientId))",
            "client_secret=\(formEncode(secret))"
        ]
        if let target { fields.append("tailnet=\(formEncode(target))") }
        req.httpBody = Data(fields.joined(separator: "&").utf8)
        let (data, response) = try await performData(for: req)
        guard let http = response as? HTTPURLResponse else { throw TSAPIError.networkError("无效响应") }
        guard (200...299).contains(http.statusCode) else {
            throw TSAPIError.httpError(statusCode: http.statusCode, message: "OAuth 换取令牌失败，请检查凭据和目标网络权限")
        }
        guard let result = try? decoder.decode(OAuthTokenResponse.self, from: data),
              !result.access_token.isEmpty, (result.expires_in ?? 3600) > 0,
              result.access_token.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw TSAPIError.decodingError("OAuth 令牌无效")
        }
        // A target-specific token must never replace the parent profile's token.
        if target == nil {
            cachedOAuthToken = result.access_token
            tokenExpiresAt = Date().addingTimeInterval(TimeInterval(result.expires_in ?? 3600))
        }
        return result.access_token
    }

    private func performData(for request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            try Task.checkCancellation()
            guard !invalidated.withLock({ $0 }) else { throw CancellationError() }
            let result = try await session.data(for: request)
            guard !invalidated.withLock({ $0 }) else { throw CancellationError() }
            try Task.checkCancellation()
            return result
        } catch is CancellationError {
            throw CancellationError()
        } catch URLError.cancelled {
            throw CancellationError()
        } catch {
            throw TSAPIError.networkError(error.localizedDescription)
        }
    }

    private func buildRequest(
        path: String,
        method: String = "GET",
        queryItems: [URLQueryItem]? = nil,
        bodyData: Data? = nil,
        contentType: String? = "application/json",
        accept: String? = nil,
        targetTailnet: String? = nil,
        extraHeaders: [String: String] = [:]
    ) async throws -> URLRequest {
        var components = try endpoint(path)
        if let queryItems, !queryItems.isEmpty {
            components.queryItems = queryItems
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = components.url else {
            throw TSAPIError.invalidURL
        }
        let token: String
        if let targetTailnet {
            token = try await exchangeToken(target: targetTailnet)
        } else {
            token = try await resolveBearerToken()
        }
        guard token.rangeOfCharacter(from: .controlCharacters) == nil else { throw TSAPIError.missingCredentials }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let accept {
            req.setValue(accept, forHTTPHeaderField: "Accept")
        }
        if let bodyData {
            req.httpBody = bodyData
            if let contentType {
                req.setValue(contentType, forHTTPHeaderField: "Content-Type")
            }
        }
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        return req
    }

    private func sendRaw(
        path: String,
        method: String = "GET",
        queryItems: [URLQueryItem]? = nil,
        bodyData: Data? = nil,
        contentType: String? = "application/json",
        accept: String? = nil,
        targetTailnet: String? = nil,
        extraHeaders: [String: String] = [:]
    ) async throws -> (Data, HTTPURLResponse) {
        let req = try await buildRequest(
            path: path,
            method: method,
            queryItems: queryItems,
            bodyData: bodyData,
            contentType: contentType,
            accept: accept,
            targetTailnet: targetTailnet,
            extraHeaders: extraHeaders
        )
        let (data, response) = try await performData(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw TSAPIError.networkError("无效的 HTTP 响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = parseErrorMessage(from: data)
            switch http.statusCode {
            case 401:
                if let cachedOAuthToken, req.value(forHTTPHeaderField: "Authorization") == "Bearer \(cachedOAuthToken)" {
                    self.cachedOAuthToken = nil
                }
                throw TSAPIError.unauthorized(msg)
            case 403:
                throw TSAPIError.forbidden(msg)
            case 404:
                throw TSAPIError.notFound(msg)
            case 412:
                throw TSAPIError.conflict(msg)
            default:
                throw TSAPIError.httpError(statusCode: http.statusCode, message: msg.isEmpty ? HTTPURLResponse.localizedString(forStatusCode: http.statusCode) : msg)
            }
        }
        return (data, http)
    }

    private func requestJSON<T: Decodable>(
        _ type: T.Type,
        path: String,
        method: String = "GET",
        queryItems: [URLQueryItem]? = nil,
        body: (any Encodable)? = nil
    ) async throws -> T {
        let bodyData = try body.map { try encoder.encode($0) }
        let (data, _) = try await sendRaw(path: path, method: method, queryItems: queryItems, bodyData: bodyData)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw TSAPIError.decodingError("\(error.localizedDescription)")
        }
    }

    private func requestVoid(
        path: String,
        method: String = "POST",
        body: (any Encodable)? = nil
    ) async throws {
        let bodyData = try body.map { try encoder.encode($0) }
        _ = try await sendRaw(path: path, method: method, bodyData: bodyData)
    }

    private func parseErrorMessage(from data: Data) -> String {
        guard let payload = try? decoder.decode(TSAPIErrorPayload.self, from: data) else { return "" }
        var message = payload.message
        for secret in [apiKey, oauthClientSecret, cachedOAuthToken].compactMap({ $0 }) where !secret.isEmpty {
            message = message.replacingOccurrences(of: secret, with: "[已隐藏]")
        }
        return String(message.prefix(240))
    }

    // MARK: - 1. Devices

    func listDevices() async throws -> [TSDevice] {
        let resp = try await requestJSON(
            TSDevicesResponse.self,
            path: "/tailnet/\(encodedTailnet)/devices",
            queryItems: [URLQueryItem(name: "fields", value: "all")]
        )
        return resp.devices
    }

    func getDevice(id: String) async throws -> TSDevice {
        try await requestJSON(TSDevice.self, path: "/device/\(encodePathSegment(id))", queryItems: [URLQueryItem(name: "fields", value: "all")])
    }

    func deleteDevice(id: String) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))", method: "DELETE")
    }

    func setDeviceAuthorized(id: String, authorized: Bool) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))/authorized", method: "POST", body: ["authorized": authorized])
    }

    func renameDevice(id: String, name: String) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))/name", method: "POST", body: ["name": name])
    }

    func setDeviceIPv4(id: String, ipv4: String) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))/ip", method: "POST", body: ["ipv4": ipv4])
    }

    func setDeviceTags(id: String, tags: [String]) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))/tags", method: "POST", body: ["tags": tags])
    }

    func setDeviceKeyExpiryDisabled(id: String, disabled: Bool) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))/key", method: "POST", body: ["keyExpiryDisabled": disabled])
    }

    func expireDeviceKey(id: String) async throws {
        try await requestVoid(path: "/device/\(encodePathSegment(id))/expire", method: "POST")
    }

    // MARK: - 2. Routes

    func getDeviceRoutes(id: String) async throws -> TSDeviceRoutes {
        try await requestJSON(TSDeviceRoutes.self, path: "/device/\(encodePathSegment(id))/routes")
    }

    func setDeviceRoutes(id: String, routes: [String]) async throws -> TSDeviceRoutes {
        try await requestJSON(TSDeviceRoutes.self, path: "/device/\(encodePathSegment(id))/routes", method: "POST", body: ["routes": routes])
    }

    // MARK: - 3. Tailscale Services

    func listServices() async throws -> [TSService] {
        let resp = try await requestJSON(TSServicesResponse.self, path: "/tailnet/\(encodedTailnet)/services")
        return resp.vipServices
    }

    func getService(name: String) async throws -> TSService {
        try await requestJSON(TSService.self, path: "/tailnet/\(encodedTailnet)/services/\(encodePathSegment(name))")
    }

    func upsertService(_ service: TSService) async throws -> TSService {
        try await requestJSON(TSService.self, path: "/tailnet/\(encodedTailnet)/services/\(encodePathSegment(service.name))", method: "PUT", body: service)
    }

    func deleteService(name: String) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/services/\(encodePathSegment(name))", method: "DELETE")
    }

    func listServiceDevices(name: String) async throws -> [TSServiceHostDevice] {
        let resp = try await requestJSON(TSServiceDevicesResponse.self, path: "/tailnet/\(encodedTailnet)/services/\(encodePathSegment(name))/devices")
        return resp.devices
    }

    func getServiceDeviceApproval(serviceName: String, nodeId: String) async throws -> Bool {
        let resp = try await requestJSON(
            TSServiceApprovalResponse.self,
            path: "/tailnet/\(encodedTailnet)/services/\(encodePathSegment(serviceName))/device/\(encodePathSegment(nodeId))/approved"
        )
        return resp.approved || resp.autoApproved == true
    }

    func setServiceDeviceApproval(serviceName: String, nodeId: String, approved: Bool) async throws -> Bool {
        let resp = try await requestJSON(
            TSServiceApprovalResponse.self,
            path: "/tailnet/\(encodedTailnet)/services/\(encodePathSegment(serviceName))/device/\(encodePathSegment(nodeId))/approved",
            method: "POST",
            body: ["approved": approved]
        )
        return resp.approved || resp.autoApproved == true
    }

    // MARK: - 5. Posture Attributes & Integrations

    func getDeviceAttributes(id: String) async throws -> [String: JSONValue] {
        let resp = try await requestJSON(TSDeviceAttributesResponse.self, path: "/device/\(encodePathSegment(id))/attributes")
        return resp.attributes
    }

    func setDeviceAttribute(id: String, key: String, request: TSDeviceAttributeRequest) async throws {
        try await requestVoid(
            path: "/device/\(encodePathSegment(id))/attributes/\(encodePathSegment(key))",
            method: "POST",
            body: request
        )
    }

    func deleteDeviceAttribute(id: String, key: String) async throws {
        try await requestVoid(
            path: "/device/\(encodePathSegment(id))/attributes/\(encodePathSegment(key))",
            method: "DELETE"
        )
    }

    func listPostureIntegrations() async throws -> [TSPostureIntegration] {
        let resp = try await requestJSON(TSPostureIntegrationsResponse.self, path: "/tailnet/\(encodedTailnet)/posture/integrations")
        return resp.integrations
    }

    func createPostureIntegration(_ request: TSCreatePostureIntegrationRequest) async throws -> TSPostureIntegration {
        try await requestJSON(TSPostureIntegration.self, path: "/tailnet/\(encodedTailnet)/posture/integrations", method: "POST", body: request)
    }

    func updatePostureIntegration(id: String, _ request: TSUpdatePostureIntegrationRequest) async throws -> TSPostureIntegration {
        try await requestJSON(TSPostureIntegration.self, path: "/posture/integrations/\(encodePathSegment(id))", method: "PATCH", body: request)
    }

    func deletePostureIntegration(id: String) async throws {
        try await requestVoid(path: "/posture/integrations/\(encodePathSegment(id))", method: "DELETE")
    }

    // MARK: - 6. Device Invites

    func listDeviceInvites(deviceId: String) async throws -> [TSDeviceInvite] {
        try await requestJSON([TSDeviceInvite].self, path: "/device/\(encodePathSegment(deviceId))/device-invites")
    }

    func createDeviceInvite(deviceId: String, _ request: TSCreateDeviceInviteRequest) async throws -> TSDeviceInvite {
        let list = try await requestJSON([TSDeviceInvite].self, path: "/device/\(encodePathSegment(deviceId))/device-invites", method: "POST", body: [request])
        guard let invite = list.first else { throw TSAPIError.decodingError("创建分享未返回邀请") }
        return invite
    }

    func getDeviceInvite(id: String) async throws -> TSDeviceInvite {
        try await requestJSON(TSDeviceInvite.self, path: "/device-invites/\(encodePathSegment(id))")
    }

    func deleteDeviceInvite(id: String) async throws {
        try await requestVoid(path: "/device-invites/\(encodePathSegment(id))", method: "DELETE")
    }

    func resendDeviceInvite(id: String) async throws {
        try await requestVoid(path: "/device-invites/\(encodePathSegment(id))/resend", method: "POST")
    }

    func acceptDeviceInvite(inviteUrl: String) async throws {
        try await requestVoid(path: "/device-invites/-/accept", method: "POST", body: ["invite": inviteUrl])
    }

    // MARK: - 7. DNS

    func getDNSSnapshot() async throws -> TSDNSConfigurationSnapshot {
        async let prefs = requestJSON(TSDNSPreferences.self, path: "/tailnet/\(encodedTailnet)/dns/preferences")
        async let ns = requestJSON(TSDNSNameservers.self, path: "/tailnet/\(encodedTailnet)/dns/nameservers")
        async let sp = requestJSON(TSDNSSearchPaths.self, path: "/tailnet/\(encodedTailnet)/dns/searchpaths")
        async let split = requestJSON([String: [String]].self, path: "/tailnet/\(encodedTailnet)/dns/split-dns")
        let (p, n, s, sd) = try await (prefs, ns, sp, split)
        return TSDNSConfigurationSnapshot(
            magicDNS: p.magicDNS,
            nameservers: n.dns,
            searchPaths: s.searchPaths,
            splitDNS: sd
        )
    }

    func setMagicDNS(_ enabled: Bool) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/dns/preferences", method: "POST", body: TSDNSPreferences(magicDNS: enabled))
    }

    func setGlobalNameservers(_ nameservers: [String]) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/dns/nameservers", method: "POST", body: TSDNSNameservers(dns: nameservers))
    }

    func setSearchPaths(_ searchPaths: [String]) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/dns/searchpaths", method: "POST", body: TSDNSSearchPaths(searchPaths: searchPaths))
    }

    func setSplitDNS(_ splitDNS: [String: [String]]) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/dns/split-dns", method: "PUT", body: splitDNS)
    }

    func getDNSConfiguration() async throws -> TSDNSConfiguration {
        try await requestJSON(TSDNSConfiguration.self, path: "/tailnet/\(encodedTailnet)/dns/configuration")
    }

    func setDNSConfiguration(_ config: TSDNSConfiguration) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/dns/configuration", method: "POST", body: config)
    }

    // MARK: - 8. ACL

    func getACL() async throws -> TSACLDocument {
        let (data, http) = try await sendRaw(
            path: "/tailnet/\(encodedTailnet)/acl",
            method: "GET",
            accept: "application/hujson"
        )
        let content = String(data: data, encoding: .utf8) ?? ""
        let etag = http.value(forHTTPHeaderField: "ETag")
        return TSACLDocument(content: content, etag: etag)
    }

    func setACL(content: String, ifMatch: String?) async throws -> TSACLDocument {
        guard let ifMatch, !ifMatch.trimmingCharacters(in: .whitespaces).isEmpty,
              !ifMatch.contains("*"), !ifMatch.contains(","),
              ifMatch.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw TSAPIError.conflict("缺少有效的 ETag，请重新加载策略")
        }
        let headers = ["If-Match": ifMatch]
        let (data, http) = try await sendRaw(
            path: "/tailnet/\(encodedTailnet)/acl",
            method: "POST",
            bodyData: Data(content.utf8),
            contentType: "application/hujson",
            accept: "application/hujson",
            extraHeaders: headers
        )
        let newContent = data.isEmpty ? content : (String(data: data, encoding: .utf8) ?? content)
        let etag = http.value(forHTTPHeaderField: "ETag")
        return TSACLDocument(content: newContent, etag: etag)
    }

    func validateACL(content: String) async throws -> TSACLValidateResult {
        let (data, _) = try await sendRaw(
            path: "/tailnet/\(encodedTailnet)/acl/validate",
            method: "POST",
            bodyData: Data(content.utf8),
            contentType: "application/hujson"
        )
        let body = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if !body.isEmpty {
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any], object.isEmpty else {
                let message = parseErrorMessage(from: data)
                return TSACLValidateResult(isValid: false, message: message.isEmpty ? "未能确认策略校验通过" : message)
            }
        }
        return TSACLValidateResult(isValid: true, message: "语法与测试校验通过")
    }

    func previewACL(type: String, previewFor: String, content: String) async throws -> TSACLPreviewResponse {
        let (data, _) = try await sendRaw(
            path: "/tailnet/\(encodedTailnet)/acl/preview",
            method: "POST",
            queryItems: [
                URLQueryItem(name: "type", value: type),
                URLQueryItem(name: "previewFor", value: previewFor)
            ],
            bodyData: Data(content.utf8),
            contentType: "application/hujson"
        )
        return try decoder.decode(TSACLPreviewResponse.self, from: data)
    }

    // MARK: - 9. Keys, OAuth & Federated

    func listKeys() async throws -> [TSKey] {
        let resp = try await requestJSON(
            TSKeysResponse.self,
            path: "/tailnet/\(encodedTailnet)/keys",
            queryItems: [URLQueryItem(name: "all", value: "true")]
        )
        return resp.keys.map { var metadata = $0; metadata.key = nil; return metadata }
    }

    func getKey(id: String) async throws -> TSKey {
        try await requestJSON(TSKey.self, path: "/tailnet/\(encodedTailnet)/keys/\(encodePathSegment(id))")
    }

    func createAuthKey(_ request: TSCreateKeyRequest) async throws -> TSKey {
        try await requestJSON(TSKey.self, path: "/tailnet/\(encodedTailnet)/keys", method: "POST", body: request)
    }

    func createOAuthOrFederatedKey(_ request: TSCreateOAuthOrFederatedKeyRequest) async throws -> TSKey {
        try await requestJSON(TSKey.self, path: "/tailnet/\(encodedTailnet)/keys", method: "POST", body: request)
    }

    func updateKey(id: String, _ request: TSUpdateKeyRequest) async throws -> TSKey {
        try await requestJSON(TSKey.self, path: "/tailnet/\(encodedTailnet)/keys/\(encodePathSegment(id))", method: "PUT", body: request)
    }

    func deleteKey(id: String) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/keys/\(encodePathSegment(id))", method: "DELETE")
    }

    // MARK: - 10. Users & User Invites

    func listUsers() async throws -> [TSUser] {
        let resp = try await requestJSON(TSUsersResponse.self, path: "/tailnet/\(encodedTailnet)/users")
        return resp.users
    }

    func getUser(id: String) async throws -> TSUser {
        try await requestJSON(TSUser.self, path: "/users/\(encodePathSegment(id))")
    }

    func approveUser(id: String) async throws {
        try await requestVoid(path: "/users/\(encodePathSegment(id))/approve", method: "POST")
    }

    func suspendUser(id: String) async throws {
        try await requestVoid(path: "/users/\(encodePathSegment(id))/suspend", method: "POST")
    }

    func restoreUser(id: String) async throws {
        try await requestVoid(path: "/users/\(encodePathSegment(id))/restore", method: "POST")
    }

    func setUserRole(id: String, role: String) async throws {
        try await requestVoid(path: "/users/\(encodePathSegment(id))/role", method: "POST", body: ["role": role])
    }

    func deleteUser(id: String) async throws {
        try await requestVoid(path: "/users/\(encodePathSegment(id))/delete", method: "POST")
    }

    func listUserInvites() async throws -> [TSUserInvite] {
        try await requestJSON([TSUserInvite].self, path: "/tailnet/\(encodedTailnet)/user-invites")
    }

    func createUserInvite(_ request: TSCreateUserInviteRequest) async throws -> TSUserInvite {
        let list = try await requestJSON([TSUserInvite].self, path: "/tailnet/\(encodedTailnet)/user-invites", method: "POST", body: [request])
        if let first = list.first { return first }
        throw TSAPIError.decodingError("创建邀请未返回记录")
    }

    func resendUserInvite(id: String) async throws {
        try await requestVoid(path: "/user-invites/\(encodePathSegment(id))/resend", method: "POST")
    }

    func deleteUserInvite(id: String) async throws {
        try await requestVoid(path: "/user-invites/\(encodePathSegment(id))", method: "DELETE")
    }

    // MARK: - 11. Settings & Contacts

    func getTailnetSettings() async throws -> TSTailnetSettings {
        try await requestJSON(TSTailnetSettings.self, path: "/tailnet/\(encodedTailnet)/settings")
    }

    func updateTailnetSettings(_ settings: TSTailnetSettings) async throws -> TSTailnetSettings {
        try await requestJSON(TSTailnetSettings.self, path: "/tailnet/\(encodedTailnet)/settings", method: "PATCH", body: settings)
    }

    func getContacts() async throws -> TSContacts {
        try await requestJSON(TSContacts.self, path: "/tailnet/\(encodedTailnet)/contacts")
    }

    func updateContact(type: TSContactType, email: String) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/contacts/\(type.rawValue)", method: "PATCH", body: TSUpdateContactRequest(email: email))
    }

    func resendContactVerification(type: TSContactType) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/contacts/\(type.rawValue)/resend-verification-email", method: "POST")
    }

    // MARK: - 12. Webhooks

    func listWebhooks() async throws -> [TSWebhook] {
        let resp = try await requestJSON(TSWebhooksResponse.self, path: "/tailnet/\(encodedTailnet)/webhooks")
        return resp.webhooks.map { var metadata = $0; metadata.secret = nil; return metadata }
    }

    func getWebhook(id: String) async throws -> TSWebhook {
        try await requestJSON(TSWebhook.self, path: "/webhooks/\(encodePathSegment(id))")
    }

    func createWebhook(_ request: TSCreateWebhookRequest) async throws -> TSWebhook {
        try await requestJSON(TSWebhook.self, path: "/tailnet/\(encodedTailnet)/webhooks", method: "POST", body: request)
    }

    func updateWebhook(id: String, _ request: TSUpdateWebhookRequest) async throws -> TSWebhook {
        try await requestJSON(TSWebhook.self, path: "/webhooks/\(encodePathSegment(id))", method: "PATCH", body: request)
    }

    func deleteWebhook(id: String) async throws {
        try await requestVoid(path: "/webhooks/\(encodePathSegment(id))", method: "DELETE")
    }

    func testWebhook(id: String) async throws {
        try await requestVoid(path: "/webhooks/\(encodePathSegment(id))/test", method: "POST")
    }

    func rotateWebhookSecret(id: String) async throws -> TSWebhook {
        try await requestJSON(TSWebhook.self, path: "/webhooks/\(encodePathSegment(id))/rotate", method: "POST")
    }

    // MARK: - 13. Logging, Log Streaming & AWS External ID

    func getConfigurationLogs(start: Date, end: Date) async throws -> [TSConfigLogEntry] {
        let resp = try await requestJSON(
            TSConfigLogsResponse.self,
            path: "/tailnet/\(encodedTailnet)/logging/configuration",
            queryItems: [
                URLQueryItem(name: "start", value: TSDateParser.isoString(from: start)),
                URLQueryItem(name: "end", value: TSDateParser.isoString(from: end))
            ]
        )
        return resp.logs
    }

    func getNetworkLogs(start: Date, end: Date) async throws -> [TSNetworkLogEntry] {
        let resp = try await requestJSON(
            TSNetworkLogsResponse.self,
            path: "/tailnet/\(encodedTailnet)/logging/network",
            queryItems: [
                URLQueryItem(name: "start", value: TSDateParser.isoString(from: start)),
                URLQueryItem(name: "end", value: TSDateParser.isoString(from: end))
            ]
        )
        return resp.logs
    }

    func getLogStream(type: TSLogStreamType) async throws -> TSLogStreamConfig? {
        do {
            return try await requestJSON(TSLogStreamConfig.self, path: "/tailnet/\(encodedTailnet)/logging/\(type.rawValue)/stream")
        } catch TSAPIError.notFound {
            return nil
        }
    }

    func setLogStream(type: TSLogStreamType, config: TSLogStreamConfig) async throws -> TSLogStreamConfig {
        var payload = config
        payload.logType = type.rawValue
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/logging/\(type.rawValue)/stream", method: "PUT", body: payload)
        payload.token = nil
        payload.gcsCredentials = nil
        return payload
    }

    func deleteLogStream(type: TSLogStreamType) async throws {
        try await requestVoid(path: "/tailnet/\(encodedTailnet)/logging/\(type.rawValue)/stream", method: "DELETE")
    }

    func createAWSExternalID() async throws -> TSAWSExternalIDResponse {
        try await requestJSON(TSAWSExternalIDResponse.self, path: "/tailnet/\(encodedTailnet)/aws-external-id", method: "POST", body: ["reusable": false])
    }

    func validateAWSTrustPolicy(id: String, roleArn: String) async throws -> TSValidateAWSTrustPolicyResponse {
        try await requestVoid(
            path: "/tailnet/\(encodedTailnet)/aws-external-id/\(encodePathSegment(id))/validate-aws-trust-policy",
            method: "POST",
            body: TSValidateAWSTrustPolicyRequest(roleArn: roleArn)
        )
        return TSValidateAWSTrustPolicyResponse(valid: true, message: "信任策略校验通过")
    }

    // MARK: - 14. Organizations & API-only Tailnets

    func listOrganizationTailnets(cursor: String?) async throws -> TSOrganizationsTailnetsResponse {
        var items: [URLQueryItem] = []
        if let cursor, !cursor.isEmpty {
            items.append(URLQueryItem(name: "cursor", value: cursor))
        }
        return try await requestJSON(
            TSOrganizationsTailnetsResponse.self,
            path: "/organizations/-/tailnets",
            queryItems: items.isEmpty ? nil : items
        )
    }

    func createOrganizationTailnet(displayName: String) async throws -> TSManagedTailnet {
        try await requestJSON(
            TSManagedTailnet.self,
            path: "/organizations/-/tailnets",
            method: "POST",
            body: TSCreateTailnetRequest(displayName: displayName)
        )
    }

    func deleteTailnet(id: String) async throws {
        guard id != "-", !id.isEmpty, id != profile.tailnet,
              id.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }) else {
            throw TSAPIError.invalidURL
        }
        guard profile.authMethod == .oauth else {
            throw TSAPIError.forbidden("删除需要可换取目标 Tailnet 令牌的 OAuth 客户端")
        }
        _ = try await sendRaw(path: "/tailnet/\(encodePathSegment(id))", method: "DELETE", targetTailnet: id)
    }
}
