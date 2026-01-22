# Hello Lyra - Privacy Policy & Terms Pages

这些文件用于 App Store Connect 提交。

## 快速部署到 GitHub Pages

### 方法 1：在 public 目录创建独立仓库（推荐）

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"

# 初始化 git
git init
git add privacy.html terms.html
git commit -m "Add privacy policy and terms pages"

# 在 GitHub 上创建新仓库后，执行：
# git remote add origin https://github.com/你的用户名/hello-lyra-pages.git
# git branch -M main
# git push -u origin main
```

### 方法 2：使用 git subtree（从主项目推送）

```bash
cd "/Users/wangbin/Desktop/MyTune AI"

# 添加远程仓库
git remote add pages https://github.com/你的用户名/hello-lyra-pages.git

# 推送 public 目录
git subtree push --prefix public pages main
```

## 启用 GitHub Pages

1. 进入仓库 Settings → Pages
2. Source: `main` branch, `/ (root)` folder
3. 保存

## URL 格式

- 隐私政策：`https://你的用户名.github.io/hello-lyra-pages/privacy.html`
- 支持条款：`https://你的用户名.github.io/hello-lyra-pages/terms.html`
