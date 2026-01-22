// test-mureka-api.js
// 测试 Mureka API 的 generate 接口并轮询状态

const https = require('https');
const http = require('http');

// ⚠️ 从环境变量读取 API Key
const MUREKA_API_KEY = process.env.MUREKA_API_KEY || 'YOUR_API_KEY_HERE';

// 测试用的歌词（约 3 分钟长度，200-250 词）
const TEST_LYRICS = `I hear the whispers in the night
Telling me everything will be alright
Through the darkness, through the pain
I'll find my way back home again

When the world feels heavy on my shoulders
I'll remember I'm not alone
You're here with me, holding my hand
Together we'll make it through this land

The stars above are shining bright
Guiding me through this endless night
I know tomorrow brings new light
And everything will be alright

So let me sing this song for you
A melody of hope and truth
We'll dance together in the rain
And find our peace again

When shadows fall and hope seems lost
I'll be your anchor in the storm
Through every trial, every test
We'll find our way to happiness`;

const TEST_PROMPT = "r&b, slow tempo, female vocal, soft piano, ambient background, calming, healing, emotional, intimate, around 3 minutes";

/**
 * 发送 HTTP 请求
 */
function makeRequest(url, options, body = null) {
  return new Promise((resolve, reject) => {
    const urlObj = new URL(url);
    const requestOptions = {
      hostname: urlObj.hostname,
      port: urlObj.port || 443,
      path: urlObj.pathname + urlObj.search,
      method: options.method || 'GET',
      headers: {
        'Authorization': `Bearer ${MUREKA_API_KEY}`,
        'Content-Type': 'application/json',
        ...options.headers,
      },
    };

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
 * 调用 Mureka API 生成歌曲
 */
async function generateSong() {
  console.log('🎵 开始调用 Mureka API 生成歌曲...\n');
  console.log('📝 歌词长度:', TEST_LYRICS.split(/\s+/).length, '词');
  console.log('🎹 Prompt:', TEST_PROMPT);
  console.log('---\n');

  const requestBody = {
    lyrics: TEST_LYRICS,
    prompt: TEST_PROMPT,
    model: "auto",
    n: 1,  // 只生成 1 首歌
  };

  console.log('📤 请求体:', JSON.stringify(requestBody, null, 2));
  console.log('---\n');

  try {
    const response = await makeRequest(
      'https://api.mureka.ai/v1/song/generate',
      { method: 'POST' },
      requestBody
    );

    console.log('✅ 生成请求响应:');
    console.log('   状态码:', response.status);
    console.log('   响应数据:', JSON.stringify(response.data, null, 2));
    console.log('---\n');

    if (response.status !== 200) {
      throw new Error(`API 返回错误: ${response.status} - ${JSON.stringify(response.data)}`);
    }

    // Mureka API 返回的是 id 字段，不是 task_id
    const taskId = response.data.id || response.data.task_id;
    if (!taskId) {
      throw new Error('响应中没有 id 或 task_id 字段');
    }

    console.log('✅ 获取到任务 ID:', taskId);
    return taskId;
  } catch (error) {
    console.error('❌ 生成请求失败:', error.message);
    throw error;
  }
}

/**
 * 轮询任务状态
 */
async function pollTaskStatus(taskId) {
  console.log(`🔄 开始轮询任务状态: ${taskId}\n`);

  const maxAttempts = 60;  // 最多轮询 60 次
  const intervalMs = 5000; // 每 5 秒轮询一次

  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    try {
      const response = await makeRequest(
        `https://api.mureka.ai/v1/song/query/${taskId}`,
        { method: 'GET' }
      );

      console.log(`📊 轮询 #${attempt + 1} (${new Date().toISOString()}):`);
      console.log('   状态码:', response.status);
      
      // ⭐ 完整打印响应结构
      console.log('   完整响应 JSON:');
      console.log(JSON.stringify(response.data, null, 2));
      console.log('---\n');

      if (response.status !== 200) {
        throw new Error(`查询失败: ${response.status} - ${JSON.stringify(response.data)}`);
      }

      const taskData = response.data;
      // Mureka API 状态可能是: preparing, processing, completed, failed
      const status = taskData.status || taskData.state;
      
      console.log('   当前状态:', status);

      // ⭐ 检查 processing 状态下是否有 audio_url
      if (status === 'processing' || status === 'Processing') {
        console.log('⚠️  状态: PROCESSING');
        console.log('   检查是否有 audio_url:');
        
        // 检查各种可能的字段名
        const audioUrlFields = [
          'audio_url',
          'audioUrl',
          'result.audio_url',
          'result.audioUrl',
          'songs[0].audio_url',
          'songs[0].audioUrl',
        ];

        let foundAudioUrl = false;
        for (const field of audioUrlFields) {
          const value = getNestedValue(taskData, field);
          if (value) {
            console.log(`   ✅ 找到 audio_url (${field}): ${value}`);
            foundAudioUrl = true;
          }
        }

        if (!foundAudioUrl) {
          console.log('   ❌ processing 状态下没有找到 audio_url');
        }
        console.log('---\n');
      }

      // ⭐ 检查是否完成
      if (status === 'completed' || status === 'succeeded' || status === 'Completed' || status === 'Succeeded') {
        console.log('✅ 任务完成！\n');
        
        // ⭐ 完整打印成功后的 JSON 结构
        console.log('📦 完整响应结构:');
        console.log(JSON.stringify(taskData, null, 2));
        console.log('---\n');

        // ⭐ 重点检查歌词字段是否带有时间戳相关关键字
        console.log('🔍 检查歌词时间戳字段:');
        const lyricsFields = findFieldsWithKeywords(taskData, ['lyrics', 'lyric', 'text', 'song']);
        
        for (const field of lyricsFields) {
          const value = getNestedValue(taskData, field);
          if (value) {
            console.log(`\n   字段: ${field}`);
            
            // 检查是否是对象/数组，可能包含时间戳
            if (typeof value === 'object') {
              console.log('   类型: 对象/数组');
              console.log('   内容:', JSON.stringify(value, null, 2));
              
              // 检查是否包含时间戳相关字段
              const timestampKeywords = ['timestamp', 'start_ms', 'offset', 'time', 'start', 'end', 'duration'];
              const foundKeywords = findKeywordsInObject(value, timestampKeywords);
              if (foundKeywords.length > 0) {
                console.log(`   ✅ 找到时间戳相关字段: ${foundKeywords.join(', ')}`);
              } else {
                console.log('   ❌ 未找到时间戳相关字段');
              }
            } else {
              console.log('   类型: 字符串');
              console.log('   内容:', value.substring(0, 200) + (value.length > 200 ? '...' : ''));
            }
          }
        }

        // 检查所有可能的时间戳字段
        console.log('\n🔍 全局搜索时间戳相关字段:');
        const timestampFields = findFieldsWithKeywords(taskData, ['timestamp', 'start_ms', 'offset', 'time', 'start', 'end', 'duration']);
        if (timestampFields.length > 0) {
          console.log('   找到的字段:');
          timestampFields.forEach(field => {
            const value = getNestedValue(taskData, field);
            console.log(`   - ${field}: ${JSON.stringify(value)}`);
          });
        } else {
          console.log('   ❌ 未找到任何时间戳相关字段');
        }

        return taskData;
      }

      // ⭐ 检查是否失败
      if (status === 'failed' || status === 'Failed' || status === 'error' || status === 'Error') {
        throw new Error(`任务失败: ${taskData.error || JSON.stringify(taskData)}`);
      }

      // 等待后继续轮询
      if (attempt < maxAttempts - 1) {
        console.log(`⏳ 等待 ${intervalMs / 1000} 秒后继续轮询...\n`);
        await new Promise(resolve => setTimeout(resolve, intervalMs));
      }
    } catch (error) {
      console.error(`❌ 轮询失败 (尝试 #${attempt + 1}):`, error.message);
      if (attempt < maxAttempts - 1) {
        await new Promise(resolve => setTimeout(resolve, intervalMs));
      } else {
        throw error;
      }
    }
  }

  throw new Error('轮询超时（5分钟）');
}

/**
 * 获取嵌套对象的值
 */
function getNestedValue(obj, path) {
  const keys = path.split(/[\.\[\]]/).filter(k => k);
  let current = obj;
  for (const key of keys) {
    if (current == null) return null;
    current = current[key];
  }
  return current;
}

/**
 * 查找包含关键字的字段
 */
function findFieldsWithKeywords(obj, keywords, prefix = '') {
  const results = [];
  
  if (typeof obj !== 'object' || obj === null) {
    return results;
  }

  for (const key in obj) {
    const fullPath = prefix ? `${prefix}.${key}` : key;
    const value = obj[key];

    // 检查字段名是否包含关键字
    const keyLower = key.toLowerCase();
    if (keywords.some(kw => keyLower.includes(kw.toLowerCase()))) {
      results.push(fullPath);
    }

    // 递归搜索嵌套对象
    if (typeof value === 'object' && value !== null && !Array.isArray(value)) {
      results.push(...findFieldsWithKeywords(value, keywords, fullPath));
    } else if (Array.isArray(value)) {
      value.forEach((item, index) => {
        if (typeof item === 'object' && item !== null) {
          results.push(...findFieldsWithKeywords(item, keywords, `${fullPath}[${index}]`));
        }
      });
    }
  }

  return results;
}

/**
 * 在对象中查找关键字
 */
function findKeywordsInObject(obj, keywords) {
  const found = [];
  
  function search(value, path = '') {
    if (typeof value === 'object' && value !== null) {
      for (const key in value) {
        const keyLower = key.toLowerCase();
        if (keywords.some(kw => keyLower.includes(kw.toLowerCase()))) {
          found.push(key);
        }
        search(value[key], `${path}.${key}`);
      }
    }
  }

  search(obj);
  return found;
}

/**
 * 主函数
 */
async function main() {
  if (!MUREKA_API_KEY || MUREKA_API_KEY === 'YOUR_API_KEY_HERE') {
    console.error('❌ 错误: 请设置 MUREKA_API_KEY 环境变量');
    console.error('   使用方法: MUREKA_API_KEY=your_key node test-mureka-api.js');
    process.exit(1);
  }

  try {
    // 1. 生成歌曲
    const taskId = await generateSong();

    // 2. 轮询状态
    const result = await pollTaskStatus(taskId);

    // 3. 打印最终结果
    console.log('\n🎉 测试完成！');
    console.log('📋 最终结果摘要:');
    console.log('   Task ID:', taskId);
    console.log('   状态:', result.status || result.state);
    
    // 提取音频 URL（Mureka API 返回在 choices[0].url）
    const audioUrl = result.choices?.[0]?.url || 
                     result.choices?.[0]?.wav_url ||
                     result.choices?.[0]?.flac_url ||
                     result.audio_url || 
                     result.result?.audio_url || 
                     result.songs?.[0]?.audio_url;
    
    if (audioUrl) {
      console.log('   ✅ 音频 URL (MP3):', audioUrl);
      if (result.choices?.[0]?.wav_url) {
        console.log('   ✅ 音频 URL (WAV):', result.choices[0].wav_url);
      }
      if (result.choices?.[0]?.flac_url) {
        console.log('   ✅ 音频 URL (FLAC):', result.choices[0].flac_url);
      }
      console.log('   ⏱️  歌曲时长:', result.choices?.[0]?.duration ? `${(result.choices[0].duration / 1000).toFixed(1)} 秒` : '未知');
    } else {
      console.log('   ⚠️  未找到音频 URL');
    }
    
    // 打印时间戳信息摘要
    if (result.choices?.[0]?.lyrics_sections) {
      console.log('\n   📝 歌词时间戳摘要:');
      console.log(`   - 共有 ${result.choices[0].lyrics_sections.length} 个 section`);
      result.choices[0].lyrics_sections.forEach((section, idx) => {
        console.log(`   - Section ${idx + 1} (${section.section_type}): ${(section.start / 1000).toFixed(1)}s - ${(section.end / 1000).toFixed(1)}s`);
        if (section.lines) {
          console.log(`     包含 ${section.lines.length} 行歌词`);
        }
      });
    }

  } catch (error) {
    console.error('\n❌ 测试失败:', error.message);
    process.exit(1);
  }
}

// 运行测试
main();
