// test-mureka-deep-scan.js
// 深度扫描 Mureka API 的流式功能

const https = require('https');
const http = require('http');

// ⚠️ 清理 API Key
const MUREKA_API_KEY = (process.env.MUREKA_API_KEY || 'YOUR_API_KEY_HERE')
  .trim()
  .replace(/\n/g, '')
  .replace(/\r/g, '')
  .replace(/\s+/g, '');

const TEST_LYRICS = `I hear the whispers in the night
Telling me everything will be alright
Through the darkness, through the pain
I'll find my way back home again`;

const TEST_PROMPT = "r&b, slow tempo, female vocal, soft piano";

/**
 * 发送 HTTP 请求（支持自定义请求头）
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
        ...options.headers,  // ✅ 允许覆盖或添加自定义请求头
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
          resolve({ status: res.statusCode, data: jsonData, headers: res.headers });
        } catch (e) {
          resolve({ status: res.statusCode, data: data, headers: res.headers });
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
 * 测试 1: 使用 mureka-7.5 模型
 */
async function testWithModel75() {
  console.log('🧪 测试 1: 使用 mureka-7.5 模型（官方宣传支持流式）\n');
  
  const requestBody = {
    lyrics: TEST_LYRICS,
    prompt: TEST_PROMPT,
    model: "mureka-7.5",  // ✅ 明确指定 7.5
    n: 1,
    streaming: true,
  };

  try {
    const response = await makeRequest(
      'https://api.mureka.ai/v1/song/generate',
      { method: 'POST' },
      requestBody
    );

    if (response.status !== 200) {
      throw new Error(`API 返回错误: ${response.status} - ${JSON.stringify(response.data)}`);
    }

    const taskId = response.data.id || response.data.task_id;
    console.log(`✅ 任务创建成功: ${taskId}`);
    console.log(`   模型: ${response.data.model}`);
    console.log(`   状态: ${response.data.status}`);
    return taskId;
  } catch (error) {
    console.error(`❌ 测试失败: ${error.message}`);
    return null;
  }
}

/**
 * 测试 2: 使用 Accept: text/event-stream 请求头
 */
async function testWithSSEHeader(taskId) {
  console.log('\n🧪 测试 2: 使用 SSE 请求头查询状态\n');
  
  try {
    const response = await makeRequest(
      `https://api.mureka.ai/v1/song/query/${taskId}`,
      { 
        method: 'GET',
        headers: {
          'Accept': 'text/event-stream',  // ✅ SSE 请求头
        }
      }
    );

    console.log(`   状态码: ${response.status}`);
    console.log(`   响应类型: ${response.headers['content-type']}`);
    console.log(`   完整响应:`, JSON.stringify(response.data, null, 2));
    
    return response.data;
  } catch (error) {
    console.error(`❌ 测试失败: ${error.message}`);
    return null;
  }
}

/**
 * 测试 3: 检查是否有流式端点
 */
async function testStreamEndpoint(taskId) {
  console.log('\n🧪 测试 3: 检查流式端点\n');
  
  const endpoints = [
    `/v1/song/stream/${taskId}`,
    `/v1/song/${taskId}/stream`,
    `/v1/stream/${taskId}`,
    `/v1/song/query/${taskId}?stream=true`,
    `/v1/song/query/${taskId}?format=stream`,
  ];

  let foundEndpoint = null;
  for (const endpoint of endpoints) {
    try {
      const response = await makeRequest(
        `https://api.mureka.ai${endpoint}`,
        { method: 'GET' }
      );
      
      console.log(`   ${endpoint}: ${response.status}`);
      if (response.status === 200) {
        console.log(`   ✅ 找到可用端点！`);
        console.log(`   响应:`, JSON.stringify(response.data, null, 2));
        foundEndpoint = endpoint;
      } else if (response.status !== 404) {
        console.log(`   响应:`, JSON.stringify(response.data, null, 2));
      }
    } catch (error) {
      // 忽略网络错误
    }
  }
  
  if (!foundEndpoint) {
    console.log('   ⚠️  未找到流式端点');
  }
  return foundEndpoint;
}

/**
 * 递归查找流式 URL
 */
function findStreamUrl(obj, path = '') {
  if (typeof obj !== 'object' || obj === null) return null;
  
  for (const key in obj) {
    const value = obj[key];
    const currentPath = path ? `${path}.${key}` : key;
    
    // 检查是否是流式 URL
    if (typeof value === 'string' && value.length > 0) {
      if (key.toLowerCase().includes('stream') || 
          key.toLowerCase().includes('m3u8') ||
          key.toLowerCase().includes('hls') ||
          value.includes('.m3u8') ||
          value.includes('stream')) {
        return { path: currentPath, url: value };
      }
    }
    
    // 递归搜索
    if (typeof value === 'object') {
      const result = findStreamUrl(value, currentPath);
      if (result) return result;
    }
  }
  
  return null;
}

/**
 * 深度扫描 running 状态下的所有字段
 */
