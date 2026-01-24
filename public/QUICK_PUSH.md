# 🚀 快速推送指南

## 方法 1: 使用脚本（推荐）

在终端执行：

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"
./push-to-github.sh
```

## 方法 2: 手动执行命令

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"
git push -u origin main
```

## 🔐 如果提示需要认证

### 选项 A: 使用 Personal Access Token（推荐）

1. **获取 Token：**
   - 访问：https://github.com/settings/tokens
   - 点击 "Generate new token" → "Generate new token (classic)"
   - Token name: `hello-lyra-pages`
   - 勾选 `repo` 权限
   - 点击 "Generate token"
   - **立即复制 Token**（只显示一次）

2. **推送时：**
   - 用户名：`dbshiwiejsjdjdjjdj121-sketch`
   - 密码：**粘贴刚才复制的 Token**（不是账户密码）

### 选项 B: 使用 SSH（如果已配置 SSH key）

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"
git remote set-url origin git@github.com:dbshiwiejsjdjdjjdj121-sketch/hello-lyra-pages.git
git push -u origin main
```

## ✅ 推送成功后

1. **启用 GitHub Pages：**
   - 访问：https://github.com/dbshiwiejsjdjdjjdj121-sketch/hello-lyra-pages
   - Settings → Pages
   - Source: `main` branch, `/ (root)` folder
   - 保存

2. **等待部署（1-2 分钟）**

3. **获取 URL：**
   - 隐私政策：`https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/privacy.html`
   - 支持条款：`https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/terms.html`

4. **填入 App Store Connect：**
   - Privacy Policy URL: 上面的隐私政策 URL
   - Support URL: 上面的支持条款 URL
