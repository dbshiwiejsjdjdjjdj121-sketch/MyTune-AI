#!/usr/bin/env bash
# 安全扫描：禁止 fatalError、makePublic、硬编码 secret 模式（sk_、whsec_ 等）
# 用于 CI 或本地 pre-push。若发现则退出 1。

set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
FAIL=0

echo "🔒 Running security lint..."

# 禁止 fatalError（Swift）
if grep -Rn "fatalError(" --include="*.swift" "MyTune AI" 2>/dev/null | grep -v "Binary"; then
  echo "❌ Found fatalError in Swift (use throw instead)"
  FAIL=1
fi

# 禁止 makePublic 调用（Functions；注释中的说明不报错）
if grep -Rn "\.makePublic(" --include="*.ts" "functions/src" 2>/dev/null; then
  echo "❌ Found makePublic() call in functions (use signed URLs only)"
  FAIL=1
fi

# 禁止在源码中硬编码 sk_ / whsec_（长 token，排除 task_id、.id 等误报）
if grep -RnE "sk_[a-zA-Z0-9]{15,}" --include="*.ts" --include="*.swift" --include="*.js" "functions/src" "MyTune AI" 2>/dev/null | grep -v "node_modules" | grep -v "/lib/" | grep -v ".test."; then
  echo "❌ Found possible hardcoded secret (sk_...) in source"
  FAIL=1
fi
if grep -RnE "whsec_[a-zA-Z0-9]{15,}" --include="*.ts" --include="*.swift" --include="*.js" "functions/src" "MyTune AI" 2>/dev/null | grep -v "node_modules" | grep -v "/lib/" | grep -v ".test."; then
  echo "❌ Found possible hardcoded webhook secret (whsec_...) in source"
  FAIL=1
fi

# 禁止硬编码 RevenueCat 公钥（应来自 xcconfig / 环境变量）
if grep -RnE "appl_[a-zA-Z0-9]{12,}" --include="*.swift" --include="*.ts" --include="*.js" "MyTune AI" "functions/src" 2>/dev/null | grep -v "node_modules" | grep -v "/lib/" | grep -v ".test."; then
  echo "❌ Found possible hardcoded RevenueCat public key (appl_...)"
  FAIL=1
fi
if grep -RnE "app1_[a-zA-Z0-9]{12,}" --include="*.swift" --include="*.ts" --include="*.js" "MyTune AI" "functions/src" 2>/dev/null | grep -v "node_modules" | grep -v "/lib/" | grep -v ".test."; then
  echo "❌ Found possible hardcoded RevenueCat key typo pattern (app1_...)"
  FAIL=1
fi

# 禁止日志输出完整 URL（绝对地址）或原始响应 blob
if grep -RnE "Logger\.(debug|info|warning|error)\(.*(absoluteString|https?://)" --include="*.swift" "MyTune AI" 2>/dev/null; then
  echo "❌ Found possible full-URL logging in Swift Logger calls"
  FAIL=1
fi
if grep -RnE "Logger\.(debug|info|warning|error)\(.*(result\.data|String\(describing:\s*result\.data|raw response|response body|response blob)" --include="*.swift" "MyTune AI" 2>/dev/null; then
  echo "❌ Found possible raw response/blob logging in Swift Logger calls"
  FAIL=1
fi

if [ $FAIL -eq 0 ]; then
  echo "✅ Security lint passed"
else
  echo "🔴 Security lint failed"
  exit 1
fi
