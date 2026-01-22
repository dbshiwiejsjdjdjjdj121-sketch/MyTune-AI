// query-firestore-data.js
// 只读查询脚本：从 Firestore 查询 lyricsSections 数据结构
// 不修改任何代码，只用于验证

const admin = require('firebase-admin');

// 初始化 Firebase Admin（使用默认凭据）
try {
  // 明确指定项目 ID
  admin.initializeApp({
    projectId: 'mytune-ai'
  });
} catch (e) {
  // 如果已经初始化，忽略错误
  if (!e.message.includes('already exists')) {
    console.error('初始化错误:', e.message);
  }
}

const db = admin.firestore();

/**
 * 查询并分析 lyricsSections 结构
 */
async function queryLyricsStructure() {
  console.log('🔍 开始查询 Firestore 中的 lyricsSections 数据结构...\n');

  try {
    // 方法 1: 先列出所有歌曲（限制 10 首）
    console.log('📋 方法 1: 列出所有歌曲（最多 10 首）...\n');
    const allSongsSnapshot = await db.collection('songs').limit(10).get();
    
    if (allSongsSnapshot.empty) {
      console.log('❌ songs 集合为空');
      return;
    }

    console.log(`✅ 找到 ${allSongsSnapshot.size} 首歌曲\n`);

    // 方法 2: 直接查询已知的歌曲 ID（从日志中获取的）
    const songIds = [
      '8FPrR8GdGHwoK8SgGWgn',  // 最近的歌曲
      '1ltGTba19KeGbKkRPinq',  // 另一首歌曲
      'vwcwxjzVXMZSDk5tsMgt',  // 更早的歌曲
      'lasOYGX4VUH3P6S26DNr',  // 其他歌曲
      '4IyzsDqBrhTHxaLU1JiG',  // 其他歌曲
    ];

    console.log(`📋 方法 2: 查询 ${songIds.length} 首已知歌曲...\n`);

    // 先尝试查询已知 ID
    for (const songId of songIds) {
      const docRef = db.collection('songs').doc(songId);
      const doc = await docRef.get();
      
      if (!doc.exists) {
        continue;
      }

      const songData = doc.data();
      
      console.log(`📝 歌曲 ID: ${songId}`);
      console.log(`   - 标题: ${songData.title || 'N/A'}`);
      console.log(`   - 状态: ${songData.status}`);
      console.log(`   - 完成时间: ${songData.completedAt || 'N/A'}`);
      
      // 检查是否有 lyricsSections
      if (songData.lyricsSections) {
        console.log(`\n   ✅ 找到 lyricsSections 字段\n`);
        
        // 打印完整结构
        console.log('   📐 数据结构概览:');
        printStructure(songData.lyricsSections, '   ', 10, 0);
        
        // 详细分析
        console.log('\n   📊 详细分析:');
        analyzeLyricsStructure(songData.lyricsSections, '   ');
        
        // 打印完整 JSON
        console.log('\n   📄 完整 JSON:');
        console.log(JSON.stringify(songData.lyricsSections, null, 2));
        
        // 找到后退出
        return;
      } else {
        console.log(`   ⚠️ 未找到 lyricsSections 字段`);
        console.log(`   可用字段:`, Object.keys(songData).join(', '));
        console.log('');
      }
    }
    
    // 如果已知 ID 都没有，尝试从列表中的歌曲
    console.log('\n📋 方法 3: 从列表中的歌曲查找...\n');
    for (const doc of allSongsSnapshot.docs) {
      const songData = doc.data();
      
      if (songData.lyricsSections) {
        console.log(`📝 歌曲 ID: ${doc.id}`);
        console.log(`   - 标题: ${songData.title || 'N/A'}`);
        console.log(`   - 状态: ${songData.status}`);
        
        console.log(`\n   ✅ 找到 lyricsSections 字段\n`);
        
        // 打印完整结构
        console.log('   📐 数据结构概览:');
        printStructure(songData.lyricsSections, '   ', 10, 0);
        
        // 详细分析
        console.log('\n   📊 详细分析:');
        analyzeLyricsStructure(songData.lyricsSections, '   ');
        
        // 打印完整 JSON
        console.log('\n   📄 完整 JSON:');
        console.log(JSON.stringify(songData.lyricsSections, null, 2));
        
        return;
      }
    }
    
    console.log('❌ 所有查询的歌曲都没有 lyricsSections 字段');

  } catch (error) {
    console.error('❌ 查询失败:', error.message);
    if (error.stack) {
      console.error('堆栈:', error.stack);
    }
  }
}

