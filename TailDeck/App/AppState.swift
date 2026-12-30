import SwiftUI
import Observation

enum MainTab: Hashable {
    case overview
    case devices
    case network
    case keys
    case admin
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
    let systemImage: String
}

@MainActor
@Observable
final class AppState {
    private static let profilesKey = "taildeck.profiles.v1"
    private static let activeProfileIdKey = "taildeck.activeProfileId.v1"
    private static let biometricLockKey = "taildeck.biometricLock.v1"
    private static let welcomeSplashKey = "taildeck.showWelcomeSplash.v1"

    var profiles: [TailnetProfile] = []
    var activeProfile: TailnetProfile?
    var selectedTab: MainTab = .overview

    var biometricLockEnabled: Bool {
        didSet { UserDefaults.standard.set(biometricLockEnabled, forKey: Self.biometricLockKey) }
    }
    var showWelcomeSplashOnLaunch: Bool {
        didSet { UserDefaults.standard.set(showWelcomeSplashOnLaunch, forKey: Self.welcomeSplashKey) }
    }
    var isShowingWelcome: Bool = false
    private(set) var isLocked = false
    private(set) var sessionID = UUID()
    private var authenticating = false
    private var deviceRevision = 0
    private var userRevision = 0
    private var serviceRevision = 0

    var toast: ToastMessage?
    var toastTask: Task<Void, Never>?

    // Shared reactive snapshot for Overview & cross-tab badges
    private(set) var devices: [TSDevice] = [] {
        didSet { counts = DeviceCounts(devices) }
    }
    private(set) var counts = DeviceCounts([])
    var services: [TSService] = []
    var users: [TSUser] = []
    var recentLogs: [TSConfigLogEntry] = []
    var isRefreshingSummary: Bool = false
    var lastError: String?

    private var currentClient: (any TailscaleAPIProtocol)?

    var api: any TailscaleAPIProtocol {
        if let currentClient { return currentClient }
        let client = makeClient(for: activeProfile)
        currentClient = client
        return client
    }

    init() {
        self.biometricLockEnabled = UserDefaults.standard.bool(forKey: Self.biometricLockKey)
        if UserDefaults.standard.object(forKey: Self.welcomeSplashKey) == nil {
            self.showWelcomeSplashOnLaunch = true
        } else {
            self.showWelcomeSplashOnLaunch = UserDefaults.standard.bool(forKey: Self.welcomeSplashKey)
        }
        self.isShowingWelcome = self.showWelcomeSplashOnLaunch
        loadProfiles()
        if biometricLockEnabled && activeProfile != nil {
            isLocked = true
        }
    }

    struct DeviceCounts {
        var pending = 0, routes = 0, online = 0, updates = 0, expiring = 0, routers = 0

        init(_ devices: [TSDevice]) {
            for device in devices {
                if !device.isAuthorized { pending += 1 }
                if !device.allAdvertisedRoutes.isEmpty { routers += 1; routes += device.pendingRoutes.count }
                if device.isOnline { online += 1 }
                if device.updateAvailable == true { updates += 1 }
                if device.isKeyExpiringSoon || device.isKeyExpired { expiring += 1 }
            }
        }
    }

    var pendingDevicesCount: Int { counts.pending }
    var pendingRoutesCount: Int { counts.routes }
    var onlineDevicesCount: Int { counts.online }
    var updatesAvailableCount: Int { counts.updates }
    var expiringSoonKeysCount: Int { counts.expiring }
    var pendingUsersCount: Int { users.count(where: \.isNeedsApproval) }

    var knownTags: [String] {
        var tags = Set<String>()
        for d in devices {
            for t in (d.tags ?? []) { tags.insert(t) }
        }
        for s in services {
            for t in (s.tags ?? []) { tags.insert(t) }
        }
        return tags.sorted()
    }

    private func makeClient(for profile: TailnetProfile?) -> any TailscaleAPIProtocol {
        guard let profile, !profile.isDemo else {
            return MockTailscaleClient()
        }
        let credential = isLocked ? nil : KeychainService.loadSecret(for: profile)
        return TailscaleAPIClient(profile: profile,
                                  apiKey: profile.authMethod == .apiKey ? credential : nil,
                                  oauthClientSecret: profile.authMethod == .oauth ? credential : nil)
    }

    func loadProfiles() {
        if let data = UserDefaults.standard.data(forKey: Self.profilesKey),
           let decoded = try? JSONDecoder().decode([TailnetProfile].self, from: data) {
            profiles = decoded
        }
        if let idStr = UserDefaults.standard.string(forKey: Self.activeProfileIdKey),
           let uuid = UUID(uuidString: idStr),
           let found = profiles.first(where: { $0.id == uuid }) {
            activeProfile = found
        } else {
            activeProfile = profiles.first
        }
    }

