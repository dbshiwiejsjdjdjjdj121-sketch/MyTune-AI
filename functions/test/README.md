# Functions 测试说明

## 运行方式

```bash
cd functions
npm run test
```

会先执行 `npm run build` 再执行 `node --test test/`，因此依赖 `lib/` 下的编译产物。

## 测试文件

| 文件 | 说明 |
|------|------|
| `security.test.cjs` | SSRF 校验：允许/拒绝的 host 与路径、allowlist 契约 |
| `callableErrors.test.cjs` | 配额事务错误 → HttpsError 的 code/details 映射 |
| `quotaRollback.test.cjs` | quotaRollback 模块导出与函数签名（smoke） |
| `subscriptions.test.cjs` | subscriptions 模块导出与函数签名（smoke） |
| `quota.test.cjs` | 配额状态机：checkCreditConsumption、getTodayString |
| `retry.test.cjs` | retryWithBackoff 模块 smoke 测试 |
| `revenueCatWebhook.test.cjs` | getTierFromProductId 等 webhook 辅助函数 |

## 添加新测试

1. 在 `test/` 下新建 `*.test.cjs`（Node 内置 test runner 会自动发现）。
2. 使用 `require("../lib/模块名.js")` 引用编译后的代码；若测试的是 `src/` 中新模块，需在 `src/` 中实现并确保 `tsc` 会生成对应 `lib/` 文件。
3. 使用 `node:test` 与 `node:assert`：
   ```js
   const { test } = require("node:test");
   const assert = require("node:assert");
   test("描述", () => { assert.strictEqual(...); });
   ```

## 后续可补充（需 Firestore/模拟器）

- Callable 契约：未认证/错误参数时返回的 HttpsError code。
- 配额状态机：配合 Firebase Emulator 做事务与回滚断言。
- E2E：upload → generateSong → pubsub → completed → getSongSignedUrl。

见项目根目录 `REMEDIATION_PLAN.md` 中「Phase 3 测试用例参考」。
