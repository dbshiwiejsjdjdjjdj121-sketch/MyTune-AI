# 🚀 立即部署到 GitHub Pages

## ✅ 准备工作已完成

- ✅ HTML 文件已创建
- ✅ Git 仓库已初始化
- ✅ 文件已提交

## 📋 现在请执行以下步骤：

### 步骤 1: 在 GitHub 上创建新仓库

1. 访问：https://github.com/new
2. 仓库名称：`hello-lyra-pages`（或你喜欢的名称）
3. **重要：** 设置为 **Public**（GitHub Pages 免费版需要）
4. **不要**勾选任何初始化选项（README、.gitignore、license）
5. 点击 **"Create repository"**

### 步骤 2: 推送文件到 GitHub

在终端执行以下命令（**替换 `你的用户名` 为你的实际 GitHub 用户名**）：

```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"

# 添加远程仓库（替换为你的实际仓库 URL）
git remote add origin https://github.com/你的用户名/hello-lyra-pages.git

# 推送到 GitHub
git branch -M main
git push -u origin main
```

**示例**（如果你的 GitHub 用户名是 `wangbin`）：
```bash
cd "/Users/wangbin/Desktop/MyTune AI/public"
git remote add origin https://github.com/wangbin/hello-lyra-pages.git
git branch -M main
git push -u origin main
```

### 步骤 3: 启用 GitHub Pages

1. 进入你的仓库：`https://github.com/你的用户名/hello-lyra-pages`
2. 点击 **Settings**（设置）
3. 左侧菜单找到 **Pages**
4. 在 "Source" 部分：
   - Branch: 选择 `main`
   - Folder: 选择 `/ (root)`
5. 点击 **Save**（保存）

### 步骤 4: 等待部署（1-2 分钟）

GitHub 会自动部署你的页面。等待 1-2 分钟后，在 Settings → Pages 页面会显示：
- ✅ "Your site is live at https://你的用户名.github.io/hello-lyra-pages/"

### 步骤 5: 获取最终 URL

部署完成后，你的 URL 将是：

**隐私政策：**
```
https://你的用户名.github.io/hello-lyra-pages/privacy.html
```

**支持条款：**
```
https://你的用户名.github.io/hello-lyra-pages/terms.html
```

### 步骤 6: 填入 App Store Connect

在 App Store Connect 中：

- **Privacy Policy URL（隐私政策网址）：**
  ```
  https://你的用户名.github.io/hello-lyra-pages/privacy.html
  ```

- **Support URL（支持网址）：**
  ```
  https://你的用户名.github.io/hello-lyra-pages/terms.html
  ```

## ✅ 验证

在浏览器中打开这两个 URL，确认：
- ✅ 页面可以正常打开
- ✅ 内容显示正确
- ✅ 移动设备上也能正常查看

## 🆘 如果遇到问题

1. **推送失败？** 检查 GitHub 用户名和仓库名是否正确
2. **Pages 不显示？** 确保仓库是 **Public**
3. **URL 404？** 等待 1-2 分钟让 GitHub 完成部署
4. **需要帮助？** 检查 `GITHUB_PAGES_SETUP.md` 文件获取更多详情
