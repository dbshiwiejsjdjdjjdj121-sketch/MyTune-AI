# GitHub Pages 部署步骤

## ✅ 已完成
- HTML 文件已创建在 `public/` 目录
- 文件已添加到 git 并提交

## 📋 下一步操作（请在终端执行）

### 1. 在 GitHub 上创建新仓库

1. 访问 https://github.com/new
2. 仓库名称：`hello-lyra-pages`（或你喜欢的名称）
3. 设置为 **Public**（GitHub Pages 免费版需要 Public 仓库）
4. **不要**勾选 "Initialize this repository with a README"
5. 点击 "Create repository"

### 2. 推送文件到 GitHub

在终端执行以下命令（替换 `你的用户名` 为你的实际 GitHub 用户名）：

```bash
cd "/Users/wangbin/Desktop/MyTune AI"

# 添加远程仓库（替换为你的实际仓库 URL）
git remote add pages https://github.com/你的用户名/hello-lyra-pages.git

# 或者如果已经有 remote，使用：
# git remote set-url pages https://github.com/你的用户名/hello-lyra-pages.git

# 推送 public 目录到 GitHub Pages
git subtree push --prefix public pages main
```

**或者更简单的方法**（推荐）：

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"

# 初始化新的 git 仓库（仅用于 Pages）
git init
git add privacy.html terms.html
git commit -m "Add privacy policy and terms pages"

# 添加远程仓库
git remote add origin https://github.com/你的用户名/hello-lyra-pages.git
git branch -M main
git push -u origin main
```

### 3. 启用 GitHub Pages

1. 进入你的 GitHub 仓库：`https://github.com/你的用户名/hello-lyra-pages`
2. 点击 **Settings** → **Pages**
3. 在 "Source" 部分：
   - Branch: 选择 `main`
   - Folder: 选择 `/ (root)`（因为文件在根目录）
4. 点击 **Save**

### 4. 等待部署（1-2 分钟）

GitHub Pages 会在几分钟内自动部署。部署完成后，你会看到：
- ✅ "Your site is live at https://你的用户名.github.io/hello-lyra-pages/"

### 5. 获取 URL

部署完成后，你的 URL 将是：

- **隐私政策：** `https://你的用户名.github.io/hello-lyra-pages/privacy.html`
- **支持条款：** `https://你的用户名.github.io/hello-lyra-pages/terms.html`

### 6. 在 App Store Connect 中填入

- **Privacy Policy URL：** `https://你的用户名.github.io/hello-lyra-pages/privacy.html`
- **Support URL：** `https://你的用户名.github.io/hello-lyra-pages/terms.html`

## 🔍 验证

部署后，在浏览器中打开这两个 URL，确认：
- ✅ 页面可以正常打开
- ✅ 内容显示正确
- ✅ 移动设备上也能正常查看

## 💡 提示

如果遇到问题：
- 确保仓库是 **Public**
- 确保文件在仓库的根目录或 `/public` 目录
- 等待 1-2 分钟让 GitHub Pages 完成部署
- 检查 Settings → Pages 中的配置是否正确
