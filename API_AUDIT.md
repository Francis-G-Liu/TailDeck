# TailDeck 控制面审计

2026-12-30 · Xcode 27.3 · iOS 27.3 SDK · 最低 iOS 26.0

## 范围与结论

工作区没有 implementation_plan.md。以 14 个业务域的源码、[官方 API 文档](https://tailscale.com/api) 和本次下载的 [OpenAPI v2 规范](https://api.tailscale.com/api/v2?outputOpenapiSchema=true) 为准。规范可能更新，后续复查的分母可能变化。

协议层有 81 个方法，真实客户端和 Demo 均实现该协议。DNS 快照用四个请求，Auth Key 和信任凭据创建共用相同路径。总计 84 个请求调用点，对应规范中 93 种操作的 83 种。另有 OAuth 换票。清单统计客户端实现，部分方法没有独立 UI 入口。路径与 HTTP 方法逐项静态核对，关键请求体和响应另做模拟测试。未使用生产凭据，未读写真实网络。

## 本次重点修复

| 业务域 | 发现与处理 |
| --- | --- |
| 设备 | 详情请求带 fields=all，避免默认字段覆盖连通性信息。缺失 ID 不再随机生成。 |
| 路由 | 保存期间阻止同一视图重复提交，路由变更只刷新设备。 |
| Services | 识别 hosts、stableNodeID、approvalLevel、configured 和自动批准。 |
| Apps | 仅重写 nodeAttrs，保留其他权限、同级应用和未知字段，处理注释和字符串内的逗号。 |
| Posture | 修改与删除改用独立资源路径，修正提供商和 lastSync。 |
| 设备分享 | 创建请求与响应均为数组，空返回报错。 |
| DNS | 加载不触发 MagicDNS 写入。仅在统一接口返回 404 时回退。统一配置保存前重读比对，保留各解析器的出口标志。 |
| ACL | 预览携带当前草稿。保存前在线校验，缺失 ETag 或通配条件时拒绝覆盖，保留 412 冲突。 |
| 凭据 | 根据 keyType 区分信任凭据，列表移除一次性明文。新 Auth Key 默认不预授权，新 OAuth 凭据默认设备只读。 |
| 成员与邀请 | 重发、撤销失败不再显示成功。创建成员或设备邀请需要用户拥有的 Token。 |
| 设置与联系人 | PATCH 仅发送改动项，避免同时提交互斥的路由选项。分别读取设置与联系人。 |
| Webhooks | 修正 webhooks 外层字段和订阅事件，列表隐藏 URL 路径与查询参数。 |
| 日志和 AWS | 流量协议按字符串解析，PUT 日志流和验证信任策略兼容空成功响应，切换目标时清除旧配置。 |
| 组织网络 | 识别 cursor、createdAt、alreadyExists。删除要求输入 ID，使用目标网络专属令牌，禁止以 '-' 为目标。Demo 不将虚构密钥保存为真实 Profile。 |

## 安全边界与升级影响

- 认证不可用时保持锁定。开启应用锁后进入后台会重建会话，未保存的草稿与一次性密钥页面会关闭。应用锁使用系统设备所有者认证，允许系统密码回退。Keychain 采用[本机解锁时可访问](https://developer.apple.com/documentation/security/ksecattraccessiblewhenunlockedthisdeviceonly)的保护级别，未为每次读取单独要求生物识别。
- 只接受 HTTPS。临时会话禁用缓存、Cookie、自动凭据存储与重定向。凭据绑定 API 地址和认证信息。旧版官方地址的标准前缀密钥首次使用时迁移。自建代理需重新输入凭据，手动配置的代理仍须可信。
- 剪贴板只在本机保留 120 秒。Webhook 创建和轮换仍会自动复制 Secret。401 清除对应缓存，不自动重放写入。
- 组织列表可能包含原始网络，接口没有可靠的 API-only 标识。删除前需确认网络身份。当前删除流程使用具备所需权限的父网络 OAuth 客户端，详见[组织网络说明](https://tailscale.com/docs/features/tailnets-api)。
- DNS 重读比对无法消除比对与写入之间的并发修改风险。Apps 编辑会重新格式化 nodeAttrs 并移除该数组内部的注释。大范围日志仍整包解码。GCS 字段存在于本次规范，但 destinationType 枚举未列出 gcs，保留既有入口，需实际环境验证。
- 真机 Face ID、旧 Keychain 数据迁移、实际 OAuth 权限和服务端响应差异均需后续真机或隔离测试网络验证。

## 性能与测试

| 场景 | 调整前 | 调整后 |
| --- | --- | --- |
| 总览首轮业务请求 | 5，设备完成后再请求其他数据 | 4，并行请求，凭据列表按需加载 |
| 日志页首次进入 | 3，审计、流量和流配置串行 | 1，只请求当前分类 |
| 重命名或改 IPv4 成功后的刷新 | 4 个详情请求和 5 个总览请求 | 1 个设备列表请求 |
| OAuth 并发冷启动 | 多个调用可能分别换票 | 20 个并发模拟请求共 1 次换票 |

前三行由调用链统计，不计 OAuth 和失败回退。未进行真机耗时、内存或功耗基准测试。设备筛选计数随快照更新，日志视图延迟构建，日期格式器复用。用 Xcode 的 TailDeck Scheme 运行独立 XCTest 测试。测试代码见 [ControlPlaneTests.swift](TailDeckTests/ControlPlaneTests.swift)。

## 最终验证

- XcodeGen 重新生成项目后，iPhone 17e 模拟器（iOS 26.5）独立测试 12 项全部通过。
- 未签名 iOS Release 构建通过。应用目标已明确指定 iPhone，产物 UIDeviceFamily 为 [1]。仅有未链接 AppIntents 的元数据提取提示，本项目不提供 Shortcuts。
- 以上结果不代表已完成签名、真机安装或真实 Tailnet 联调。

## 接口复查

下载公开规范为 openapi.yaml，安装 PyYAML 后执行 `python3 Tools/check_routes.py openapi.yaml`。脚本按 Swift 字面量模板归一化路径参数，核对方法与路径，不推断业务语义。

### 未接入的 10 项操作

OAuth Apps 与当前通过 keys 管理的 OAuth Client 分属不同资源。

```text
DELETE /tailnet/{tailnet}/oauth-apps/{appId}
GET /posture/integrations/{id}
GET /tailnet/{tailnet}/logging/{logType}/stream/status
GET /tailnet/{tailnet}/oauth-apps
GET /tailnet/{tailnet}/oauth-apps/{appId}
GET /user-invites/{userInviteId}
PATCH /tailnet/{tailnet}/device-attributes
PATCH /tailnet/{tailnet}/dns/split-dns
POST /tailnet/{tailnet}/oauth-apps
PUT /tailnet/{tailnet}/oauth-apps/{appId}
```

### 已核对的 83 项操作

```text
POST /device-invites/-/accept
GET /device-invites/{deviceInviteId}
DELETE /device-invites/{deviceInviteId}
POST /device-invites/{deviceInviteId}/resend
GET /device/{deviceId}
DELETE /device/{deviceId}
GET /device/{deviceId}/attributes
POST /device/{deviceId}/attributes/{attributeKey}
DELETE /device/{deviceId}/attributes/{attributeKey}
POST /device/{deviceId}/authorized
GET /device/{deviceId}/device-invites
POST /device/{deviceId}/device-invites
POST /device/{deviceId}/expire
POST /device/{deviceId}/ip
POST /device/{deviceId}/key
POST /device/{deviceId}/name
GET /device/{deviceId}/routes
POST /device/{deviceId}/routes
POST /device/{deviceId}/tags
POST /organizations/{organization}/tailnets
GET /organizations/{organization}/tailnets
PATCH /posture/integrations/{id}
DELETE /posture/integrations/{id}
DELETE /tailnet/{tailnet}
POST /tailnet/{tailnet}/acl
GET /tailnet/{tailnet}/acl
POST /tailnet/{tailnet}/acl/preview
POST /tailnet/{tailnet}/acl/validate
POST /tailnet/{tailnet}/aws-external-id
POST /tailnet/{tailnet}/aws-external-id/{id}/validate-aws-trust-policy
GET /tailnet/{tailnet}/contacts
PATCH /tailnet/{tailnet}/contacts/{contactType}
POST /tailnet/{tailnet}/contacts/{contactType}/resend-verification-email
GET /tailnet/{tailnet}/devices
GET /tailnet/{tailnet}/dns/configuration
POST /tailnet/{tailnet}/dns/configuration
POST /tailnet/{tailnet}/dns/nameservers
GET /tailnet/{tailnet}/dns/nameservers
GET /tailnet/{tailnet}/dns/preferences
POST /tailnet/{tailnet}/dns/preferences
POST /tailnet/{tailnet}/dns/searchpaths
GET /tailnet/{tailnet}/dns/searchpaths
GET /tailnet/{tailnet}/dns/split-dns
PUT /tailnet/{tailnet}/dns/split-dns
GET /tailnet/{tailnet}/keys
POST /tailnet/{tailnet}/keys
DELETE /tailnet/{tailnet}/keys/{keyId}
GET /tailnet/{tailnet}/keys/{keyId}
PUT /tailnet/{tailnet}/keys/{keyId}
GET /tailnet/{tailnet}/logging/configuration
GET /tailnet/{tailnet}/logging/network
DELETE /tailnet/{tailnet}/logging/{logType}/stream
GET /tailnet/{tailnet}/logging/{logType}/stream
PUT /tailnet/{tailnet}/logging/{logType}/stream
GET /tailnet/{tailnet}/posture/integrations
POST /tailnet/{tailnet}/posture/integrations
GET /tailnet/{tailnet}/services
GET /tailnet/{tailnet}/services/{serviceName}
PUT /tailnet/{tailnet}/services/{serviceName}
DELETE /tailnet/{tailnet}/services/{serviceName}
POST /tailnet/{tailnet}/services/{serviceName}/device/{deviceId}/approved
GET /tailnet/{tailnet}/services/{serviceName}/device/{deviceId}/approved
GET /tailnet/{tailnet}/services/{serviceName}/devices
PATCH /tailnet/{tailnet}/settings
GET /tailnet/{tailnet}/settings
GET /tailnet/{tailnet}/user-invites
POST /tailnet/{tailnet}/user-invites
GET /tailnet/{tailnet}/users
GET /tailnet/{tailnet}/webhooks
POST /tailnet/{tailnet}/webhooks
DELETE /user-invites/{userInviteId}
POST /user-invites/{userInviteId}/resend
GET /users/{userId}
POST /users/{userId}/approve
POST /users/{userId}/delete
POST /users/{userId}/restore
POST /users/{userId}/role
POST /users/{userId}/suspend
GET /webhooks/{endpointId}
DELETE /webhooks/{endpointId}
PATCH /webhooks/{endpointId}
POST /webhooks/{endpointId}/rotate
POST /webhooks/{endpointId}/test
```