async function deepScanRunningState(taskId) {
  console.log('\n🧪 测试 4: 深度扫描 running 状态\n');
  
  const maxAttempts = 20;
  const intervalMs = 2000;  // 2 秒一次，更快检测
  let foundStreamUrl = null;

  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    try {
      const response = await makeRequest(
        `https://api.mureka.ai/v1/song/query/${taskId}`,
        { method: 'GET' }
      );

      const taskData = response.data;
      const status = taskData.status || taskData.state;
      const elapsedSeconds = Math.floor(attempt * intervalMs / 1000);

      if (status === 'running') {
        console.log(`📊 轮询 #${attempt + 1} (已过去 ${elapsedSeconds} 秒): running 状态`);
        
        // ✅ 深度扫描：打印所有字段
        console.log('\n   🔍 完整字段列表:');
        console.log('   ', Object.keys(taskData));
        
        // ✅ 递归扫描嵌套对象
        function scanObject(obj, prefix = '') {
          for (const key in obj) {
            const value = obj[key];
            const fullPath = prefix ? `${prefix}.${key}` : key;
            
            // 检查是否是流式相关字段
            const streamKeywords = ['stream', 'm3u8', 'hls', 'partial', 'preview', 'url', 'audio'];
            if (streamKeywords.some(kw => key.toLowerCase().includes(kw))) {
              console.log(`   ⭐ 发现流式相关字段: ${fullPath} = ${JSON.stringify(value)}`);
            }
            
            // 递归扫描嵌套对象
            if (typeof value === 'object' && value !== null && !Array.isArray(value)) {
              scanObject(value, fullPath);
            } else if (Array.isArray(value)) {
              value.forEach((item, index) => {
                if (typeof item === 'object' && item !== null) {
                  scanObject(item, `${fullPath}[${index}]`);
                }
              });
            }
          }
        }
        
        scanObject(taskData);
        
        // ✅ 查找流式 URL
        const streamUrl = findStreamUrl(taskData);
        if (streamUrl) {
          console.log(`\n   🎉 找到流式 URL: ${streamUrl.url}`);
          console.log(`   路径: ${streamUrl.path}`);
          foundStreamUrl = streamUrl;
          break;  // 找到后立即退出
        }
        
        // ✅ 完整 JSON 输出（仅前几次，避免输出过多）
        if (attempt < 3) {
          console.log('\n   📦 完整 JSON 响应:');
          console.log(JSON.stringify(taskData, null, 2));
        }
        
      } else if (status === 'succeeded' || status === 'completed') {
        console.log(`✅ 任务完成，状态: ${status}`);
        
        // 即使完成了，也检查是否有流式 URL
        const streamUrl = findStreamUrl(taskData);
        if (streamUrl) {
          console.log(`   🎉 最终找到流式 URL: ${streamUrl.url}`);
          foundStreamUrl = streamUrl;
        }
        break;
      } else if (status === 'preparing') {
        console.log(`📊 轮询 #${attempt + 1}: preparing 状态`);
      }

      if (attempt < maxAttempts - 1 && status !== 'succeeded' && status !== 'completed') {
        await new Promise(resolve => setTimeout(resolve, intervalMs));
      }
    } catch (error) {
      console.error(`❌ 轮询失败: ${error.message}`);
      if (attempt < maxAttempts - 1) {
        await new Promise(resolve => setTimeout(resolve, intervalMs));
      }
    }
  }
  
  return foundStreamUrl;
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
    console.error('   使用方法: MUREKA_API_KEY=your_key node test-mureka-deep-scan.js');
    process.exit(1);
  }
  
  process.env.MUREKA_API_KEY = cleanKey;

  console.log('🚀 开始深度扫描 Mureka API 流式功能\n');
  console.log('='.repeat(60));
  console.log('测试目标:');
  console.log('1. 测试 mureka-7.5 模型');
  console.log('2. 测试 SSE 请求头');
  console.log('3. 检查流式端点');
  console.log('4. 深度扫描 running 状态的所有字段');
  console.log('='.repeat(60));
  console.log('\n');

  // 测试 1: 使用 7.5 模型
  const taskId = await testWithModel75();
  if (!taskId) {
    console.error('❌ 无法创建任务，测试终止');
    process.exit(1);
  }

  // 等待一下让任务进入 running 状态
  console.log('\n⏳ 等待 3 秒让任务进入 running 状态...\n');
  await new Promise(resolve => setTimeout(resolve, 3000));

  // 测试 2: SSE 请求头
  await testWithSSEHeader(taskId);

  // 测试 3: 流式端点
  await testStreamEndpoint(taskId);

  // 测试 4: 深度扫描
  const streamUrl = await deepScanRunningState(taskId);

  // 总结
  console.log('\n' + '='.repeat(60));
  console.log('📋 测试总结:');
  console.log(`   Task ID: ${taskId}`);
  if (streamUrl) {
    console.log(`   ✅ 找到流式 URL: ${streamUrl.url}`);
    console.log(`   路径: ${streamUrl.path}`);
    console.log(`   🎉 成功！可以使用流式播放功能！`);
  } else {
    console.log('   ⚠️  未找到流式 URL');
    console.log('   💡 结论: Mureka API 可能不支持在 running 状态下返回流式 URL');
    console.log('   💡 建议: 采用"上传完成即显示播放器 + 实时检测 generatedAudioUrl"方案');
  }
  console.log('='.repeat(60));
}

main().catch(console.error);
