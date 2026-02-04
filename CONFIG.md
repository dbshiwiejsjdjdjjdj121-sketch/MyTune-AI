# 配置与密钥迁移说明

敏感配置（API Key、RevenueCat 等）建议从代码和 plist 迁出，通过 **xcconfig + Build Settings** 或 **Environment** 注入，避免提交到仓库。

## iOS：使用 xcconfig（推荐）

1. **新建 xcconfig 文件**（不提交到 Git）
   - 在 Xcode 中 New File → Configuration Settings File，例如 `Secrets.xcconfig`。
   - 在 `.gitignore` 中加入：`Secrets.xcconfig`、`*.xcconfig`（若整类都不提交）。

2. **在 xcconfig 中定义变量**
   ```text
   REVENUECAT_PUBLIC_API_KEY = appl_xxxx
   FIREBASE_API_KEY = AIza...
   ```

3. **在 Build Settings 中引用**
   - 在 Project → Info → Configurations 中，将 Debug/Release 的 Based on 指向该 xcconfig，或在现有 xcconfig 中 `#include "Secrets.xcconfig"`。
   - 在 Info.plist 或代码中通过 `$(REVENUECAT_PUBLIC_API_KEY)` 或 `ProcessInfo.processInfo.environment` 使用（需在 Build Settings 的 User-Defined 中把变量暴露给 Info.plist）。

4. **RevenueCat**
   - 客户端只需 **Public API Key**（SDK 用）；Secret API Key 仅放在 Firebase Functions secrets 中，不要放进 App。

5. **GoogleService-Info.plist**
   - Firebase 的 plist 通常需保留在工程内；若需进一步脱敏，可仅保留必要字段，其余通过 Remote Config 或后端下发。

## 当前状态

- **Firebase Functions**：敏感值已使用 Firebase Secrets（如 `REVENUECAT_SECRET_API_KEY`、`MUREKA_API_KEY`）。
- **iOS**：RevenueCat Public Key 已迁至 xcconfig：
  - 项目使用 `MyTune-Secrets.debug.xcconfig` / `MyTune-Secrets.release.xcconfig` 作为 base config（包含 Pods + Secrets.xcconfig）
  - `Secrets.xcconfig`（不提交）定义 `REVENUECAT_PUBLIC_API_KEY`，通过 `INFOPLIST_KEY_REVENUECAT_PUBLIC_API_KEY` 注入 Info.plist
  - Swift 从 `Bundle.main.infoDictionary["REVENUECAT_PUBLIC_API_KEY"]` 读取，缺失时回退到硬编码
  - **新克隆**：复制 `Secrets.xcconfig.example` 为 `Secrets.xcconfig` 并填入实际值，否则构建会因 `#include "Secrets.xcconfig"` 失败

## 参考

- [Apple: Using xcconfig](https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project)
- 项目内 `DEPLOY_SECRETS.md`：Functions 所需 Secret 列表。
