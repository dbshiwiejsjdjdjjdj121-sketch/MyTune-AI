# Hello Lyra / MyTune AI — 运行手册（Runbook）

本文档用于排查与处理常见线上问题：Webhook 失败、配额异常、订阅状态不同步。  
建议与 [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md) 和 Firebase / RevenueCat 控制台配合使用。

---

## 1. Webhook 失败（Replicate / RevenueCat）

### 1.1 现象

- 用户反馈「歌曲一直转圈 / 生成失败」。
- Firebase Console → Functions → 日志中大量 `Invalid signature`、`503 Webhook secret not configured` 或 RevenueCat 相关 401/500。

### 1.2 排查步骤

1. **确认 Secrets 已配置**
   - Replicate：`firebase functions:secrets:access REPLICATE_WEBHOOK_SECRET`（或 Firebase Console → Functions → 配置）。
   - RevenueCat：`REVENUECAT_WEBHOOK_AUTH`、后端用 `REVENUECAT_SECRET_API_KEY`（仅 Cloud Functions 使用）。

2. **看 Functions 日志**
   - Firebase Console → Functions → 选择 `replicateWebhook` 或 `handleRevenueCatWebhook` → 日志。
   - 关注：`Invalid webhook signature`、`Missing webhook signature headers`、`REPLICATE_WEBHOOK_SECRET is not set`、`REVENUECAT_WEBHOOK_AUTH not configured`。

3. **Replicate 若仍在使用**
   - 确认 Replicate 控制台中 Webhook URL 与 `replicateWebhook` 的 URL 一致，且 Signing Secret 与 `REPLICATE_WEBHOOK_SECRET` 一致（含 `whsec_` 前缀）。

4. **RevenueCat**
   - RevenueCat Dashboard → Project → Webhooks：确认 URL 正确，Authorization 与 `REVENUECAT_WEBHOOK_AUTH` 一致。

### 1.3 处理建议

- 若为 **secret 未配置**：在 Firebase 中设置对应 secret 后重新部署该 Function。
- 若为 **签名失败**：核对两边 secret 是否一致、是否含前缀/空格；必要时在 RevenueCat/Replicate 重新生成 secret 并更新 Firebase。
- 若为 **URL 错误**：在对应控制台更新 Webhook URL 为当前 Cloud Function 地址。

---

## 2. 配额异常（用户无法生成 / 配额被占满）

### 2.1 现象

- 用户已订阅或应有免费额度，但提示「配额用尽」或「需要订阅」。
- Firestore 中 `users/{uid}` 的 `dailyQuotaReserved` / `freeQuotaUsed` / `dailyQuotaUsed` 与预期不符。

### 2.2 排查步骤

1. **看用户文档**
   - Firestore → `users` → 对应用户 ID。
   - 关注：`isPro`、`subscriptionTier`、`lastDailyResetDate`、`dailyQuotaUsed`、`dailyQuotaReserved`、`freeQuotaUsed`、`freeQuotaLimit`、`dailyQuotaLimit`。

2. **看 Functions 日志**
   - `generateSong`：是否有 `DAILY_QUOTA_EXCEEDED` / `FREE_QUOTA_EXCEEDED` / `NEED_SUBSCRIPTION`。
   - `processGenerateSong` 或 Replicate webhook：是否有「Quota released」「quota confirmed」等，确认成功/失败时配额回滚或确认是否执行。

3. **是否跨天未重置**
   - 对比 `lastDailyResetDate` 与当前日期（UTC）。若未更新，每日重置的 scheduled function 可能未跑或失败。

### 2.3 处理建议

