# 查看 Firestore 中 lyricsSections 数据结构的方法

## 方法 1: 通过 Firebase Console（推荐，最简单）

### 步骤：

1. **打开 Firebase Console**
   - 访问：https://console.firebase.google.com/
   - 选择项目：`mytune-ai`

2. **进入 Firestore Database**
   - 左侧菜单 → **Firestore Database**

3. **查找歌曲文档**
   - 点击 `songs` 集合
   - 选择一个状态为 `completed` 的歌曲文档
   - 从日志中看到的歌曲 ID：
     - `8FPrR8GdGHwoK8SgGWgn`
     - `1ltGTba19KeGbKkRPinq`
     - `vwcwxjzVXMZSDk5tsMgt`

4. **查看 lyricsSections 字段**
   - 在文档中找到 `lyricsSections` 字段
   - 点击字段值，查看完整的 JSON 结构

### 检查要点：

1. **确认字段存在**
   - ✅ `lyricsSections` 字段是否存在？

2. **检查结构层级**
   - ✅ `lyricsSections` 是否为数组？
   - ✅ 第一个元素是否包含 `section_type`, `start`, `end`, `lines` 字段？

3. **检查单词级时间戳（关键）**
   - ✅ `lyricsSections[0].lines[0]` 是否包含 `words` 字段？
   - ✅ 如果包含，`words` 是否为数组？
   - ✅ `words[0]` 是否包含 `start`, `end`, `text` 字段？

### 预期结构示例：

**如果支持单词级时间戳：**
```json
{
  "lyricsSections": [
    {
      "section_type": "verse",
      "start": 0,
      "end": 30000,
      "lines": [
        {
          "start": 0,
          "end": 5000,
          "text": "I hear your voice",
          "words": [  // ⭐ 关键字段
            {
              "start": 0,
              "end": 300,
              "text": "I"
            },
            {
              "start": 300,
              "end": 800,
              "text": "hear"
            }
          ]
        }
      ]
    }
  ]
}
```

**如果只支持行级时间戳：**
```json
{
  "lyricsSections": [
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

---

## 方法 2: 添加临时日志（需要重新部署）

如果 Firebase Console 无法访问，可以在代码中添加临时日志：

在 `functions/src/index.ts` 第 1200 行之前添加：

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
3. 查看日志：`firebase functions:log --only processGenerateSong`

---

## 方法 3: 使用 Firebase CLI（如果已配置权限）

```bash
cd "/Users/wangbin/Desktop/MyTune AI"
firebase firestore:get songs/8FPrR8GdGHwoK8SgGWgn --project mytune-ai
```

---

## 验证结果判断

### ✅ 情况 A: 包含 `words` 字段
- **结论**：支持单词级时间戳
- **可实现**：逐字高亮效果
- **方案**：完全可行

### ⚠️ 情况 B: 不包含 `words` 字段
- **结论**：只支持行级时间戳
- **可实现**：逐行高亮效果
- **方案**：需要调整实现（行级同步）

---

## 建议

**优先使用方法 1**（Firebase Console），因为：
- 不需要修改代码
- 不需要重新部署
- 可以直接查看完整数据结构
- 最快速、最准确

验证完成后，请告诉我结果，我会根据实际情况调整实现方案。
