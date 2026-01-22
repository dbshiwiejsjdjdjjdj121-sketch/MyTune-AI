# Mureka API lyrics_sections 数据结构验证指南

## 当前已知信息

### 1. 字段存在性确认
- ✅ `lyrics_sections` 字段存在于 `choices[0]` 中
- ✅ 从日志确认：`📋 First choice keys: [ 'url', 'flac_url', 'duration', 'lyrics_sections', 'id', 'wav_url' ]`

### 2. 代码中的数据结构定义

**后端 (TypeScript):**
```typescript
lyricsSections: taskData.choices?.[0]?.lyrics_sections
```

**前端 (Swift):**
```swift
struct LyricsSection: Codable {
    let sectionType: String  // "verse", "chorus", "bridge", "intro"
    let start: Int           // 开始时间（毫秒）
    let end: Int             // 结束时间（毫秒）
    let lines: [LyricsLine]? // 歌词行
}

struct LyricsLine: Codable {
    let start: Int           // 开始时间（毫秒）
    let end: Int             // 结束时间（毫秒）
    let text: String         // 歌词文本
    let words: [LyricsWord]? // 单词级别的时间戳 ⭐ 关键字段
}

struct LyricsWord: Codable {
    let start: Int   // 开始时间（毫秒）
    let end: Int     // 结束时间（毫秒）
    let text: String // 单词文本
}
```

## 验证方法

### 方法 1: 查看 Firestore 中实际存储的数据

1. 打开 Firebase Console
2. 进入 Firestore Database
3. 找到 `songs` 集合
4. 选择一个已完成的歌曲文档
5. 查看 `lyricsSections` 字段的完整结构

### 方法 2: 运行验证脚本

```bash
cd "/Users/wangbin/Desktop/MyTune AI/functions"
export http_proxy=http://127.0.0.1:10808
export https_proxy=$http_proxy
export MUREKA_API_KEY=your_api_key_here
node verify-lyrics-structure.js
```

### 方法 3: 在代码中添加临时日志

在 `functions/src/index.ts` 的 `pollMurekaTask` 函数中，添加：

```typescript
if (taskData.choices?.[0]?.lyrics_sections) {
  console.log('📝 lyrics_sections 完整结构:');
  console.log(JSON.stringify(taskData.choices[0].lyrics_sections, null, 2));
}
```

## 需要验证的关键点

1. ✅ `lyrics_sections` 是否为数组
2. ❓ 每个 section 是否包含 `lines` 数组
3. ❓ 每个 line 是否包含 `words` 数组（单词级时间戳）
4. ❓ `words` 数组中的每个 word 是否包含 `start`, `end`, `text` 字段

## 预期数据结构（基于代码定义）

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
          "text": "I hear your voice in the silence",
          "words": [  // ⭐ 关键：是否包含此字段
            {
              "start": 0,
              "end": 500,
              "text": "I"
            },
            {
              "start": 500,
              "end": 1000,
              "text": "hear"
            }
            // ... 更多单词
          ]
        }
      ]
    }
  ]
}
```

## 验证结果判断

- **如果 `words` 字段存在**：✅ 支持单词级同步，可以实现逐字高亮
- **如果 `words` 字段不存在**：⚠️ 只支持分段/行级同步，需要实现分段级滚动
