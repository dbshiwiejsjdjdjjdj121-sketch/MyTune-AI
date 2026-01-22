// test-mureka-ultimate.js
// 终极测试：探测 Mureka API 的隐藏流式功能

const https = require('https');
const http = require('http');

// ⚠️ 清理 API Key
const MUREKA_API_KEY = (process.env.MUREKA_API_KEY || 'YOUR_API_KEY_HERE')
  .trim()
  .replace(/\n/g, '')
  .replace(/\r/g, '')
  .replace(/\s+/g, '');

const TEST_LYRICS = `I hear the whispers in the night
Telling me everything will be alright`;

const TEST_PROMPT = "r&b, slow tempo, female vocal, soft piano";

/**
 * 发送 HTTP 请求（支持自定义请求头和响应处理）
 */
function makeRequest(url, options, body = null) {
  return new Promise((resolve, reject) => {
    const urlObj = new URL(url);
    const cleanApiKey = MUREKA_API_KEY.trim().replace(/\n/g, '').replace(/\r/g, '').replace(/\s+/g, '');
    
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

    const protocol = urlObj.protocol === 'https:' ? https : http;
    const req = protocol.request(requestOptions, (res) => {
      let data = '';

      res.on('data', (chunk) => {
        data += chunk;
      });

      res.on('end', () => {
        // ✅ 如果是 SSE 流，直接返回原始数据
        if (options.expectSSE || res.headers['content-type']?.includes('text/event-stream')) {
          resolve({ 
            status: res.statusCode, 
            data: data, 
            headers: res.headers,
            isSSE: true 
          });
        } else {
          try {
            const jsonData = JSON.parse(data);
            resolve({ 
              status: res.statusCode, 
              data: jsonData, 
              headers: res.headers,
              isSSE: false 
            });
          } catch (e) {
            resolve({ 
              status: res.statusCode, 
              data: data, 
              headers: res.headers,
              isSSE: false 
            });
          }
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
 * 测试 1: 创建请求时添加特殊参数
 */
async function testCreationWithSpecialParams() {
  console.log('🧪 测试 1: 创建请求时添加特殊参数\n');
  
  const testCases = [
    {
      name: 'response_format: bstream',
      body: {
        lyrics: TEST_LYRICS,
        prompt: TEST_PROMPT,
        model: "mureka-7.5",
        n: 1,
        streaming: true,
        response_format: "bstream",  // ✅ 尝试流式格式
      }
    },
    {
      name: 'yield_output: true',
      body: {
        lyrics: TEST_LYRICS,
        prompt: TEST_PROMPT,
        model: "mureka-7.5",
        n: 1,
        streaming: true,
        yield_output: true,  // ✅ 尝试输出流
      }
    },
    {
      name: 'generate_mode: streaming',
      body: {
        lyrics: TEST_LYRICS,
        prompt: TEST_PROMPT,
        model: "mureka-7.5",
        n: 1,
        streaming: true,
        generate_mode: "streaming",  // ✅ 尝试流式模式
      }
    },
    {
      name: 'response_format: url_stream',
      body: {
        lyrics: TEST_LYRICS,
        prompt: TEST_PROMPT,
        model: "mureka-7.5",
        n: 1,
        streaming: true,
        response_format: "url_stream",  // ✅ 尝试 URL 流
      }
    },
  ];

  const results = [];
  
  for (const testCase of testCases) {
    try {
      console.log(`   测试: ${testCase.name}`);
      const response = await makeRequest(
        'https://api.mureka.ai/v1/song/generate',
        { method: 'POST' },
        testCase.body
      );

      if (response.status === 200) {
        const taskId = response.data.id || response.data.task_id;
        console.log(`   ✅ 成功: Task ID = ${taskId}`);
        
        // ✅ 深度检查响应中是否有额外字段
        const allKeys = Object.keys(response.data);
        const standardKeys = ['id', 'created_at', 'model', 'status', 'trace_id'];
        const extraKeys = allKeys.filter(k => !standardKeys.includes(k));
        
        if (extraKeys.length > 0) {
          console.log(`   ⭐ 发现额外字段: ${extraKeys.join(', ')}`);
          extraKeys.forEach(key => {
            console.log(`      ${key}: ${JSON.stringify(response.data[key])}`);
          });
        } else {
          console.log(`   ⚠️  未发现额外字段`);
        }
        
        results.push({
          name: testCase.name,
          taskId: taskId,
          extraKeys: extraKeys,
          fullResponse: response.data
        });
      } else {
        console.log(`   ❌ 失败: ${response.status} - ${JSON.stringify(response.data)}`);
      }
    } catch (error) {
      console.log(`   ❌ 错误: ${error.message}`);
    }
    
    // 等待一下避免请求过快
    await new Promise(resolve => setTimeout(resolve, 1000));
  }
  
  return results;
}

/**
 * 测试 2: 创建请求时添加特殊 Header
 */
async function testCreationWithSpecialHeaders() {
  console.log('\n🧪 测试 2: 创建请求时添加特殊 Header\n');
  
  const testCases = [
    {
      name: 'Accept: text/event-stream',
      headers: {
        'Accept': 'text/event-stream',  // ✅ SSE 流
      }
    },
    {
      name: 'Accept: audio/mpeg',
      headers: {
        'Accept': 'audio/mpeg',  // ✅ 音频流
      }
    },
    {
      name: 'Accept: application/x-mpegURL',
      headers: {
        'Accept': 'application/x-mpegURL',  // ✅ HLS 流
      }
    },
    {
      name: 'Accept: application/vnd.apple.mpegurl',
      headers: {
        'Accept': 'application/vnd.apple.mpegurl',  // ✅ Apple HLS
      }
    },
  ];

  const results = [];
  
  for (const testCase of testCases) {
    try {
      console.log(`   测试: ${testCase.name}`);
      const response = await makeRequest(
        'https://api.mureka.ai/v1/song/generate',
        { 
          method: 'POST',
          headers: testCase.headers,
          expectSSE: testCase.name.includes('event-stream'),  // ✅ 如果是 SSE，不解析 JSON
        },
        {
          lyrics: TEST_LYRICS,
          prompt: TEST_PROMPT,
          model: "mureka-7.5",
          n: 1,
          streaming: true,
        }
      );

      console.log(`   状态码: ${response.status}`);
      console.log(`   响应类型: ${response.headers['content-type']}`);
      
      if (response.isSSE) {
        console.log(`   ⭐ 检测到 SSE 流！`);
        console.log(`   前 200 字符: ${response.data.substring(0, 200)}`);
        results.push({
          name: testCase.name,
          isSSE: true,
          data: response.data
        });
      } else {
        console.log(`   响应: ${JSON.stringify(response.data, null, 2)}`);
        results.push({
          name: testCase.name,
          isSSE: false,
          data: response.data
        });
      }
    } catch (error) {
      console.log(`   ❌ 错误: ${error.message}`);
    }
    
    await new Promise(resolve => setTimeout(resolve, 1000));
  }
  
  return results;
}

/**
 * 测试 3: 手动构造流式 URL（基于 Task ID 规律）
 */
async function testManualStreamURLs(taskId) {
  console.log('\n🧪 测试 3: 手动构造流式 URL\n');
  
  // ✅ 先获取完成后的真实 URL，分析规律
  let realUrl = null;
  console.log(`   等待任务完成以获取真实 URL...`);
  
  // 等待任务完成
  for (let i = 0; i < 30; i++) {
    try {
      const response = await makeRequest(
        `https://api.mureka.ai/v1/song/query/${taskId}`,
        { method: 'GET' }
      );
      
      if (response.data.status === 'succeeded' || response.data.status === 'completed') {
        if (response.data.choices?.[0]?.url) {
          realUrl = response.data.choices[0].url;
          console.log(`   ✅ 真实音频 URL: ${realUrl}`);
          break;
        }
      }
    } catch (error) {
      // 继续等待
    }
    
    if (i < 29) {
      await new Promise(resolve => setTimeout(resolve, 2000));
    }
  }
  
  if (!realUrl) {
    console.log(`   ⚠️  无法获取真实 URL，跳过 URL 构造测试`);
    return [];
  }
  
  // ✅ 基于 Task ID 构造可能的流式 URL
  const possibleURLs = [
    `https://api.mureka.ai/v1/song/stream/${taskId}`,
    `https://api.mureka.ai/v1/song/${taskId}/stream`,
    `https://api.mureka.ai/v1/stream/${taskId}`,
    `https://api.mureka.ai/v1/song/${taskId}/live`,
    `https://api.mureka.ai/v1/song/${taskId}/live.m3u8`,
  ];
  
  // ✅ 如果获取到真实 URL，尝试构造流式变体
  const urlObj = new URL(realUrl);
  possibleURLs.push(
    realUrl.replace('.mp3', '.m3u8'),
    realUrl.replace('.mp3', '/stream.m3u8'),
    realUrl.replace('/song/', '/song/stream/'),
    realUrl.replace('/song/', '/song/live/'),
    realUrl.replace('.mp3', '/index.m3u8'),
    `${urlObj.origin}${urlObj.pathname.replace('.mp3', '.m3u8')}`,
    `${urlObj.origin}${urlObj.pathname}/stream.m3u8`,
  );
  
  const foundURLs = [];
  
  console.log(`   开始探测 ${possibleURLs.length} 个可能的 URL...`);
  
  for (const url of possibleURLs) {
    try {
      // ✅ 使用 HEAD 请求探测（更快）
      const response = await makeRequest(
        url,
        { method: 'HEAD' }
      );
      
      if (response.status === 200) {
        console.log(`   ✅ 找到可用 URL: ${url}`);
        console.log(`      状态码: ${response.status}`);
        console.log(`      Content-Type: ${response.headers['content-type']}`);
        foundURLs.push({
          url: url,
          status: response.status,
          contentType: response.headers['content-type']
        });
      } else if (response.status !== 404 && response.status !== 405) {
        console.log(`   ⚠️  ${url}: ${response.status}`);
      }
    } catch (error) {
      // 忽略错误
    }
  }
  
  if (foundURLs.length === 0) {
    console.log('   ⚠️  未找到任何可用的流式 URL');
  }
  
  return foundURLs;
}

/**
 * 主函数
 */
async function main() {
  const cleanKey = (process.env.MUREKA_API_KEY || 'YOUR_API_KEY_HERE')
    .trim()
    .replace(/\n/g, '')
    .replace(/\r/g, '')
    .replace(/\s+/g, '');
  
  if (!cleanKey || cleanKey === 'YOUR_API_KEY_HERE' || cleanKey.length < 10) {
    console.error('❌ 错误: 请设置有效的 MUREKA_API_KEY');
    console.error('   使用方法: MUREKA_API_KEY=your_key node test-mureka-ultimate.js');
    process.exit(1);
  }
  
  process.env.MUREKA_API_KEY = cleanKey;

  console.log('🚀 开始终极测试：探测 Mureka API 的隐藏流式功能\n');
  console.log('='.repeat(60));
  console.log('测试目标:');
  console.log('1. 创建请求时添加特殊参数（response_format, yield_output 等）');
  console.log('2. 创建请求时添加特殊 Header（Accept: text/event-stream 等）');
  console.log('3. 手动构造流式 URL 并探测');
  console.log('='.repeat(60));
  console.log('\n');

  // 测试 1: 特殊参数
  const paramResults = await testCreationWithSpecialParams();
  
  // 测试 2: 特殊 Header
  const headerResults = await testCreationWithSpecialHeaders();
  
  // 测试 3: 手动构造 URL（使用第一个成功的 Task ID）
  let streamURLs = [];
  if (paramResults.length > 0 && paramResults[0].taskId) {
    streamURLs = await testManualStreamURLs(paramResults[0].taskId);
  }

  // 总结
  console.log('\n' + '='.repeat(60));
  console.log('📋 终极测试总结:');
  
  const hasExtraParams = paramResults.some(r => r.extraKeys.length > 0);
  const hasSSE = headerResults.some(r => r.isSSE);
  const hasStreamURLs = streamURLs.length > 0;
  
  if (hasExtraParams) {
    console.log('   ✅ 发现额外参数有效！');
    paramResults.forEach(r => {
      if (r.extraKeys.length > 0) {
        console.log(`      ${r.name}: ${r.extraKeys.join(', ')}`);
      }
    });
  } else {
    console.log('   ⚠️  特殊参数未产生额外字段');
  }
  
  if (hasSSE) {
    console.log('   ✅ 发现 SSE 流支持！');
    headerResults.filter(r => r.isSSE).forEach(r => {
      console.log(`      ${r.name}: 支持 SSE`);
    });
  } else {
    console.log('   ⚠️  未发现 SSE 流支持');
  }
  
  if (hasStreamURLs) {
    console.log('   ✅ 找到手动构造的流式 URL！');
    streamURLs.forEach(u => {
      console.log(`      ${u.url} (${u.contentType})`);
    });
  } else {
    console.log('   ⚠️  未找到手动构造的流式 URL');
  }
  
  if (hasExtraParams || hasSSE || hasStreamURLs) {
    console.log('\n   🎉 成功！找到了隐藏的流式功能！');
    console.log('   💡 可以开始实现流式播放功能了！');
  } else {
    console.log('\n   💡 结论: Mureka API 确实没有暴露流式接口');
    console.log('   💡 建议: 采用"上传完成即显示播放器 + 实时检测 generatedAudioUrl"方案');
    console.log('   💡 或者: 采用"Lyrics-First + Ambient Intro"虚假流式方案');
  }
  
  console.log('='.repeat(60));
}

main().catch(console.error);
