# TailDeck — iPhone 版 Tailscale 纯 API 控制台

原生 SwiftUI（**iOS 26+ Liquid Glass 液态玻璃**）打造的 Tailscale API v2 移动端控制台。定位为**纯控制面管理工具**，不承担本机 VPN / 内网连接流量。

## 特性亮点
- **Liquid Glass 原生视觉**：基于 iOS 26/27 原生 `.glassEffect`、`GlassEffectContainer`、`.buttonStyle(.glass / .glassProminent)`、`.tabBarMinimizeBehavior(.onScrollDown)`。
- **Tailscale API v2（14 大资源域，83 种方法与路径组合，详见 [API 审计](API_AUDIT.md)）**：
  1. 设备管理（列表/详情/授权/重命名/改 IPv4/标签/密钥永不过期/立即过期/删除）
  2. 子网路由与 Exit Node 审批（单设备 + 跨设备汇总视图）
  3. **Services (TailVIP)** CRUD 与 Host 节点审批
  4. **Apps (App Connectors)** 可视化管理（读写 ACL `nodeAttrs["tailscale.com/app-connectors"]` + 校验 + ETag 防冲突）
  5. 设备姿态（单设备 `custom:*` 属性 CRUD + 第三方 Posture 集成列表、新建和删除）
  6. 设备分享邀请（创建/复制/撤销/接受）
  7. DNS 完整配置（MagicDNS、全局 NS、Search Paths、Split DNS、`dns/configuration`）
  8. ACL HuJSON 编辑器（在线校验、规则预览、`If-Match` ETag 安全保存）
  9. Auth Keys（一次性明文复制/吊销）+ OAuth Clients & 联邦身份管理
  10. 成员管理（审批/停用/恢复/改角色/删除）+ 用户邀请
  11. Tailnet 全局设置与组织联系人
  12. Webhooks（列表、新建、删除、测试推送、轮换 Secret）
  13. 配置审计日志、网络流量日志、**Log Streaming**（S3/GCS/Splunk/Datadog 等）与 **AWS External ID**
  14. 组织 **API-only Tailnets**（列出、创建隔离网络并一键存为 Profile、删除）
- **安全与多环境**：OAuth 2.0 Client Credentials 自动续签（推荐）或 API Access Token、凭据仅存 iOS **Keychain**、可选 **Face ID / Touch ID** 锁定、多 Tailnet Profile 切换、内置 **Demo 演示模式**。

## 运行步骤

### 方式一：Zeus / AltStore / SideStore / Feather 源安装（推荐）
在 Zeus → **Sources（源）** 添加以下源地址（兼容 AltStore / SideStore / Feather）：

```text
https://raw.githubusercontent.com/Francis-G-Liu/TailDeck/main/apps.json
```

或直接前往 [GitHub Releases](https://github.com/Francis-G-Liu/TailDeck/releases) 下载未签名 `TailDeck.ipa` 自签安装（需 iOS 26.0+）。

### 方式二：自行打包 IPA / Xcode 编译

```bash
./build-ipa.sh Release
# 或生成工程在 Xcode 中运行
xcodegen generate
open TailDeck.xcodeproj
```

在 Xcode 中选择你的 Development Team，真机或模拟器运行即可。首次打开可直接点击「进入演示模式体验」，或在「添加 Tailnet」中填入 OAuth Client ID / Secret（或 `tskey-api-...`）。

## 权限与升级
优先使用只读 OAuth Scope。总览按需使用 `devices:core:read`、`services:read`、`users:read` 和 `logs:configuration:read`。写权限按操作单独分配。创建成员或设备邀请需要用户拥有的 API Token。详情见 [Tailscale API](https://tailscale.com/api)。

只向可信 HTTPS 地址提交凭据。旧自定义 API 地址的凭据需要重新输入。应用内复制按钮仅在本设备保留剪贴板内容 2 分钟。开启锁定后，进入后台会关闭当前编辑页，请先保存草稿和一次性密钥。

## 验证
运行 `xcodegen generate` 后，在 Xcode 选择 TailDeck Scheme，按 ⌘U 运行独立模拟器测试。接口清单的检查方法见 [API 审计](API_AUDIT.md)。