    private func persistProfiles() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: Self.profilesKey)
        }
        UserDefaults.standard.set(activeProfile?.id.uuidString, forKey: Self.activeProfileIdKey)
    }

    func activateDemoMode() {
        if !profiles.contains(where: { $0.isDemo }) {
            profiles.insert(.demo, at: 0)
        }
        selectProfile(.demo)
    }

    private func resetSession(preserveDemo: Bool = false) {
        (currentClient as? TailscaleAPIClient)?.invalidate()
        if !preserveDemo || activeProfile?.isDemo != true { currentClient = nil }
        sessionID = UUID()
        deviceRevision += 1
        userRevision += 1
        serviceRevision += 1
        isRefreshingSummary = false
        devices = []
        services = []
        users = []
        recentLogs = []
        toastTask?.cancel()
        toast = nil
        lastError = nil
    }

    func selectProfile(_ profile: TailnetProfile) {
        resetSession()
        activeProfile = profile
        selectedTab = .overview
        persistProfiles()
        // ContentView owns the single initial refresh for this session.
    }

    func saveProfile(_ profile: TailnetProfile, apiKey: String?, oauthSecret: String?) throws {
        guard !isLocked, !profile.isDemo, profile.apiEndpoint != nil else { throw TSAPIError.invalidURL }
        let old = profiles.first { $0.id == profile.id }
        let value = (profile.authMethod == .apiKey ? apiKey : oauthSecret) ?? ""
        if value.isEmpty {
            guard let old, profile.mayReuseCredential(from: old),
                  KeychainService.loadSecret(for: profile) != nil else { throw TSAPIError.missingCredentials }
        } else {
            guard KeychainService.saveSecret(value, for: profile) else { throw TSAPIError.keychain }
        }
        if let idx = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[idx] = profile
        } else {
            profiles.insert(profile, at: 0)
        }
        selectProfile(profile)
        if !KeychainService.deleteSecret(profileId: profile.id, kind: profile.authMethod == .apiKey ? .oauthClientSecret : .apiKey) {
            showToast("新凭据已保存，旧认证方式的凭据清理失败", isError: true)
        }
    }

    func deleteProfile(_ profile: TailnetProfile) {
        guard profile.isDemo || KeychainService.deleteAllSecrets(for: profile.id) else {
            showToast("无法删除 Keychain 凭据，已保留 Profile", isError: true)
            return
        }
        profiles.removeAll { $0.id == profile.id }
        if activeProfile?.id == profile.id {
            resetSession()
            activeProfile = profiles.first
            selectedTab = .overview
        }
        persistProfiles()
    }

    func refreshDevices() async {
        guard activeProfile != nil, !isLocked else { return }
        deviceRevision += 1
        let revision = deviceRevision
        do {
            let list = try await api.listDevices()
            guard revision == deviceRevision, !Task.isCancelled else { return }
            devices = list
            lastError = nil
        } catch {
            guard revision == deviceRevision, !(error is CancellationError) else { return }
            lastError = error.localizedDescription
            if !isRefreshingSummary { showToast(error.localizedDescription, isError: true) }
        }
    }

    func refreshUsers() async {
        userRevision += 1
        let revision = userRevision
        do {
            let list = try await api.listUsers()
            guard revision == userRevision, !Task.isCancelled else { return }
            users = list
        } catch {
            if revision == userRevision && !(error is CancellationError) { showToast(error.localizedDescription, isError: true) }
        }
    }

    func refreshServices() async {
        serviceRevision += 1
        let revision = serviceRevision
        do {
            let list = try await api.listServices()
            guard revision == serviceRevision, !Task.isCancelled else { return }
            services = list
        } catch {
            if revision == serviceRevision && !(error is CancellationError) { showToast(error.localizedDescription, isError: true) }
        }
    }

    func refreshOverview() async {
        guard activeProfile != nil, !isLocked, !isRefreshingSummary else { return }
        let session = sessionID
        let client = api
        let initialUsers = userRevision
        let initialServices = serviceRevision
        isRefreshingSummary = true
        defer { if session == sessionID { isRefreshingSummary = false } }
        let end = Date()
        async let serviceResult = try? client.listServices()
        async let userResult = try? client.listUsers()
        async let logs = try? client.getConfigurationLogs(start: end.addingTimeInterval(-86400 * 7), end: end)
        await refreshDevices()
        let (newServices, newUsers) = await (serviceResult, userResult)
        guard session == sessionID, !Task.isCancelled else { return }
        if initialServices == serviceRevision, let newServices { services = newServices }
        if initialUsers == userRevision, let newUsers { users = newUsers }
        if let latest = await logs, session == sessionID, !Task.isCancelled {
            recentLogs = Array(latest.prefix(6))
        }
    }

    func showToast(_ text: String, isError: Bool = false, systemImage: String? = nil) {
        toastTask?.cancel()
        let icon = systemImage ?? (isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) {
            toast = ToastMessage(text: text, isError: isError, systemImage: icon)
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(isError ? 3.2 : 2.1))
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.25)) {
                    toast = nil
                }
            }
        }
    }

    func copyToClipboard(_ value: String, label: String = "内容") {
        guard !isLocked else { return }
        UIPasteboard.general.setItems([["public.utf8-plain-text": value]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        showToast("已复制\(label)", systemImage: "doc.on.doc.fill")
    }

    func lockIfNeeded() {
        guard biometricLockEnabled, activeProfile != nil else { return }
        isLocked = true
        resetSession(preserveDemo: true)
    }

    func unlockIfNeeded() async {
        guard isLocked, !authenticating else { return }
        let session = sessionID
        authenticating = true
        defer { authenticating = false }
        guard await BiometricService.authenticate(), sessionID == session, !Task.isCancelled else { return }
        if activeProfile?.isDemo != true { currentClient = nil }
        isLocked = false
    }
}
