# 🚀 GitHub Pages 部署说明

## ✅ 已完成
- ✅ HTML 文件已准备好
- ✅ Git 仓库已初始化
- ✅ 文件已提交

## 📋 下一步操作

### 步骤 1: 在 GitHub 上创建新仓库

**重要：** 请先在 GitHub 上创建仓库，然后才能推送文件。

1. 访问：https://github.com/new
2. 仓库名称：`hello-lyra-pages`
3. **必须设置为 Public**（GitHub Pages 免费版需要）
4. **不要**勾选任何初始化选项（README、.gitignore、license）
5. 点击 **"Create repository"**

### 步骤 2: 推送文件（仓库创建后执行）

在终端执行以下命令：

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"

# 添加远程仓库
git remote add origin https://github.com/dbshiwiejsjdjdjjdj121-sketch/hello-lyra-pages.git

# 推送到 GitHub（可能需要输入 GitHub 用户名和密码/Token）
git branch -M main
git push -u origin main
```

**注意：** 如果提示输入密码，请使用 GitHub Personal Access Token（不是密码）。

### 步骤 3: 启用 GitHub Pages

1. 进入仓库：https://github.com/dbshiwiejsjdjdjjdj121-sketch/hello-lyra-pages
2. 点击 **Settings** → **Pages**
3. 在 "Source" 部分：
   - Branch: 选择 `main`
   - Folder: 选择 `/ (root)`
4. 点击 **Save**

### 步骤 4: 等待部署（1-2 分钟）

部署完成后，你的 URL 将是：

- **隐私政策：** `https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/privacy.html`
- **支持条款：** `https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/terms.html`

### 步骤 5: 在 App Store Connect 中填入

- **Privacy Policy URL：** `https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/privacy.html`
- **Support URL：** `https://dbshiwiejsjdjdjjdj121-sketch.github.io/hello-lyra-pages/terms.html`
