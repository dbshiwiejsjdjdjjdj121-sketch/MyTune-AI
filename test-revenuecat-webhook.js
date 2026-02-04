/**
 * RevenueCat Webhook 测试脚本
 *
 * 使用方法：
 * 1. 必须设置 Authorization token：export AUTH_TOKEN="your-webhook-auth-token"
 * 2. 设置测试用户（可选）：export TEST_USER_ID="your-firebase-uid"
 * 3. 设置代理（可选）：export https_proxy=http://127.0.0.1:7897
 * 4. 运行：node test-revenuecat-webhook.js
 *
 * 注意：不要将真实 token 提交到代码库，仅通过环境变量传入。
 */

const https = require('https');
const http = require('http');
const { URL } = require('url');

// 配置（AUTH_TOKEN 必须由环境变量提供，禁止硬编码）
const WEBHOOK_URL = process.env.WEBHOOK_URL || 'https://us-central1-mytune-ai.cloudfunctions.net/handleRevenueCatWebhook';
const AUTH_TOKEN = process.env.AUTH_TOKEN;
const TEST_USER_ID = process.env.TEST_USER_ID || 'test_user_12345';

if (!AUTH_TOKEN) {
  console.error('❌ AUTH_TOKEN is required. Set it with: export AUTH_TOKEN="your-webhook-auth-token"');
  process.exit(1);
}
const PROXY_URL = process.env.https_proxy || process.env.http_proxy || null;

// 测试事件：INITIAL_PURCHASE
const testEvent = {
  "type": "INITIAL_PURCHASE",
  "id": `test_${Date.now()}`,
  "app_user_id": TEST_USER_ID,
  "product_id": "com.ben.MyTune-AI.yearly",
  "price": 79.99,
  "currency": "USD",
  "expires_at": Math.floor(Date.now() / 1000) + (365 * 24 * 60 * 60), // 1年后
  "period_type": "NORMAL",
  "is_family_share": false,
  "environment": "PRODUCTION",
  "store": "APP_STORE",
  "transaction_id": `test_transaction_${Date.now()}`,
  "original_transaction_id": `test_original_${Date.now()}`
};

// 解析 URL
function parseURL(url) {
  const match = url.match(/^(https?):\/\/([^\/]+)(\/.*)?$/);
  if (!match) throw new Error(`Invalid URL: ${url}`);
  return {
    protocol: match[1],
    hostname: match[2],
    path: match[3] || '/'
  };
}

// 发送测试请求
function testWebhook() {
  const urlInfo = parseURL(WEBHOOK_URL);
  const postData = JSON.stringify(testEvent);
  
  console.log('🧪 测试 RevenueCat Webhook');
  console.log('📡 URL:', WEBHOOK_URL);
  console.log('🔑 Auth Token:', AUTH_TOKEN.substring(0, 10) + '...');
  console.log('👤 Test User ID:', TEST_USER_ID);
  console.log('📦 Event Type:', testEvent.type);
  console.log('📦 Product ID:', testEvent.product_id);
  if (PROXY_URL) {
    console.log('🌐 使用代理:', PROXY_URL);
  }
  console.log('');
  console.log('发送请求...');
  
  // 响应处理函数
  function handleResponse(res) {
    let data = '';
    
    res.on('data', (chunk) => {
      data += chunk;
    });
    
    res.on('end', () => {
      console.log('');
      console.log('✅ 响应状态码:', res.statusCode);
      console.log('📝 响应内容:', data);
      console.log('');
      
      if (res.statusCode === 200) {
        console.log('✅ Webhook 测试成功！');
      } else if (res.statusCode === 401) {
        console.log('❌ 授权失败！请检查 Authorization token 是否正确。');
      } else if (res.statusCode === 500) {
        console.log('⚠️ 服务器错误！请检查 Firebase Functions 日志。');
      } else {
        console.log(`⚠️ 意外状态码: ${res.statusCode}`);
      }
    });
  }
  
  // 如果有代理且是 HTTPS，使用 CONNECT 方法建立隧道
  if (PROXY_URL && urlInfo.protocol === 'https') {
    const proxyUrl = new URL(PROXY_URL);
    const proxyOptions = {
      hostname: proxyUrl.hostname,
      port: proxyUrl.port || 7897,
      method: 'CONNECT',
      path: `${urlInfo.hostname}:443`,
      headers: {
        'Host': `${urlInfo.hostname}:443`
      }
    };
    
    const proxyReq = http.request(proxyOptions);
    
    proxyReq.on('connect', (res, socket, head) => {
      if (res.statusCode === 200) {
        // 隧道建立成功，使用 socket 发送 HTTPS 请求
        const httpsOptions = {
          hostname: urlInfo.hostname,
          port: 443,
          path: urlInfo.path,
          method: 'POST',
          socket: socket,
          agent: false,
          headers: {
            'Content-Type': 'application/json',
            'Content-Length': Buffer.byteLength(postData),
            'Authorization': AUTH_TOKEN
          }
        };
        
        const req = https.request(httpsOptions, handleResponse);
        
        req.on('error', (error) => {
          console.error('❌ HTTPS 请求错误:', error.message);
          console.error('错误代码:', error.code);
        });
        
        req.setTimeout(30000, () => {
          req.destroy();
          console.error('❌ 请求超时（30秒）');
        });
        
        req.write(postData);
        req.end();
      } else {
        console.error('❌ 代理连接失败，状态码:', res.statusCode);
        socket.end();
      }
    });
    
    proxyReq.on('error', (error) => {
      console.error('❌ 代理请求错误:', error.message);
      console.error('错误代码:', error.code);
    });
    
    proxyReq.end();
    return;
  }
  
  // 没有代理或 HTTP 请求
  const options = {
    hostname: urlInfo.hostname,
    port: urlInfo.protocol === 'https' ? 443 : 80,
    path: urlInfo.path,
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Content-Length': Buffer.byteLength(postData),
      'Authorization': AUTH_TOKEN
    }
  };
  
  const client = urlInfo.protocol === 'https' ? https : http;
  const req = client.request(options, handleResponse);
  
  req.on('error', (error) => {
    console.error('❌ 请求错误:', error.message);
    console.error('错误代码:', error.code);
  });
  
  req.setTimeout(30000, () => {
    req.destroy();
    console.error('❌ 请求超时（30秒）');
  });
  
  req.write(postData);
  req.end();
}

// 运行测试
testWebhook();
