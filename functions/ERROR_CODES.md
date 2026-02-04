# Callable Functions 错误码约定

客户端调用 Cloud Functions（如 `generateSong`、`syncSubscriptionStatus`、`getSongSignedUrl`）时，应依赖 **HttpsError** 的 `code` 与可选 `details` 做结构化处理，避免依赖 `message` 文案。

## 标准 code（Firebase HttpsError）

| code | 含义 | 典型场景 |
|------|------|----------|
| `unauthenticated` | 未登录 | 未传或无效 auth |
| `permission-denied` | 无权限 | 非本人资源、订阅要求、SSRF 拒绝 |
| `invalid-argument` | 参数错误 | 缺少 audioUrl/songId、URL 格式非法 |
| `not-found` | 资源不存在 | 用户/歌曲文档不存在 |
| `resource-exhausted` | 配额用尽 | 每日或免费配额超限 |
| `failed-precondition` | 前置条件不满足 | 歌曲未生成完成即请求 signed URL |
| `internal` | 服务端错误 | 事务失败、发布失败、签名失败等 |

## 配额相关（generateSong）

当 `code === "resource-exhausted"` 时，`details` 可为（供客户端区分文案或引导）：

- `DAILY_QUOTA_EXCEEDED` — 每日限额已用尽，明日再试
- `FREE_QUOTA_EXCEEDED` — 免费额度已用尽，引导订阅

当 `code === "permission-denied"` 且与订阅相关时，可视为 `NEED_SUBSCRIPTION`，引导升级。

## 重试建议（错误分类）

**规则：** 对客户端而言，**仅 `internal` 视为可重试**；其余所有 code 均视为**不可重试**，应引导用户修正操作或登录/订阅，而非简单重试同一请求。

| 是否可重试 | code 列表 | 说明 |
|------------|-----------|------|
| **可重试** | `internal` | 事务冲突、发布失败、签名暂时失败等，可提示用户「稍后重试」 |
| **不可重试** | `unauthenticated` | 需重新登录 |
| | `permission-denied` | 无权限或需订阅，应引导订阅/登录 |
| | `invalid-argument` | 参数错误，修正后再请求 |
| | `resource-exhausted` | 配额用尽，明日或订阅后再试 |
| | `not-found` | 资源不存在 |
| | `failed-precondition` | 前置条件不满足（如歌曲未生成完） |

客户端可根据 `error.code === "internal"` 决定是否展示重试按钮；其他 code 应跳转登录/订阅页或展示对应文案，避免无意义重试。

---

**与服务端重试的区别：** 服务端在调用 RevenueCat、Replicate 等外部 API 时，会按 **HTTP 状态码**（如 429、500、502、503、504）判断是否重试，与上述 HttpsError 的 code 无关。详见 `index.ts` 中的 `retryableErrors` 配置。
