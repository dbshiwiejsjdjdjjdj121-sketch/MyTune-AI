#!/bin/bash

# GitHub Pages 推送脚本
# 使用方法：在终端执行 ./push-to-github.sh

cd "/Users/wangbin/Desktop/MyTune AI/public"

echo "🚀 开始推送到 GitHub Pages..."
echo ""

# 检查远程仓库
echo "📋 检查远程仓库配置..."
git remote -v
echo ""

# 推送文件
echo "📤 推送文件到 GitHub..."
echo "⚠️  如果提示输入用户名和密码："
echo "   - 用户名：dbshiwiejsjdjdjjdj121-sketch"
echo "   - 密码：使用 GitHub Personal Access Token（不是账户密码）"
echo ""

git push -u origin main

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ 推送成功！"
    echo ""
    echo "📝 下一步操作："
    echo "1. 访问：https://github.com/dbshiwiejsjdjdjjdj121-sketch/hello-lyra-pages"
    echo "2. 点击 Settings → Pages"
    echo "3. Source: main branch, / (root) folder"
    echo "4. 点击 Save"
    echo ""
    echo "⏳ 等待 1-2 分钟让 GitHub Pages 部署完成"
    echo ""
    echo "🔗 最终 URL："
    echo "   - 隐私政策：https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/privacy.html"
    echo "   - 支持条款：https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/terms.html"
else
    echo ""
    echo "❌ 推送失败"
    echo ""
    echo "💡 如果提示需要认证，请："
    echo "1. 访问：https://github.com/settings/tokens"
    echo "2. 点击 'Generate new token' → 'Generate new token (classic)'"
    echo "3. 勾选 'repo' 权限"
    echo "4. 生成后复制 Token"
    echo "5. 推送时，密码处粘贴 Token（不是账户密码）"
fi
