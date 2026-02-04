# 部署前：设置 Functions 所需 Secret

部署 **Functions** 前，必须至少设置以下 Secret，否则 `firebase deploy` 会报错：

```text
REVENUECAT_SECRET_API_KEY not found or has no versions
```

## 一步：设置 RevenueCat Secret（必须）

在项目根目录、使用代理时执行：

```bash
cd "/Users/wangbin/Desktop/MyTune AI"
export http_proxy=http://127.0.0.1:7897
export https_proxy=$http_proxy

firebase functions:secrets:set REVENUECAT_SECRET_API_KEY
```

按提示输入 **RevenueCat Secret API Key**（RevenueCat Dashboard → Project → API Keys → Secret API key）。

## 其他 Secrets（若尚未设置）

若以下 Secret 未设置，对应 Function 可能部署失败或运行时报错，请按需设置：

| Secret 名称 | 用途 |
|-------------|------|
| `REVENUECAT_WEBHOOK_AUTH` | RevenueCat Webhook 校验 |
| `MUREKA_API_KEY` | 歌曲生成 |
| `GEMINI_API_KEY` | 音频分析 |
| `REPLICATE_WEBHOOK_SECRET` | Replicate Webhook 签名（若仍使用） |

设置命令格式：`firebase functions:secrets:set <名称>`

## 设置完成后部署

```bash
./deploy-with-proxy.sh
# 或
firebase deploy
```

（使用代理时请先 `export http_proxy=...` 和 `export https_proxy=...`）
