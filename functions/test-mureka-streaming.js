// test-mureka-streaming.js
// 测试 Mureka API 的 streaming 功能，检查 running 状态下是否有 stream_url

const https = require('https');
const http = require('http');

// ⚠️ 从环境变量读取 API Key，并清理换行符和特殊字符
const MUREKA_API_KEY = (process.env.MUREKA_API_KEY || 'YOUR_API_KEY_HERE')
  .trim()
  .replace(/\n/g, '')
  .replace(/\r/g, '')
  .replace(/\s+/g, '');  // ✅ 移除所有空白字符

// 测试用的歌词（约 3 分钟长度）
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
    
    // ✅ 确保 API 密钥已清理（再次清理以防万一）
    const cleanApiKey = MUREKA_API_KEY.trim().replace(/\n/g, '').replace(/\r/g, '').replace(/\s+/g, '');
    
    const requestOptions = {
      hostname: urlObj.hostname,
      port: urlObj.port || 443,
      path: urlObj.pathname + urlObj.search,
      method: options.method || 'GET',
      headers: {
        'Authorization': `Bearer ${cleanApiKey}`,  // ✅ 使用清理后的密钥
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
 * 调用 Mureka API 生成歌曲（带 streaming 参数）
 */
async function generateSongWithStreaming() {
  console.log('🎵 开始调用 Mureka API 生成歌曲（启用 streaming）...\n');
  console.log('📝 歌词长度:', TEST_LYRICS.split(/\s+/).length, '词');
  console.log('🎹 Prompt:', TEST_PROMPT);
  console.log('---\n');

  const requestBody = {
    lyrics: TEST_LYRICS,
    prompt: TEST_PROMPT,
    model: "auto",
    n: 1,
    streaming: true,  // ✅ 关键：启用 streaming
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
 * 轮询任务状态（重点检查 streaming 相关字段）
 */
async function pollTaskStatusWithStreaming(taskId) {
  console.log(`🔄 开始轮询任务状态（检查 streaming）: ${taskId}\n`);

  const maxAttempts = 60;  // 最多轮询 60 次
  const intervalMs = 3000; // ✅ 每 3 秒轮询一次（更频繁，以便更快检测到 stream_url）

  let startTime = Date.now();

  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    try {
      const response = await makeRequest(
        `https://api.mureka.ai/v1/song/query/${taskId}`,
        { method: 'GET' }
      );

      const elapsedSeconds = Math.floor((Date.now() - startTime) / 1000);

      console.log(`📊 轮询 #${attempt + 1} (已过去 ${elapsedSeconds} 秒):`);
      console.log('   状态码:', response.status);
      
      if (response.status !== 200) {
        throw new Error(`查询失败: ${response.status} - ${JSON.stringify(response.data)}`);
      }

      const taskData = response.data;
      const status = taskData.status || taskData.state;
      
      console.log('   当前状态:', status);
      console.log('---\n');

      // ✅ 重点检查：streaming 相关字段
      console.log('🔍 检查 streaming 相关字段:');
      
      // 1. 检查 choices[0].stream_url
      if (taskData.choices && taskData.choices.length > 0) {
        const choice = taskData.choices[0];
        console.log('   choices[0] 字段:', Object.keys(choice));
        
        if (choice.stream_url) {
          console.log(`   ✅ 找到 stream_url: ${choice.stream_url}`);
          console.log(`   🎵 可以开始流式播放了！`);
        } else {
          console.log('   ⚠️  choices[0].stream_url 为空或不存在');
        }
        
        // 检查其他可能的流式字段
        if (choice.partial_audio_url) {
          console.log(`   ✅ 找到 partial_audio_url: ${choice.partial_audio_url}`);
        }
        if (choice.m3u8_url) {
          console.log(`   ✅ 找到 m3u8_url: ${choice.m3u8_url}`);
        }
        if (choice.preview_url) {
          console.log(`   ✅ 找到 preview_url: ${choice.preview_url}`);
        }
      } else {
        console.log('   ⚠️  choices 数组为空或不存在');
      }
      
      // 2. 检查根级别的 stream_url
      if (taskData.stream_url) {
        console.log(`   ✅ 找到根级别 stream_url: ${taskData.stream_url}`);
      }
      
      // 3. 检查 progress 字段（如果有）
      if (taskData.progress !== undefined) {
        console.log(`   📊 进度: ${taskData.progress}%`);
      }
      
      // 4. 完整打印响应（用于调试）
      console.log('\n   📦 完整响应 JSON:');
      console.log(JSON.stringify(taskData, null, 2));
      console.log('---\n');

      // ✅ 如果找到 stream_url，立即返回（即使状态还是 running）
      if (taskData.choices?.[0]?.stream_url && taskData.choices[0].stream_url.trim() !== '') {
        console.log('🎉 检测到可用的 stream_url！');
        console.log(`   URL: ${taskData.choices[0].stream_url}`);
        console.log(`   状态: ${status}`);
        console.log(`   已等待: ${elapsedSeconds} 秒`);
        return {
          status: status,
          streamUrl: taskData.choices[0].stream_url,
          fullData: taskData,
          elapsedSeconds: elapsedSeconds
        };
      }

      // ✅ 检查是否完成
      if (status === 'completed' || status === 'succeeded' || status === 'Completed' || status === 'Succeeded') {
        console.log('✅ 任务完成！\n');
        
        // 即使完成了，也检查是否有 stream_url
        const finalStreamUrl = taskData.choices?.[0]?.stream_url;
        if (finalStreamUrl && finalStreamUrl.trim() !== '') {
          console.log(`   🎵 最终 stream_url: ${finalStreamUrl}`);
        }
        
        return {
          status: status,
          streamUrl: finalStreamUrl || null,
          fullData: taskData,
          elapsedSeconds: elapsedSeconds
        };
      }

      // ✅ 检查是否失败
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

  throw new Error('轮询超时（3分钟）');
}

/**
 * 主函数
 */
async function main() {
  // ✅ 清理并验证 API 密钥
  const cleanKey = (process.env.MUREKA_API_KEY || 'YOUR_API_KEY_HERE')
    .trim()
    .replace(/\n/g, '')
    .replace(/\r/g, '')
    .replace(/\s+/g, '');
  
  if (!cleanKey || cleanKey === 'YOUR_API_KEY_HERE' || cleanKey.length < 10) {
    console.error('❌ 错误: 请设置有效的 MUREKA_API_KEY 环境变量');
    console.error('   使用方法: MUREKA_API_KEY=your_key node test-mureka-streaming.js');
    console.error(`   当前密钥长度: ${cleanKey.length}`);
    process.exit(1);
  }
  
  // ✅ 使用清理后的密钥（更新环境变量）
  process.env.MUREKA_API_KEY = cleanKey;

  try {
    console.log('🚀 开始测试 Mureka API Streaming 功能\n');
    console.log('='.repeat(60));
    console.log('测试目标:');
    console.log('1. 验证 streaming: true 参数是否有效');
    console.log('2. 检查 running 状态下是否有 stream_url');
    console.log('3. 记录从开始到 stream_url 可用所需的时间');
    console.log('='.repeat(60));
    console.log('\n');

    // 1. 生成歌曲（带 streaming 参数）
    const taskId = await generateSongWithStreaming();

    // 2. 轮询状态（重点检查 streaming）
    const result = await pollTaskStatusWithStreaming(taskId);

    // 3. 打印最终结果
    console.log('\n🎉 测试完成！');
    console.log('='.repeat(60));
    console.log('📋 最终结果摘要:');
    console.log('   Task ID:', taskId);
    console.log('   最终状态:', result.status);
    console.log('   已等待时间:', result.elapsedSeconds, '秒');
    
    if (result.streamUrl) {
      console.log('   ✅ stream_url 可用:', result.streamUrl);
      console.log('   🎵 可以开始流式播放！');
    } else {
      console.log('   ⚠️  未找到 stream_url');
    }
    
    // 检查完整音频 URL
    const finalAudioUrl = result.fullData.choices?.[0]?.url || 
                         result.fullData.choices?.[0]?.wav_url ||
                         result.fullData.choices?.[0]?.flac_url;
    
    if (finalAudioUrl) {
      console.log('   ✅ 完整音频 URL:', finalAudioUrl);
    }
    
    console.log('='.repeat(60));

  } catch (error) {
    console.error('\n❌ 测试失败:', error.message);
    process.exit(1);
  }
}

// 运行测试
main();
