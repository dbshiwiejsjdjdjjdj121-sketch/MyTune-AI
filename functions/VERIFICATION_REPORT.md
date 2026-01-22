# Mureka API 数据结构验证报告

## 📊 当前验证状态

### ✅ 已确认的信息

1. **字段存在性**
   - ✅ `lyrics_sections` 字段存在于 `choices[0]` 中
   - ✅ 日志确认：`📋 First choice keys: [ 'url', 'flac_url', 'duration', 'lyrics_sections', 'id', 'wav_url' ]`

2. **代码结构定义**
   - ✅ 后端已获取 `lyrics_sections`：`taskData.choices?.[0]?.lyrics_sections`
   - ✅ 前端已定义完整数据结构：`LyricsSection` → `LyricsLine` → `LyricsWord`
   - ✅ 数据已保存到 Firestore：`updateData.lyricsSections = murekaResult.lyricsSections`

### ❓ 待验证的关键点

**单词级时间戳支持：**
- ❓ `lyrics_sections[].lines[].words` 字段是否存在
- ❓ `words[]` 数组中的每个 word 是否包含 `start`, `end`, `text` 字段

## 🔍 验证方法

### 方法 1: 查看 Firestore 实际数据（推荐）

1. 打开 [Firebase Console](https://console.firebase.google.com/)
2. 进入 **Firestore Database**
3. 找到 `songs` 集合
4. 选择一个状态为 `completed` 的歌曲文档（如 `8FPrR8GdGHwoK8SgGWgn`）
5. 查看 `lyricsSections` 字段的完整 JSON 结构

**检查要点：**
- 查看第一个 section 的第一个 line 是否包含 `words` 字段
- 如果包含，查看 `words` 数组的结构

### 方法 2: 添加临时日志（快速验证）

在 `functions/src/index.ts` 第 1201 行之前添加：

```typescript
// 临时验证：打印 lyrics_sections 完整结构
if (taskData.choices?.[0]?.lyrics_sections) {
  console.log('📝 lyrics_sections 完整结构:');
  console.log(JSON.stringify(taskData.choices[0].lyrics_sections, null, 2));
  
  // 检查是否包含 words
  const firstSection = taskData.choices[0].lyrics_sections[0];
  if (firstSection?.lines?.[0]?.words) {
    console.log('✅ 包含单词级时间戳！');
    console.log('示例单词:', JSON.stringify(firstSection.lines[0].words[0], null, 2));
  } else {
    console.log('⚠️ 不包含单词级时间戳，只有行级时间戳');
  }
}
```

然后重新部署并生成一首新歌，查看日志。

### 方法 3: 运行验证脚本

```bash
cd "/Users/wangbin/Desktop/MyTune AI/functions"
export http_proxy=http://127.0.0.1:10808
export https_proxy=$http_proxy
export MUREKA_API_KEY=$(firebase functions:secrets:access MUREKA_API_KEY | tail -1)
node verify-lyrics-structure.js
```

## 📋 预期数据结构

### 如果支持单词级时间戳（最佳情况）：

```json
{
  "lyrics_sections": [
    {
      "section_type": "verse",
      "start": 0,
      "end": 30000,
      "lines": [
        {
          "start": 0,
          "end": 5000,
          "text": "I hear your voice",
          "words": [
            { "start": 0, "end": 300, "text": "I" },
            { "start": 300, "end": 800, "text": "hear" },
            { "start": 800, "end": 1200, "text": "your" },
            { "start": 1200, "end": 1800, "text": "voice" }
          ]
        }
      ]
    }
  ]
}
```

### 如果只支持行级时间戳（次优情况）：

```json
{
  "lyrics_sections": [
    {
      "section_type": "verse",
      "start": 0,
      "end": 30000,
      "lines": [
        {
          "start": 0,
          "end": 5000,
          "text": "I hear your voice"
          // ❌ 没有 words 字段
        }
      ]
    }
  ]
}
```

## 🎯 验证结果判断

### 情况 A: 包含 `words` 字段
- ✅ **支持单词级同步**
- ✅ 可以实现逐字高亮效果
- ✅ 方案完全可行

### 情况 B: 不包含 `words` 字段
- ⚠️ **只支持行级同步**
- ⚠️ 需要实现分段/行级滚动
- ⚠️ 无法实现逐字高亮（但可以实现逐行高亮）

## 💡 建议

1. **优先使用方法 1**（查看 Firestore）：最快、最准确
2. **如果 Firestore 中没有数据**，使用方法 2（添加日志）生成新歌
3. **验证完成后**，根据结果决定实现方案：
   - 有 `words`：实现单词级高亮
   - 无 `words`：实现行级高亮

## 📝 下一步

验证完成后，请告诉我结果，我会根据实际情况调整实现方案。
