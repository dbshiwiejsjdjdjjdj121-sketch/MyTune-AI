# 审计修复计划（Codex 审计 — 已做 / 待办）

基于 Codex 全量审计与 Phase 1–3 修复计划整理。用于第三版发布跟踪与后续迭代。

---

## Phase 1 — 安全热修（全部完成）

| # | 项 | 状态 | 说明 |
|---|----|------|------|
| 1 | 订阅权限制：syncSubscriptionStatus 不信任客户端 | ✅ | 服务端用 RevenueCat REST API 拉取 isPro/tier，Secret: REVENUECAT_SECRET_API_KEY |
| 2 | SSRF：generateSong 仅允许本 bucket /uploads/<uid>/ | ✅ | assertAllowedStorageAudioUrl(audioUrl, uid) |
| 3 | 停止 makePublic，仅 signed URL | ✅ | 移除所有 makePublic，getSongSignedUrl 失败抛错 |
| 4 | Webhook 签名：REPLICATE_WEBHOOK_SECRET 挂载 + 未配置硬失败 | ✅ | runWith 含该 secret，无 secret 时 503 |
| 5 | 测试脚本硬编码 token 移除 | ✅ | test-revenuecat-webhook.js 必须 AUTH_TOKEN |
| 6 | 日志中敏感信息脱敏 | ✅ | URL/token/签名/响应体不写日志 |

---

## Phase 2 — 可靠性修复（全部完成）

| # | 项 | 状态 | 说明 |
|---|----|------|------|
| 1 | 发布失败时配额回滚 | ✅ | publishMessage 失败时事务回滚配额并标记 song failed |
| 2 | 替换 auth 中的 fatalError | ✅ | randomNonceString throws；presentationAnchor 返回 fallback |
| 3 | 去除 Google 登录后重复调用 | ✅ | 单一路径：syncAuthState → loadUserData → syncAppUserID |
| 4 | completed/failed 幂等，避免重复副作用 | ✅ | finalizedSongIds + 首次终态后移除 listener |
| 5 | Replicate webhook 配额字段对齐 | ✅ | 使用 dailyQuotaReserved / freeQuotaUsed，弃用 quotaReserved 等 |
| 6 | 网络重试与错误分类 | ⏸️ | 未系统化；Transaction 重试与 Mureka 超时重试已存在 |
| 7 | 结构化错误码 | ✅ | 见 functions/ERROR_CODES.md；HttpsError code + details 已用 |

---

## 审计后补充（已完成）

| # | 项 | 状态 |
|---|----|------|
| 1 | Storage 规则 | ✅ storage.rules + firebase.json |
| 2 | 运行手册 | ✅ RUNBOOK.md（Webhook / 配额 / 订阅 / Storage） |
| 3 | Firestore：禁止更新时修改 userId | ✅ songs 的 update 规则要求 request.resource.data.userId == resource.data.userId |

---

## Phase 3 — 架构与测试（已完成）

| # | 项 | 状态 | 说明 |
|---|----|------|------|
| 1 | 拆分 index.ts 为多模块 | ✅ | 已拆出 `security.ts`、`callableErrors.ts`、`quotaRollback.ts`、`subscriptions.ts`、`retry.ts`、`geminiQueue.ts`、`quota.ts`、`revenueCatWebhook.ts` |
| 2 | 统一/移除 Replicate 旧路径 | ✅ | 保留 LEGACY；Replicate webhook 保留以兼容既有回调 |
| 3 | 配置迁至 env/xcconfig | ✅ | `Secrets.xcconfig.example`、`MyTune-Secrets.debug/release.xcconfig`、Swift 从 Info.plist 读取 REVENUECAT_PUBLIC_API_KEY |
| 4 | 自动化测试（Functions） | ✅ | `npm run test`：共 25 条（security、callableErrors、quota、quotaRollback、retry、revenueCatWebhook、subscriptions）；见 `functions/test/README.md` |
| 5 | 安全 CI（secret 扫描、lint） | ✅ | `scripts/lint-security.sh` + `.github/workflows/ci.yml`（push/PR 时运行） |
| 6 | REMEDIATION_PLAN 跟踪 | ✅ | 本文档 |
| 7 | JSON.parse 加固 | ✅ | Gemini 与 Replicate webhook 的 JSON.parse 已包 try-catch，异常时抛错或 400 |

### Phase 3 测试用例（已实现）

- **配额状态机**：quota.test.cjs（免费消耗、订阅每日重置、reserved 计入限制）
- **retry / revenueCatWebhook**：retry.test.cjs、revenueCatWebhook.test.cjs
- **E2E 模拟器 / iOS**：未实现（可选，需 Firestore 模拟器或真机）

---

## 部署与密钥

- **部署**：`./deploy-with-proxy.sh` 或 `firebase deploy`（代理见脚本）。
- **Secret 必设**：REVENUECAT_SECRET_API_KEY；其余见 DEPLOY_SECRETS.md。
- **发布前**：建议轮换曾在聊天中暴露的 RevenueCat Secret，并重新 `firebase functions:secrets:set`。

---

## 版本与更新

- 文档对应修复完成时间点：第三版发布前。
- 后续大版本或架构变更后可再跑一次针对性审计（改动的 Functions + iOS 关键路径）。
