import Foundation
import XCTest
import os

// A hostless test bundle. No production app launch, credentials, or network access.
private final class Stub: URLProtocol, @unchecked Sendable {
    struct Call {
        let request: URLRequest
        let body: String
        var path: String { request.url!.path }
        var authorization: String? { request.value(forHTTPHeaderField: "Authorization") }
    }
    struct Response {
        var status = 200
        var body = ""
        var headers: [String: String] = [:]
    }
    struct State {
        var calls: [Call] = []
        var handle: (Call) -> Response = { _ in .init(status: 500) }
    }
    static let state = OSAllocatedUnfairLock(initialState: State())
    static var calls: [Call] { state.withLock { $0.calls } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
        }
        let call = Call(request: request, body: String(decoding: body, as: UTF8.self))
        let handler = Self.state.withLock { state in
            state.calls.append(call)
            return state.handle
        }
        let reply = handler(call)
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class ControlPlaneTests: XCTestCase {
    private func makeClient(oauth: Bool = false, handler: @escaping (Stub.Call) -> Stub.Response) -> TailscaleAPIClient {
        Stub.state.withLock { $0 = .init(handle: handler) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Stub.self]
        let profile = TailnetProfile(name: "test", baseURL: "https://api.invalid", authMethod: oauth ? .oauth : .apiKey, oauthClientId: "a+b")
        return TailscaleAPIClient(profile: profile, apiKey: "test-key", oauthClientSecret: "a&b%=+", configuration: config)
    }

    func testParallelTokenExchangeAndEncoding() async throws {
        let api = makeClient(oauth: true) { call in
            if call.path.hasSuffix("/oauth/token") {
                XCTAssertEqual(call.body, "grant_type=client_credentials&client_id=a%2Bb&client_secret=a%26b%25%3D%2B")
                XCTAssertNil(call.authorization)
                return .init(body: #"{"access_token":"short","expires_in":3600}"#)
            }
            XCTAssertEqual(call.authorization, "Bearer short")
            return .init(body: #"{"devices":[]}"#)
        }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { _ = try await api.listDevices() } }
            try await group.waitForAll()
        }
        XCTAssertEqual(Stub.calls.filter { $0.path.hasSuffix("/oauth/token") }.count, 1)
        XCTAssertEqual(Stub.calls.count, 21)
    }

    func testUnauthorizedDoesNotReplayMutation() async throws {
        let api = makeClient(oauth: true) { call in
            if call.path.hasSuffix("/token") { return .init(body: #"{"access_token":"secret"}"#) }
            if call.request.httpMethod == "DELETE" { return .init(status: 401, body: #"{"message":"invalid secret"}"#) }
            return .init(body: #"{"devices":[]}"#)
        }
        do { try await api.deleteDevice(id: "n1"); XCTFail() }
        catch TSAPIError.unauthorized(let text) { XCTAssertFalse(text.contains("secret")) }
        _ = try await api.listDevices()
        XCTAssertEqual(Stub.calls.map { $0.request.httpMethod }, ["POST", "DELETE", "POST", "GET"])
    }

    func testCredentialsAndPathIsolation() async throws {
        let profile = TailnetProfile(name: "A", oauthClientId: "client")
        var other = profile
        other.baseURL = "https://api.tailscale.com/api/v2/"
        XCTAssertTrue(other.mayReuseCredential(from: profile))
        other.baseURL = "https://another.invalid"
        XCTAssertFalse(other.mayReuseCredential(from: profile))
        for value in ["http://api.invalid", "https://user:password@api.invalid", "https://api.invalid/?q", "https://api.invalid/#p", "https://api.invalid/../token", "https://api.invalid/%2e"] {
            other.baseURL = value
            XCTAssertNil(other.apiEndpoint, value)
        }
        let api = makeClient { _ in XCTFail("Unexpected network request"); return .init() }
        for id in ["", ".", "..", "../users", "n%2F2", "x/y"] {
            do { try await api.deleteDevice(id: id); XCTFail(id) } catch TSAPIError.invalidURL {}
        }
        XCTAssertTrue(Stub.calls.isEmpty)
    }

    func testDocumentedResponsesAndBodies() async throws {
        let api = makeClient { call in
            switch call.path {
            case "/api/v2/device/n1/device-invites":
                XCTAssertTrue(call.body.hasPrefix("[{"))
                return .init(body: #"[{"id":"share","allowExitNode":true}]"#)
            case "/api/v2/tailnet/-/services/svc:test/devices":
                return .init(body: #"{"hosts":[{"stableNodeID":"n1","approvalLevel":"approved:auto","configured":"ready"}]}"#)
            case "/api/v2/tailnet/-/webhooks":
                return .init(body: #"{"webhooks":[{"endpointId":"w1","subscriptions":["nodeDeleted"]}]}"#)
            case "/api/v2/posture/integrations/p1": return .init()
            case "/api/v2/tailnet/-/logging/network":
                return .init(body: #"{"logs":[{"virtualTraffic":[{"proto":"TCP","src":"a"}]}]}"#)
            case "/api/v2/tailnet/-/logging/network/stream": return .init()
            case "/api/v2/tailnet/-/aws-external-id/e1/validate-aws-trust-policy": return .init()
            case "/api/v2/organizations/-/tailnets":
                return .init(body: #"{"tailnets":[{"id":"T1","createdAt":"now"}],"cursor":"next"}"#)
            default: XCTFail(call.path); return .init(status: 404)
            }
        }
        let invite = try await api.createDeviceInvite(deviceId: "n1", .init(multiUse: false, allowExitNode: true))
        XCTAssertEqual(invite.id, "share")
        let hosts = try await api.listServiceDevices(name: "svc:test")
        XCTAssertEqual(hosts.first?.nodeId, "n1")
        XCTAssertEqual(hosts.first?.approved, true)
        let webhooks = try await api.listWebhooks()
        XCTAssertEqual(webhooks.first?.endpointId, "w1")
        try await api.deletePostureIntegration(id: "p1")
        let logs = try await api.getNetworkLogs(start: Date(), end: Date())
        XCTAssertEqual(logs.first?.virtualTraffic?.first?.proto, "TCP")
        let config = try await api.setLogStream(type: .network, config: .init(destinationType: "splunk", token: "private"))
        XCTAssertNil(config.token)
        let validation = try await api.validateAWSTrustPolicy(id: "e1", roleArn: "role")
        XCTAssertEqual(validation.valid, true)
        let page = try await api.listOrganizationTailnets(cursor: nil)
        XCTAssertEqual(page.nextCursor, "next")
        XCTAssertEqual(page.tailnets.first?.created, "now")
    }

    func testScopedDeletionNeverPollutesParentToken() async throws {
        let api = makeClient(oauth: true) { call in
            if call.path.hasSuffix("/token") {
                let child = call.body.hasSuffix("&tailnet=T123CNTRL")
                return .init(body: child ? #"{"access_token":"child"}"# : #"{"access_token":"parent"}"#)
            }
            if call.request.httpMethod == "DELETE" {
                XCTAssertEqual(call.path, "/api/v2/tailnet/T123CNTRL")
                XCTAssertEqual(call.authorization, "Bearer child")
                return .init()
            }
            XCTAssertEqual(call.authorization, "Bearer parent")
            return .init(body: #"{"users":[]}"#)
        }
        _ = try await api.listUsers()
        do { try await api.deleteTailnet(id: "-"); XCTFail() } catch TSAPIError.invalidURL {}
        try await api.deleteTailnet(id: "T123CNTRL")
        _ = try await api.listUsers()
        XCTAssertEqual(Stub.calls.count, 5)
    }

    func testPolicyValidationPreviewAndConflict() async throws {
        let api = makeClient { call in
            if call.path.hasSuffix("/validate") { return .init(body: #"{"data":[{"errors":["failed"]}]}"#) }
            if call.path.hasSuffix("/preview") {
                XCTAssertEqual(call.body, "{/* draft */}")
                XCTAssertTrue(call.request.url!.absoluteString.contains("a%2Bb"))
                return .init(body: #"{"matches":[]}"#)
            }
            XCTAssertEqual(call.request.value(forHTTPHeaderField: "If-Match"), "v1")
            return .init(status: 412)
        }
        let result = try await api.validateACL(content: "{}")
        XCTAssertFalse(result.isValid)
        _ = try await api.previewACL(type: "user", previewFor: "a+b@example.com", content: "{/* draft */}")
        for etag in [nil, "", "*", "v1"] {
            do { _ = try await api.setACL(content: "{}", ifMatch: etag); XCTFail() }
            catch TSAPIError.conflict {}
        }
        XCTAssertEqual(Stub.calls.count, 3)
    }

    func testConnectorPreservesSiblingPermissions() throws {
        let source = #"""
        { // keep this comment
          "note": "https://example.com/,}",
          "nodeAttrs": [{"target":["*"],"attr":["funnel"],"app":{
             "other":[{"foo":"bar"}],
             "tailscale.com/app-connectors":[{"name":"old","connectors":["tag:c"],"future":42,}],
          }},],
          "grants": [/* preserved */],
        }
        """#
        var apps = TSAppConnectorParser.parse(from: source)
        XCTAssertEqual(apps.count, 1)
        guard !apps.isEmpty else { return }
        apps[0].name = "new"
        let updated = try TSAppConnectorParser.applying(apps, to: source)
        for part in ["keep this comment", "https://example.com/,}", "preserved", "other", "funnel", "future"] {
            XCTAssertTrue(updated.contains(part), part)
        }
        XCTAssertEqual(TSAppConnectorParser.parse(from: updated).first?.name, "new")
        let removed = try TSAppConnectorParser.applying([], to: updated)
        XCTAssertFalse(removed.contains("tailscale.com/app-connectors"))
        XCTAssertTrue(removed.contains("funnel"))
        let inserted = try TSAppConnectorParser.applying(apps, to: #"{"groups":{}}"#)
        XCTAssertEqual(TSAppConnectorParser.parse(from: inserted).count, 1)
        XCTAssertThrowsError(try TSAppConnectorParser.applying([], to: #"{"nodeAttrs":"bad"}"#))
    }

    func testSettingsPatchAndDates() throws {
        let original = TSTailnetSettings(regionalRoutingOn: true, routeSelection: "regional-routing", httpsEnabled: true)
        var edited = original
        edited.routeSelection = "magicroute"
        let data = try JSONEncoder().encode(edited.changes(from: original))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: data) as? [String: String], ["routeSelection":"magicroute"])
        XCTAssertNotNil(TSDateParser.parse("2026-01-02T03:04:05.123456789Z"))
        XCTAssertNotNil(TSDateParser.parse("2026-01-02T03:04:05Z"))
    }

    @MainActor
    func testSessionResetRejectsStaleResults() async throws {
        let state = AppState()
        state.activateDemoMode()
        let refresh = Task { await state.refreshOverview() }
        await Task.yield()
        state.selectProfile(.demo)
        await refresh.value
        XCTAssertTrue(state.devices.isEmpty)
        XCTAssertTrue(state.users.isEmpty)
        XCTAssertFalse(state.isRefreshingSummary)
        await state.refreshOverview()
        XCTAssertEqual(state.devices.count, MockData.sampleDevices.count)
        XCTAssertEqual(state.pendingDevicesCount, state.devices.count { !$0.isAuthorized })
    }

    func testInvalidatedSessionCannotSend() async throws {
        let api = makeClient { _ in XCTFail("Stale session"); return .init() }
        api.invalidate()
        do { _ = try await api.listUsers(); XCTFail() }
        catch is CancellationError {}
        XCTAssertTrue(Stub.calls.isEmpty)
    }

    func testListDoesNotRetainOneTimeSecrets() async throws {
        let api = makeClient { call in
            if call.path.hasSuffix("/keys") {
                return .init(body: #"{"keys":[{"id":"k1","key":"test-only","keyType":"federated"}]}"#)
            }
            return .init(body: #"{"webhooks":[{"endpointId":"w1","secret":"test-only"}]}"#)
        }
        let keys = try await api.listKeys()
        let webhooks = try await api.listWebhooks()
        XCTAssertNil(keys.first?.key)
        XCTAssertEqual(keys.first?.keyTypeLabel, "Federated")
        XCTAssertEqual(webhooks.first?.endpointId, "w1")
        XCTAssertNil(webhooks.first?.secret)
    }

    func testDNSRoundTrip() async throws {
        let api = makeClient { _ in .init(body: #"{"preferences":{"magicDNS":false,"overrideLocalDNS":true},"nameservers":[{"address":"1.1.1.1","useWithExitNode":true},{"address":"8.8.8.8","useWithExitNode":false}]}"#) }
        let snapshot = try await api.getDNSConfiguration()
        XCTAssertEqual(Stub.calls.map { $0.request.httpMethod }, ["GET"])
        try await api.setDNSConfiguration(snapshot)
        let call = try XCTUnwrap(Stub.calls.last)
        XCTAssertEqual(call.request.httpMethod, "POST")
        let payload = try JSONDecoder().decode(TSDNSConfiguration.self, from: Data(call.body.utf8))
        XCTAssertEqual(payload.preferences?.magicDNS, false)
        XCTAssertEqual(payload.preferences?.overrideLocalDNS, true)
        XCTAssertEqual(payload.nameservers?.map(\.useWithExitNode), [true, false])
    }
}
