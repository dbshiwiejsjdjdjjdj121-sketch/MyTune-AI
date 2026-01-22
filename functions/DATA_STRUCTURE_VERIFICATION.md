# Mureka API lyrics_sections 数据结构验证指南

## 📊 当前状态总结

### ✅ 已确认的信息

1. **字段存在性**
   - ✅ `lyrics_sections` 字段存在于 API 响应中
   - ✅ 日志确认：`📋 First choice keys: [ 'url', 'flac_url', 'duration', 'lyrics_sections', 'id', 'wav_url' ]`
   - ✅ 代码已正确获取并保存到 Firestore

2. **代码结构定义**
   - ✅ 后端：`taskData.choices?.[0]?.lyrics_sections`
   - ✅ 前端：已定义完整数据结构（包含 `words` 字段）
   - ✅ 数据已保存：`updateData.lyricsSections = murekaResult.lyricsSections`

### ❓ 待验证的关键点

**单词级时间戳支持：**
- ❓ `lyrics_sections[].lines[].words` 字段是否存在？
- ❓ `words[]` 数组的结构是否包含 `start`, `end`, `text`？

---

## 🔍 验证方法（3 种）

### 方法 1: Firebase Console（推荐 ⭐）

**步骤：**

1. 打开 [Firebase Console](https://console.firebase.google.com/)
2. 选择项目：**mytune-ai**
3. 左侧菜单 → **Firestore Database**
4. 点击 `songs` 集合
5. 选择一个状态为 `completed` 的歌曲文档
6. 找到 `lyricsSections` 字段，点击查看完整 JSON

**检查要点：**

查看第一个 section 的第一个 line：
```json
{
  "lyricsSections": [
    {
      "section_type": "verse",
      "lines": [
        {
          "text": "I hear your voice",
          "words": [  // ⭐ 检查这里是否存在
            { "start": 0, "end": 300, "text": "I" }
          ]
        }
      ]
    }
  ]
}
```

**判断标准：**
- ✅ 如果看到 `words` 字段 → 支持单词级时间戳
- ❌ 如果没有 `words` 字段 → 只支持行级时间戳

---

### 方法 2: 查看最新生成的歌曲

从你的日志中，最新的歌曲 ID 是：`8FPrR8GdGHwoK8SgGWgn`

在 Firebase Console 中：
1. 进入 `songs` 集合
2. 搜索或找到文档 ID：`8FPrR8GdGHwoK8SgGWgn`
3. 查看 `lyricsSections` 字段

---

### 方法 3: 添加临时日志（需要重新部署）

如果无法访问 Firebase Console，可以在代码中添加临时日志：

**在 `functions/src/index.ts` 第 1196 行之后添加：**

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
    if (firstSection?.lines?.[0]) {
      console.log('第一行字段:', Object.keys(firstSection.lines[0]));
    }
  }
}
```

然后：
1. 重新部署：`firebase deploy --only functions:processGenerateSong`
2. 生成一首新歌
3. 查看日志：`firebase functions:log --only processGenerateSong | grep -A 100 "lyrics_sections"`

---

## 📋 预期数据结构

### 情况 A: 支持单词级时间戳（最佳）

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
          "words": [
            {
              "start": 0,
              "end": 300,
              "text": "I"
            },
            {
              "start": 300,
              "end": 800,
              "text": "hear"
            },
            {
              "start": 800,
              "end": 1200,
              "text": "your"
            }
            // ... 更多单词
          ]
        }
      ]
    }
  ]
}
```

**特征：**
- ✅ `lines[].words` 字段存在
- ✅ `words[]` 是数组
- ✅ 每个 word 包含 `start`, `end`, `text`

### 情况 B: 只支持行级时间戳（次优）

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
          "text": "I hear your voice in the silence"
          // ❌ 没有 words 字段
        }
      ]
    }
  ]
}
```

**特征：**
- ❌ `lines[].words` 字段不存在
- ✅ 只有 `lines[].text` 和 `lines[].start/end`

---

## 🎯 验证结果判断

### ✅ 情况 A: 包含 `words` 字段

**结论：**
- ✅ Mureka API **支持单词级时间戳**
- ✅ 可以实现**逐字高亮**效果
- ✅ 方案完全可行

**实现方案：**
- 使用 `words` 数组实现逐字同步
- 每个单词根据 `start/end` 时间戳高亮

### ⚠️ 情况 B: 不包含 `words` 字段

**结论：**
- ⚠️ Mureka API **只支持行级时间戳**
- ⚠️ 可以实现**逐行高亮**效果
- ⚠️ 无法实现逐字高亮（但可以实现逐行高亮）

**实现方案：**
- 使用 `lines[].start/end` 实现行级同步
- 整行歌词根据时间戳高亮
- 可以通过文本分割估算单词位置（但不够精确）

---

## 💡 建议

1. **优先使用方法 1**（Firebase Console）
   - 最快、最准确
   - 不需要修改代码
   - 可以直接查看完整结构

2. **验证完成后**
   - 告诉我结果（有 `words` 还是没有）
   - 我会根据实际情况调整实现方案

3. **如果无法访问 Firebase Console**
   - 使用方法 3（添加临时日志）
   - 或者告诉我，我可以帮你添加日志代码

---

## 📝 下一步

请你在 Firebase Console 中查看 `lyricsSections` 字段，然后告诉我：
1. 是否包含 `words` 字段？
2. 如果包含，`words` 数组的结构是什么？

或者，如果你无法访问 Firebase Console，我可以帮你添加临时日志代码来验证。
