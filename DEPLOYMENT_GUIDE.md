# Hello Lyra - 隐私政策和支持条款部署指南

## 📋 文件位置

HTML 文件已创建在 `public/` 目录下：
- `public/privacy.html` - 隐私政策
- `public/terms.html` - 支持条款

## 🚀 部署选项

### 选项 1: GitHub Pages（推荐，免费且简单）

1. **创建 GitHub 仓库**（如果还没有）：
   ```bash
   git init
   git add public/privacy.html public/terms.html
   git commit -m "Add privacy policy and terms pages"
   git remote add origin https://github.com/你的用户名/hello-lyra-pages.git
   git push -u origin main
   ```

2. **启用 GitHub Pages**：
   - 进入仓库 Settings → Pages
   - Source 选择 `main` branch，文件夹选择 `/public`
   - 点击 Save

3. **获取 URL**：
   - 隐私政策：`https://你的用户名.github.io/hello-lyra-pages/privacy.html`
   - 支持条款：`https://你的用户名.github.io/hello-lyra-pages/terms.html`

### 选项 2: Firebase Hosting（如果你已有 Firebase 项目）

1. **安装 Firebase CLI**（如果还没有）：
   ```bash
   npm install -g firebase-tools
   firebase login
   ```

2. **初始化 Hosting**：
   ```bash
   firebase init hosting
   # 选择 public 目录作为 public directory
   ```

3. **部署**：
   ```bash
   firebase deploy --only hosting
   ```

4. **获取 URL**：
   - 隐私政策：`https://你的项目名.web.app/privacy.html`
   - 支持条款：`https://你的项目名.web.app/terms.html`

### 选项 3: 自己的服务器

1. 将 `public/privacy.html` 和 `public/terms.html` 上传到你的服务器
2. 确保可以通过 HTTP/HTTPS 访问
3. URL 格式：`https://你的域名.com/privacy.html` 和 `https://你的域名.com/terms.html`

## 📝 App Store Connect 填写

在 App Store Connect 中填入以下 URL：

### Privacy Policy URL（隐私政策网址）
```
https://你的域名/privacy.html
```

### Support URL（支持网址）
```
https://你的域名/terms.html
```

## ✅ 验证

部署后，请验证：
1. 两个 URL 都可以在浏览器中正常打开
2. 内容显示正确
3. 移动设备上也能正常查看

## 🔗 示例 URL（GitHub Pages）

如果你使用 GitHub Pages，URL 格式如下：
- 隐私政策：`https://yourusername.github.io/hello-lyra-pages/privacy.html`
- 支持条款：`https://yourusername.github.io/hello-lyra-pages/terms.html`

**注意**：将 `yourusername` 和 `hello-lyra-pages` 替换为你的实际 GitHub 用户名和仓库名。