- **单用户纠偏**：在 Firestore 中手动修正该用户的 `dailyQuotaReserved` / `dailyQuotaUsed` / `lastDailyResetDate`（谨慎操作，建议先备份或记录原值）。
- **订阅状态不对**：先查 [3. 订阅状态不同步](#3-订阅状态不同步)，再考虑是否需在 Firestore 修正 `isPro` / `subscriptionTier`。
- **每日重置未跑**：检查 scheduled function（每日重置配额）是否部署、是否报错；必要时手动触发或修复后重新部署。

---

## 3. 订阅状态不同步

### 3.1 现象

- 用户已购买/续费，但 App 内仍显示未订阅或配额未按订阅刷新。
- Firestore `users/{uid}` 中 `isPro` / `subscriptionTier` 与 RevenueCat 不一致。

### 3.2 排查步骤

1. **RevenueCat**
   - RevenueCat Dashboard → Customers → 用 Firebase UID 或 RevenueCat App User ID 查该用户，确认 Entitlements 与过期时间。

2. **客户端是否调用了同步**
   - 登录或恢复购买后应调用 `syncSubscriptionStatus`（Cloud Function）。若客户端未调或网络失败，Firestore 不会更新。

3. **Cloud Function 日志**
   - Functions → `syncSubscriptionStatus`：是否有报错（如 `REVENUECAT_SECRET_API_KEY is not configured`、4xx/5xx  from RevenueCat API）。

### 3.3 处理建议

- **服务端拉取为准**：`syncSubscriptionStatus` 已改为仅信任 RevenueCat 服务端 API。确保 Firebase 中已配置 `REVENUECAT_SECRET_API_KEY`（RevenueCat Secret API Key）。
- **单用户修复**：在 RevenueCat 确认状态正确后，可让用户重新打开 App 或重新登录以触发同步；或在测试环境用已登录用户调用 `syncSubscriptionStatus` 做一次同步。
- **密钥轮换**：若在 RevenueCat 轮换过 API Key，需在 Firebase Secrets 中更新 `REVENUECAT_SECRET_API_KEY` 并重新部署相关 Function。

---

## 4. Storage 访问 / 播放失败

### 4.1 现象

- 歌曲生成完成但播放失败、或下载一直转圈。
- 日志中有 Storage 403 / 未授权 或 getSongSignedUrl 报错。

### 4.2 排查步骤

1. **Firebase Storage 规则**
   - 已使用 `storage.rules`：仅允许用户访问 `uploads/{uid}/**` 和 `generated/{uid}/**`（读生成文件）。确认已部署：`firebase deploy --only storage`。

2. **getSongSignedUrl**
   - Functions 日志中搜索 `getSongSignedUrl`、`Failed to generate signed URL`。若失败，检查 Function 使用的 Service Account 是否有 Storage 权限、bucket 名称是否正确。

3. **客户端**
   - 若仍使用 `storage.reference().child(filePath).downloadURL()`，需保证该 path 为 `generated/{uid}/...` 且当前用户为 `uid`，否则会受 Storage 规则拒绝。

### 4.3 处理建议

- 部署/更新 Storage 规则后，确认无语法错误：`firebase deploy --only storage`。
- 播放优先使用 Cloud Function 返回的 **signed URL**，减少对客户端直接读 Storage 的依赖；若已全部改为 signed URL，则主要排查 getSongSignedUrl 与 IAM 权限。

---

## 5. 快速命令参考

```bash
# 部署所有（含 Storage 规则）
firebase deploy

# 仅部署 Storage 规则
firebase deploy --only storage

# 查看 Function 配置的 Secret 名称（不暴露值）
firebase functions:config  # 若使用 env/secret，在 Console 或 CLI 的 secrets 中查看

# 本地测试 RevenueCat Webhook（需设置 AUTH_TOKEN）
export AUTH_TOKEN="your-webhook-auth-token"
export TEST_USER_ID="firebase-uid"
node test-revenuecat-webhook.js
```

---

## 6. 相关文档与链接

- Firebase Console: [https://console.firebase.google.com](https://console.firebase.google.com) → 选择项目
- RevenueCat: Dashboard → Project → API Keys / Webhooks / Customers
- 部署与配置细节见项目内 `DEPLOYMENT_GUIDE.md`、`DEPLOY_NOW.md`