/**
 * 打印对象结构
 */
function printStructure(obj, prefix = '', maxDepth = 5, currentDepth = 0) {
  if (currentDepth >= maxDepth) {
    console.log(prefix + '... (max depth reached)');
    return;
  }

  if (obj === null || obj === undefined) {
    console.log(prefix + 'null/undefined');
    return;
  }

  if (Array.isArray(obj)) {
    console.log(prefix + `[Array(${obj.length})]`);
    if (obj.length > 0) {
      console.log(prefix + '  └─ [0]:');
      printStructure(obj[0], prefix + '    ', maxDepth, currentDepth + 1);
    }
    return;
  }

  if (typeof obj !== 'object') {
    const str = String(obj);
    console.log(prefix + `${typeof obj}: ${str.substring(0, 80)}${str.length > 80 ? '...' : ''}`);
    return;
  }

  const keys = Object.keys(obj);
  console.log(prefix + `{Object with ${keys.length} keys}`);
  
  for (const key of keys) {
    const value = obj[key];
    const isComplex = typeof value === 'object' && value !== null;
    const marker = isComplex ? '├─' : '└─';
    console.log(prefix + `  ${marker} ${key}:`);
    printStructure(value, prefix + (isComplex ? '  │ ' : '    '), maxDepth, currentDepth + 1);
  }
}

/**
 * 分析 lyricsSections 结构
 */
function analyzeLyricsStructure(lyricsSections, prefix = '') {
  if (!lyricsSections) {
    console.log(prefix + '❌ lyricsSections 为空');
    return;
  }

  if (!Array.isArray(lyricsSections)) {
    console.log(prefix + `⚠️ lyricsSections 不是数组，类型: ${typeof lyricsSections}`);
    return;
  }

  console.log(prefix + `📊 共有 ${lyricsSections.length} 个 section\n`);

  let totalLines = 0;
  let totalWords = 0;
  let hasWordLevelTimestamps = false;

  lyricsSections.forEach((section, sectionIdx) => {
    console.log(prefix + `Section ${sectionIdx + 1}:`);
    console.log(prefix + `  - section_type: ${section.section_type || section.sectionType || 'N/A'}`);
    console.log(prefix + `  - start: ${section.start}ms (${(section.start / 1000).toFixed(2)}s)`);
    console.log(prefix + `  - end: ${section.end}ms (${(section.end / 1000).toFixed(2)}s)`);

    if (section.lines && Array.isArray(section.lines)) {
      const lineCount = section.lines.length;
      totalLines += lineCount;
      console.log(prefix + `  - lines: ${lineCount} 行`);

      // 检查第一行是否有 words
      if (section.lines.length > 0) {
        const firstLine = section.lines[0];
        console.log(prefix + `  - 第一行文本: "${firstLine.text || 'N/A'}"`);
        console.log(prefix + `  - 第一行时间: ${firstLine.start}ms - ${firstLine.end}ms`);

        if (firstLine.words && Array.isArray(firstLine.words)) {
          hasWordLevelTimestamps = true;
          const wordCount = firstLine.words.length;
          totalWords += wordCount;
          console.log(prefix + `  - ✅ 第一行包含 words 数组 (${wordCount} 个单词)`);
          
          if (firstLine.words.length > 0) {
            const firstWord = firstLine.words[0];
            console.log(prefix + `    示例单词:`, JSON.stringify(firstWord, null, 2));
          }
        } else {
          console.log(prefix + `  - ❌ 第一行不包含 words 字段`);
          console.log(prefix + `    第一行字段:`, Object.keys(firstLine));
        }
      }
    } else {
      console.log(prefix + `  - ❌ 不包含 lines 字段`);
      console.log(prefix + `    Section 字段:`, Object.keys(section));
    }
    console.log('');
  });

  // 总结
  console.log(prefix + '📋 总结:');
  console.log(prefix + `  - Section 数量: ${lyricsSections.length}`);
  console.log(prefix + `  - Line 总数: ${totalLines}`);
  console.log(prefix + `  - 单词级时间戳: ${hasWordLevelTimestamps ? '✅ 支持' : '❌ 不支持'}`);
  if (hasWordLevelTimestamps) {
    console.log(prefix + `  - 示例单词数量: ${totalWords}`);
  }
}

// 运行查询
queryLyricsStructure()
  .then(() => {
    console.log('\n✅ 查询完成');
    process.exit(0);
  })
  .catch((error) => {
    console.error('\n❌ 查询失败:', error);
    process.exit(1);
  });
