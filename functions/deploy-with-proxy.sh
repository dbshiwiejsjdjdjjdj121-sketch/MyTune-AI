#!/bin/bash

# Firebase Functions 部署脚本（使用代理）
# 代理端口：10808

echo "🚀 开始部署 Firebase Functions（使用代理端口 10808）..."
echo ""

# 设置代理环境变量
export HTTP_PROXY=http://127.0.0.1:10808
export HTTPS_PROXY=http://127.0.0.1:10808
export http_proxy=http://127.0.0.1:10808
export https_proxy=http://127.0.0.1:10808

# 显示代理配置
echo "📡 代理配置："
echo "   HTTP_PROXY=$HTTP_PROXY"
echo "   HTTPS_PROXY=$HTTPS_PROXY"
echo ""

# 1. 编译 TypeScript
echo "📦 步骤 1: 编译 TypeScript..."
npm run build

if [ $? -ne 0 ]; then
    echo "❌ 编译失败，请检查代码错误"
    exit 1
fi

echo "✅ 编译成功"
echo ""

# 2. 部署到 Firebase
echo "☁️  步骤 2: 部署到 Firebase..."
firebase deploy --only functions

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ 部署成功！"
    echo ""
    echo "📋 已部署的 Functions："
    echo "   - generateSong"
    echo "   - processGenerateSong"
    echo "   - syncSubscriptionStatus"
    echo "   - checkAndResetDailyQuota"
    echo "   - dailyQuotaReset"
    echo "   - handleRevenueCatWebhook"
    echo "   - replicateWebhook"
    echo "   - deleteUserAccount"
    echo "   - deleteSong"
    echo "   - getSongSignedUrl"
else
    echo ""
    echo "❌ 部署失败，请检查错误信息"
    exit 1
fi
