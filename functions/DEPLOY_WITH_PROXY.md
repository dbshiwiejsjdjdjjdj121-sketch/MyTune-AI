# 使用代理部署 Firebase Functions

## 代理配置

根据你的 V2rayN 配置，代理端口为：**10808**

## 部署方法

### 方法 1：使用部署脚本（推荐）

```bash
cd functions
./deploy-with-proxy.sh
```

### 方法 2：手动设置环境变量

```bash
cd functions

# 设置代理
export HTTP_PROXY=http://127.0.0.1:10808
export HTTPS_PROXY=http://127.0.0.1:10808
export http_proxy=http://127.0.0.1:10808
export https_proxy=http://127.0.0.1:10808

# 编译
npm run build

# 部署
firebase deploy --only functions
```

### 方法 3：在单行命令中设置

```bash
cd functions && \
HTTP_PROXY=http://127.0.0.1:10808 \
HTTPS_PROXY=http://127.0.0.1:10808 \
http_proxy=http://127.0.0.1:10808 \
https_proxy=http://127.0.0.1:10808 \
npm run build && \
firebase deploy --only functions
```

## 注意事项

1. **确保代理已启动**：部署前请确认 V2rayN 代理服务正在运行
2. **检查代理端口**：确认代理端口是 10808（如果不同，请修改脚本中的端口号）
3. **Firebase 登录**：如果未登录，需要先运行 `firebase login --reauth`

## 验证部署

部署成功后，可以运行以下命令查看 Functions 列表：

```bash
firebase functions:list
```

## 故障排查

如果部署失败：

1. **检查代理连接**：
   ```bash
   curl -x http://127.0.0.1:10808 https://www.google.com
   ```

2. **检查 Firebase 登录状态**：
   ```bash
   firebase login:list
   ```

3. **查看详细错误**：
   ```bash
   firebase deploy --only functions --debug
   ```
