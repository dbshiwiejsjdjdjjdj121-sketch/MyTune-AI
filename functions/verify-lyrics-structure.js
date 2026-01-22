// verify-lyrics-structure.js
// 只读验证脚本：检查 Mureka API 返回的 lyrics_sections 数据结构
// 不修改任何代码，只用于验证

const https = require('https');
const http = require('http');

// ⚠️ 从环境变量读取 API Key
const MUREKA_API_KEY = process.env.MUREKA_API_KEY;

if (!MUREKA_API_KEY) {
  console.error('❌ 错误: 请设置 MUREKA_API_KEY 环境变量');
  console.error('   使用方法: MUREKA_API_KEY=your_key node verify-lyrics-structure.js');
  process.exit(1);
}

// 使用简短的测试歌词（快速生成）
const TEST_LYRICS = `I hear your voice in the silence
Telling me everything will be fine
Through the darkness, I'll find my way
Together we'll make it through today`;

const TEST_PROMPT = "r&b, slow tempo, female vocal, soft piano, calming, healing, emotional, intimate";

/**
 * 发送 HTTP 请求（支持代理）
 */
function makeRequest(url, options, body = null) {
  return new Promise((resolve, reject) => {
    const urlObj = new URL(url);
    // 清理 API Key（移除可能的换行符和空格）
    const cleanApiKey = (MUREKA_API_KEY || '').trim().replace(/\n/g, '').replace(/\r/g, '');
    
    const requestOptions = {
      hostname: urlObj.hostname,
      port: urlObj.port || 443,
      path: urlObj.pathname + urlObj.search,
      method: options.method || 'GET',
      headers: {
        'Authorization': `Bearer ${cleanApiKey}`,
        'Content-Type': 'application/json',
        ...options.headers,
      },
    };

    // 支持代理
    if (process.env.https_proxy) {
      const proxyUrl = new URL(process.env.https_proxy);
      requestOptions.hostname = proxyUrl.hostname;
      requestOptions.port = proxyUrl.port || 443;
      requestOptions.path = url;
      requestOptions.headers['Host'] = urlObj.hostname;
    }

    const protocol = urlObj.protocol === 'https:' ? https : http;
    const req = protocol.request(requestOptions, (res) => {
      let data = '';

      res.on('data', (chunk) => {
        data += chunk;
      });

      res.on('end', () => {
        try {
          const jsonData = JSON.parse(data);
          resolve({ status: res.statusCode, data: jsonData });
        } catch (e) {
          resolve({ status: res.statusCode, data: data });
        }
      });
    });

    req.on('error', (error) => {
      reject(error);
    });

    if (body) {
      req.write(JSON.stringify(body));
    }

    req.end();
  });
}

/**
 * 深度打印对象结构（用于分析）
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
    console.log(prefix + `${typeof obj}: ${String(obj).substring(0, 100)}`);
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
 * 主函数
 */
