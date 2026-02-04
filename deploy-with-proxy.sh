#!/bin/bash
# 使用代理 7897 部署 Firebase（Storage + Firestore + Functions）
# 首次部署 Functions 前，请先运行：firebase functions:secrets:set REVENUECAT_SECRET_API_KEY

set -e
export http_proxy=http://127.0.0.1:7897
export https_proxy=$http_proxy
export HTTP_PROXY=$http_proxy
export HTTPS_PROXY=$https_proxy

cd "$(dirname "$0")"
echo "📡 代理: $http_proxy"
echo ""

# 若只部署 rules（不部署 functions），可取消下面两行注释并注释掉最后的 firebase deploy
# firebase deploy --only storage,firestore
# exit 0

firebase deploy
