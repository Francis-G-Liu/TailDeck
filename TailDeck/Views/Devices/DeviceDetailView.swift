import SwiftUI

struct DeviceDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let deviceId: String
    @State var device: TSDevice

    @State private var routes = TSDeviceRoutes()
    @State private var attributes: [String: JSONValue] = [:]
    @State private var invites: [TSDeviceInvite] = []

    @State private var showRenameAlert = false
    @State private var newNameText = ""
    @State private var showIPAlert = false
    @State private var newIPText = ""
    @State private var showAddTagAlert = false
    @State private var newTagText = "tag:"
    @State private var showAddAttrSheet = false
    @State private var showCreateInviteSheet = false
    @State private var showDeleteConfirm = false
    @State private var showExpireConfirm = false
    @State private var isWorking = false

    init(deviceId: String, initialDevice: TSDevice) {
        self.deviceId = deviceId
        self._device = State(initialValue: initialDevice)
    }

    var body: some View {
        ZStack {
            LiquidBackdrop()

            ScrollView {
                VStack(spacing: 14) {
                    heroCard
                    networkAddressesCard
                    DevicePingCard(device: device)
                    controlsCard
                    routesCard.disabled(isWorking)
                    tagsCard
                    postureAttributesCard
                    deviceInvitesCard
                    metaCard
                    dangerZoneCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .refreshable { await loadAll() }
        }
        .navigationTitle(device.shortName)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadAll() }
        .alert("重命名设备", isPresented: $showRenameAlert) {
            TextField("新名称（不含或含域名均可）", text: $newNameText)
                .textInputAutocapitalization(.never)
            Button("取消", role: .cancel) {}
            Button("保存") { Task { await renameDevice() } }
        }
        .alert("修改静态 IPv4", isPresented: $showIPAlert) {
            TextField("100.x.y.z", text: $newIPText)
                .keyboardType(.decimalPad)
            Button("取消", role: .cancel) {}
            Button("保存") { Task { await updateIPv4() } }
        }
        .alert("添加 ACL 标签", isPresented: $showAddTagAlert) {
            TextField("例如 tag:server", text: $newTagText)
                .textInputAutocapitalization(.never)
            Button("取消", role: .cancel) {}
            Button("添加") { Task { await addTag() } }
        }
        .alert("立即过期密钥？", isPresented: $showExpireConfirm) {
            Button("取消", role: .cancel) {}
            Button("立即过期", role: .destructive) { Task { await expireKeyNow() } }
        } message: {
            Text("该设备将被强制要求重新认证才能继续连接 Tailnet。")
        }
        .alert("永久删除设备？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { Task { await deleteDevice() } }
        } message: {
            Text("此操作不可撤销，设备 \(device.name) 将立即从 Tailnet 移除。")
        }
        .sheet(isPresented: $showAddAttrSheet) {
            AddDeviceAttributeSheet { key, req in
                await setAttribute(key: key, request: req)
            }
        }
        .sheet(isPresented: $showCreateInviteSheet) {
            CreateDeviceInviteSheet(deviceId: device.id) {
                await loadInvites()
            }
        }
    }

    private var heroCard: some View {
        GlassCard(cornerRadius: 24, padding: 16, tint: device.isOnline ? .green.opacity(0.08) : nil) {
            HStack(spacing: 14) {
                Image(systemName: device.osSymbolName)
                    .font(.largeTitle)
                    .foregroundStyle(device.isOnline ? Color.accentColor : .secondary)
                    .frame(width: 58, height: 58)
                    .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    Text(device.shortName)
                        .font(.title3.bold())
                    Text(device.name)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        StatusBadge(text: device.isOnline ? "在线" : "离线", color: device.isOnline ? .green : .gray, systemImage: "circle.fill")
                        StatusBadge(text: device.isAuthorized ? "已授权" : "待审批", color: device.isAuthorized ? .blue : .orange)
                    }
                }
                Spacer()
            }
        }
    }

    private var networkAddressesCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("地址与连接信息")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                if let ipv4 = device.ipv4 {
                    CopyableValueRow(label: "IPv4", value: ipv4)
                }
                if let ipv6 = device.ipv6 {
                    CopyableValueRow(label: "IPv6", value: ipv6)
                }
                CopyableValueRow(label: "MagicDNS", value: device.name)
                if let derp = device.clientConnectivity?.derp, !derp.isEmpty {
                    HStack {
                        Text("首选 DERP")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        let lat = device.clientConnectivity?.latency?[derp]?.latencyMs
                        Text(lat.map { "\(derp.uppercased()) · \(String(format: "%.1f", $0)) ms" } ?? derp.uppercased())
                            .font(.subheadline.monospaced())
                    }
                }
            }
        }
    }

    private var controlsCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text("核心控制")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                if !device.isAuthorized {
                    Button {
                        Task { await setAuthorized(true) }
                    } label: {
                        Label("批准设备加入 Tailnet", systemImage: "checkmark.shield.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                }

                Toggle("密钥永不过期", isOn: Binding(
                    get: { device.keyExpiryDisabled == true },
                    set: { val in Task { await setKeyExpiryDisabled(val) } }
                ))
                .font(.subheadline)

                Divider().opacity(0.4)

                HStack(spacing: 10) {
                    Button {
                        newNameText = device.shortName
                        showRenameAlert = true
                    } label: {
                        Label("重命名", systemImage: "pencil")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)

                    Button {
                        newIPText = device.ipv4 ?? ""
                        showIPAlert = true
                    } label: {
                        Label("改 IPv4", systemImage: "number")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }

                HStack(spacing: 10) {
                    Button {
                        showExpireConfirm = true
                    } label: {
                        Label("立即过期密钥", systemImage: "clock.badge.exclamationmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)

                    Button {
                        Task { await setAuthorized(!device.isAuthorized) }
                    } label: {
                        Label(device.isAuthorized ? "撤销授权" : "恢复授权", systemImage: device.isAuthorized ? "hand.raised" : "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
            }
        }
    }

    private var routesCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("子网路由 & Exit Node")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    let pending = routes.advertisedRoutes.filter { !routes.enabledRoutes.contains($0) }.count
                    if pending > 0 {
                        StatusBadge(text: "\(pending) 待审批", color: .orange)
                    }
                }

                if routes.advertisedRoutes.isEmpty {
                    Text("该设备暂未通告子网路由或 Exit Node。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    let hasExit = routes.advertisedRoutes.contains("0.0.0.0/0") || routes.advertisedRoutes.contains("::/0")
                    if hasExit {
                        let exitOn = routes.enabledRoutes.contains("0.0.0.0/0") || routes.enabledRoutes.contains("::/0")
                        Toggle(isOn: Binding(
                            get: { exitOn },
                            set: { on in Task { await toggleExitNode(on) } }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Exit Node（全局出口节点）")
                                    .font(.subheadline.weight(.medium))
                                Text("0.0.0.0/0 · ::/0")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    let subnets = routes.advertisedRoutes.filter { $0 != "0.0.0.0/0" && $0 != "::/0" }
                    ForEach(subnets, id: \.self) { cidr in
                        Toggle(isOn: Binding(
                            get: { routes.enabledRoutes.contains(cidr) },
                            set: { on in Task { await toggleRoute(cidr, enabled: on) } }
                        )) {
                            Text(cidr)
                                .font(.subheadline.monospaced())
                        }
                    }
                }
            }
        }
    }

    private var tagsCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("ACL 标签")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        newTagText = "tag:"
                        showAddTagAlert = true
                    } label: {
                        Label("添加", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }

                let tags = device.tags ?? []
                if tags.isEmpty {
                    Text("未绑定 tag（按用户身份应用 ACL 策略）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    FlowTagsWrap(tags: tags) { tag in
                        Task { await removeTag(tag) }
                    }
                }
            }
        }
    }

    private var postureAttributesCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("姿态属性 (Posture)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        showAddAttrSheet = true
                    } label: {
                        Label("新增 custom:", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }

                if attributes.isEmpty {
                    Text("暂无姿态属性。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    let attributeKeys = attributes.keys.sorted()
                    ForEach(attributeKeys, id: \.self) { key in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(key)
                                    .font(.caption.monospaced().weight(.semibold))
                                Text(attributes[key]?.displayString ?? "-")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if key.hasPrefix("custom:") {
                                Button(role: .destructive) {
                                    Task { await deleteAttribute(key: key) }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if key != attributeKeys.last {
                            Divider().opacity(0.35)
                        }
                    }
                }
            }
        }
    }

    private var deviceInvitesCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("设备分享邀请")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        showCreateInviteSheet = true
                    } label: {
                        Label("分享设备", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }

                if invites.isEmpty {
                    Text("当前没有外部分享链接。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(invites) { inv in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(inv.email ?? "公开分享链接")
                                    .font(.subheadline.weight(.medium))
                                HStack(spacing: 6) {
                                    if inv.allowExitNode == true {
                                        StatusBadge(text: "含 Exit Node", color: .purple)
                                    }
                                    if inv.multiUse == true {
                                        StatusBadge(text: "多次使用", color: .blue)
                                    }
                                    StatusBadge(text: inv.accepted == true ? "已接受" : "待接受", color: inv.accepted == true ? .green : .orange)
                                }
                            }
                            Spacer()
                            if let url = inv.inviteUrl {
                                Button {
                                    appState.copyToClipboard(url, label: "分享链接")
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                            }
                            Button(role: .destructive) {
                                Task { await deleteInvite(inv.id) }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var metaCard: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("设备元数据")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                infoRow("所有者", device.user ?? "-")
                infoRow("系统 / 版本", "\(device.osDisplayName) · \(device.clientVersion ?? "-")")
                infoRow("节点 ID", device.nodeId ?? device.id, mono: true)
                infoRow("最后在线", TSDateParser.relativeString(from: device.lastSeenDate))
                infoRow("创建时间", TSDateParser.shortDateTime(from: device.createdDate))
                infoRow("密钥过期", device.keyExpiryDisabled == true ? "永不过期" : TSDateParser.shortDateTime(from: device.expiresDate))
                if let lockKey = device.tailnetLockKey, !lockKey.isEmpty {
                    CopyableValueRow(label: "Tailnet Lock", value: lockKey)
                }
            }
        }
    }

    private var dangerZoneCard: some View {
        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            Label("从 Tailnet 永久删除此设备", systemImage: "trash.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glass)
        .tint(.red)
    }

    private func infoRow(_ label: String, _ value: String, mono: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(mono ? .caption.monospaced() : .subheadline)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }

    // MARK: - Actions

    private func loadAll() async {
        let client = appState.api
        async let dTask = try? client.getDevice(id: deviceId)
        async let rTask = try? client.getDeviceRoutes(id: deviceId)
        async let aTask = try? client.getDeviceAttributes(id: deviceId)
        async let iTask = try? client.listDeviceInvites(deviceId: deviceId)

        let (d, r, a, i) = await (dTask, rTask, aTask, iTask)
        if let d { device = d }
        if let r { routes = r }
        if let a { attributes = a }
        if let i { invites = i }
    }

    private func loadInvites() async {
        if let i = try? await appState.api.listDeviceInvites(deviceId: deviceId) {
            invites = i
        }
    }

    private func setAuthorized(_ authorized: Bool) async {
        do {
            try await appState.api.setDeviceAuthorized(id: deviceId, authorized: authorized)
            device.authorized = authorized
            appState.showToast(authorized ? "设备已授权" : "已撤销授权")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func setKeyExpiryDisabled(_ disabled: Bool) async {
        do {
            try await appState.api.setDeviceKeyExpiryDisabled(id: deviceId, disabled: disabled)
            device.keyExpiryDisabled = disabled
            appState.showToast(disabled ? "已关闭密钥过期" : "已开启密钥过期")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func expireKeyNow() async {
        do {
            try await appState.api.expireDeviceKey(id: deviceId)
            appState.showToast("已强制过期密钥")
            await appState.refreshDevices()
            if let updated = appState.devices.first(where: { $0.id == deviceId }) { device = updated }
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func renameDevice() async {
        let trimmed = newNameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try await appState.api.renameDevice(id: deviceId, name: trimmed)
            appState.showToast("设备已重命名")
            await appState.refreshDevices()
            if let updated = appState.devices.first(where: { $0.id == deviceId }) { device = updated }
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func updateIPv4() async {
        let trimmed = newIPText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try await appState.api.setDeviceIPv4(id: deviceId, ipv4: trimmed)
            appState.showToast("IPv4 已更新为 \(trimmed)")
            await appState.refreshDevices()
            if let updated = appState.devices.first(where: { $0.id == deviceId }) { device = updated }
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func addTag() async {
        var tag = newTagText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return }
        if !tag.hasPrefix("tag:") { tag = "tag:\(tag)" }
        var tags = device.tags ?? []
        if !tags.contains(tag) { tags.append(tag) }
        do {
            try await appState.api.setDeviceTags(id: deviceId, tags: tags)
            device.tags = tags
            appState.showToast("已添加 \(tag)")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func removeTag(_ tag: String) async {
        let tags = (device.tags ?? []).filter { $0 != tag }
        do {
            try await appState.api.setDeviceTags(id: deviceId, tags: tags)
            device.tags = tags
            appState.showToast("已移除 \(tag)")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func toggleExitNode(_ on: Bool) async {
        var next = Set(routes.enabledRoutes)
        let exitSet: Set<String> = ["0.0.0.0/0", "::/0"]
        if on {
            for r in routes.advertisedRoutes where exitSet.contains(r) { next.insert(r) }
        } else {
            next.subtract(exitSet)
        }
        await saveRoutes(Array(next).sorted())
    }

    private func toggleRoute(_ cidr: String, enabled: Bool) async {
        var next = Set(routes.enabledRoutes)
        if enabled { next.insert(cidr) } else { next.remove(cidr) }
        await saveRoutes(Array(next).sorted())
    }

    private func saveRoutes(_ newRoutes: [String]) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            routes = try await appState.api.setDeviceRoutes(id: deviceId, routes: newRoutes)
            device.enabledRoutes = routes.enabledRoutes
            appState.showToast("路由配置已保存")
            await appState.refreshDevices()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func setAttribute(key: String, request: TSDeviceAttributeRequest) async {
        do {
            try await appState.api.setDeviceAttribute(id: deviceId, key: key, request: request)
            appState.showToast("已设置属性 \(key)")
            if let a = try? await appState.api.getDeviceAttributes(id: deviceId) {
                attributes = a
            }
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func deleteAttribute(key: String) async {
        do {
            try await appState.api.deleteDeviceAttribute(id: deviceId, key: key)
            attributes.removeValue(forKey: key)
            appState.showToast("已删除 \(key)")
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func deleteInvite(_ id: String) async {
        do {
            try await appState.api.deleteDeviceInvite(id: id)
            invites.removeAll { $0.id == id }
            appState.showToast("已撤销分享链接")
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func deleteDevice() async {
        do {
            try await appState.api.deleteDevice(id: deviceId)
            appState.showToast("已删除 \(device.shortName)")
            await appState.refreshDevices()
            dismiss()
        } catch {
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}

private struct FlowTagsWrap: View {
    let tags: [String]
    let onRemove: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                TagChip(tag: tag) { onRemove(tag) }
            }
        }
    }
}

private struct AddDeviceAttributeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (String, TSDeviceAttributeRequest) async -> Void

    @State private var keyName = "custom:"
    @State private var valueText = ""
    @State private var valueType = 0 // 0=string, 1=number, 2=bool
    @State private var boolValue = true
    @State private var comment = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("自定义属性键名") {
                    TextField("custom:env", text: $keyName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                }
                Section("值") {
                    Picker("类型", selection: $valueType) {
                        Text("字符串").tag(0)
                        Text("数值").tag(1)
                        Text("布尔").tag(2)
                    }
                    .pickerStyle(.segmented)
                    if valueType == 2 {
                        Toggle("值", isOn: $boolValue)
                    } else {
                        TextField("输入值", text: $valueText)
                            .textInputAutocapitalization(.never)
                    }
                    TextField("备注（可选）", text: $comment)
                }
            }
            .navigationTitle("新增姿态属性")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let k = keyName.hasPrefix("custom:") ? keyName : "custom:\(keyName)"
                        let val: JSONValue = {
                            switch valueType {
                            case 1: return .number(Double(valueText) ?? 0)
                            case 2: return .bool(boolValue)
                            default: return .string(valueText)
                            }
                        }()
                        let req = TSDeviceAttributeRequest(value: val, expiry: nil, comment: comment.isEmpty ? nil : comment)
                        Task {
                            await onSave(k, req)
                            dismiss()
                        }
                    }
                    .disabled(keyName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

struct CreateDeviceInviteSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let deviceId: String
    let onCreated: () async -> Void

    @State private var email = ""
    @State private var multiUse = false
    @State private var allowExitNode = false
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                Section("分享选项") {
                    TextField("指定邮箱（留空生成公开链接）", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    Toggle("允许多人使用 (multiUse)", isOn: $multiUse)
                    Toggle("允许作为 Exit Node 分享", isOn: $allowExitNode)
                }
            }
            .navigationTitle("创建设备分享")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        Task {
                            isSaving = true
                            defer { isSaving = false }
                            do {
                                let req = TSCreateDeviceInviteRequest(
                                    email: email.trimmingCharacters(in: .whitespaces).isEmpty ? nil : email.trimmingCharacters(in: .whitespaces),
                                    multiUse: multiUse,
                                    allowExitNode: allowExitNode
                                )
                                let inv = try await appState.api.createDeviceInvite(deviceId: deviceId, req)
                                if let url = inv.inviteUrl {
                                    appState.copyToClipboard(url, label: "分享链接")
                                } else {
                                    appState.showToast("已创建分享邀请")
                                }
                                await onCreated()
                                dismiss()
                            } catch {
                                appState.showToast(error.localizedDescription, isError: true)
                            }
                        }
                    }
                    .disabled(isSaving)
                }
            }
        }
    }
}