async function main() {
  console.log('🔍 开始验证 Mureka API lyrics_sections 数据结构...\n');
  console.log('📝 测试歌词长度:', TEST_LYRICS.split(/\s+/).length, '词');
  console.log('---\n');

  try {
    // 1. 生成歌曲
    console.log('📤 Step 1: 调用 Mureka API 生成歌曲...');
    const generateResponse = await makeRequest(
      'https://api.mureka.ai/v1/song/generate',
      { method: 'POST' },
      {
        lyrics: TEST_LYRICS,
        prompt: TEST_PROMPT,
        model: "auto",
        n: 1,
      }
    );

    if (generateResponse.status !== 200) {
      throw new Error(`生成失败: ${generateResponse.status}`);
    }

    const taskId = generateResponse.data.id || generateResponse.data.task_id;
    if (!taskId) {
      throw new Error('未获取到 task ID');
    }

    console.log(`✅ 任务 ID: ${taskId}\n`);

    // 2. 轮询状态（最多 60 次，每次 5 秒）
    console.log('🔄 Step 2: 轮询任务状态...');
    let result = null;
    const maxAttempts = 60;

    for (let attempt = 0; attempt < maxAttempts; attempt++) {
      const queryResponse = await makeRequest(
        `https://api.mureka.ai/v1/song/query/${taskId}`,
        { method: 'GET' }
      );

      if (queryResponse.status !== 200) {
        throw new Error(`查询失败: ${queryResponse.status}`);
      }

      const taskData = queryResponse.data;
      const status = taskData.status || taskData.state;

      if (status === 'completed' || status === 'succeeded') {
        result = taskData;
        console.log(`✅ 任务完成 (尝试 ${attempt + 1}/${maxAttempts})\n`);
        break;
      }

      if (status === 'failed' || status === 'error') {
        throw new Error(`任务失败: ${taskData.error || JSON.stringify(taskData)}`);
      }

      if (attempt < maxAttempts - 1) {
        process.stdout.write(`⏳ 状态: ${status} (${attempt + 1}/${maxAttempts})...\r`);
        await new Promise(resolve => setTimeout(resolve, 5000));
      }
    }

    if (!result) {
      throw new Error('轮询超时');
    }

    // 3. 分析 lyrics_sections 结构
    console.log('\n📊 Step 3: 分析 lyrics_sections 数据结构...\n');
    
    const lyricsSections = result.choices?.[0]?.lyrics_sections;
    
    if (!lyricsSections) {
      console.log('❌ 未找到 lyrics_sections 字段');
      console.log('📋 choices[0] 的字段:', Object.keys(result.choices?.[0] || {}));
      process.exit(1);
    }

    console.log('✅ 找到 lyrics_sections 字段\n');
    console.log('📐 数据结构概览:');
    printStructure(lyricsSections, '', 10, 0);

    console.log('\n\n📝 详细内容 (JSON):');
    console.log(JSON.stringify(lyricsSections, null, 2));

    // 4. 检查是否包含单词级时间戳
    console.log('\n\n🔍 Step 4: 检查单词级时间戳支持...\n');
    
    let hasWordLevelTimestamps = false;
    let sectionCount = 0;
    let lineCount = 0;
    let wordCount = 0;

    if (Array.isArray(lyricsSections)) {
      sectionCount = lyricsSections.length;
      console.log(`📊 共有 ${sectionCount} 个 section\n`);

      for (let i = 0; i < lyricsSections.length; i++) {
        const section = lyricsSections[i];
        console.log(`Section ${i + 1}:`);
        console.log(`  - section_type: ${section.section_type || section.sectionType || 'N/A'}`);
        console.log(`  - start: ${section.start}ms`);
        console.log(`  - end: ${section.end}ms`);

        if (section.lines && Array.isArray(section.lines)) {
          lineCount += section.lines.length;
          console.log(`  - lines: ${section.lines.length} 行`);

          // 检查第一行是否有 words 字段
          if (section.lines.length > 0) {
            const firstLine = section.lines[0];
            if (firstLine.words && Array.isArray(firstLine.words)) {
              hasWordLevelTimestamps = true;
              wordCount += firstLine.words.length;
              console.log(`  - ✅ 第一行包含 words 数组 (${firstLine.words.length} 个单词)`);
              console.log(`    示例单词:`, JSON.stringify(firstLine.words[0], null, 2));
            } else {
              console.log(`  - ❌ 第一行不包含 words 字段`);
              console.log(`    第一行字段:`, Object.keys(firstLine));
            }
          }
        } else {
          console.log(`  - ❌ 不包含 lines 字段`);
          console.log(`    Section 字段:`, Object.keys(section));
        }
        console.log('');
      }
    } else {
      console.log('⚠️ lyrics_sections 不是数组格式');
      console.log('类型:', typeof lyricsSections);
      console.log('内容:', JSON.stringify(lyricsSections, null, 2));
    }

    // 5. 总结
    console.log('\n\n📋 验证总结:');
    console.log('─'.repeat(50));
    console.log(`✅ lyrics_sections 字段存在: 是`);
    console.log(`📊 Section 数量: ${sectionCount}`);
    console.log(`📝 Line 数量: ${lineCount}`);
    console.log(`🔤 单词级时间戳: ${hasWordLevelTimestamps ? '✅ 支持' : '❌ 不支持'}`);
    if (hasWordLevelTimestamps) {
      console.log(`📊 示例单词数量: ${wordCount}`);
    }
    console.log('─'.repeat(50));

    if (hasWordLevelTimestamps) {
      console.log('\n🎉 结论: Mureka API 支持单词级时间戳，可以实现逐字高亮！');
    } else {
      console.log('\n⚠️  结论: Mureka API 只支持分段/行级时间戳，需要实现分段级同步。');
    }

  } catch (error) {
    console.error('\n❌ 验证失败:', error.message);
    if (error.stack) {
      console.error('堆栈:', error.stack);
    }
    process.exit(1);
  }
}

// 运行验证
main();
