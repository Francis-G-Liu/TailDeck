import Foundation
import Security

enum KeychainService {
    private static let serviceName = "com.taildeck.console.credentials"

    enum SecretKind: String {
        case apiKey
        case oauthClientSecret
    }

    private static func accountKey(profileId: UUID, kind: SecretKind) -> String {
        "\(profileId.uuidString).\(kind.rawValue)"
    }

    private struct Credential: Codable {
        let endpoint: String
        let clientID: String?
        let value: String
    }

    private static func query(_ profile: TailnetProfile) -> [String: Any] {
        let kind: SecretKind = profile.authMethod == .apiKey ? .apiKey : .oauthClientSecret
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: accountKey(profileId: profile.id, kind: kind)
        ]
    }

    static func saveSecret(_ value: String, for profile: TailnetProfile) -> Bool {
        guard let endpoint = profile.apiEndpoint, !value.isEmpty, !profile.isDemo else { return false }
        let credential = Credential(endpoint: endpoint, clientID: profile.authMethod == .oauth ? profile.oauthClientId : nil, value: value)
        guard let data = try? JSONEncoder().encode(credential) else { return false }
        var match = query(profile)
        let attributes: [String: Any] = [
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: data
        ]
        let status = SecItemUpdate(match as CFDictionary, attributes as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        match.merge(attributes) { _, new in new }
        return SecItemAdd(match as CFDictionary, nil) == errSecSuccess
    }

    static func loadSecret(for profile: TailnetProfile) -> String? {
        guard !profile.isDemo, let endpoint = profile.apiEndpoint else { return nil }
        var match = query(profile)
        match[kSecReturnData as String] = true
        match[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(match as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        if let stored = try? JSONDecoder().decode(Credential.self, from: data) {
            guard stored.endpoint == endpoint,
                  stored.clientID == (profile.authMethod == .oauth ? profile.oauthClientId : nil) else { return nil }
            return stored.value
        }
        // Legacy plaintext records had no endpoint binding. Never forward them to a custom host.
        guard endpoint == "https://api.tailscale.com/api/v2",
              let legacy = String(data: data, encoding: .utf8),
              legacy.hasPrefix(profile.authMethod == .oauth ? "tskey-client-" : "tskey-api-"),
              saveSecret(legacy, for: profile) else { return nil }
        return legacy
    }

    static func deleteSecret(profileId: UUID, kind: SecretKind) -> Bool {
        let account = accountKey(profileId: profileId, kind: kind)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    static func deleteAllSecrets(for profileId: UUID) -> Bool {
        let key = deleteSecret(profileId: profileId, kind: .apiKey)
        let secret = deleteSecret(profileId: profileId, kind: .oauthClientSecret)
        return key && secret
    }
}
