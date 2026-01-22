/**
 * 测试推送通知脚本
 * 
 * 使用方法：
 * 1. 确保已登录 Firebase CLI: firebase login
 * 2. 运行: node test-push-notification.js [userId] [songId]
 * 
 * 示例：
 * node test-push-notification.js TiZ5kGg38ue8SuwNJSER0KyxZxi1 test-song-123
 */

const admin = require('firebase-admin');

// 初始化 Firebase Admin
if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();
const messaging = admin.messaging();

async function testPushNotification(userId, songId = 'test-song-' + Date.now()) {
  try {
    console.log('🧪 开始测试推送通知...\n');
    
    // 1. 获取用户的 FCM Token
    console.log(`📋 步骤 1: 获取用户 ${userId} 的 FCM Token...`);
    const userRef = db.collection('users').doc(userId);
    const userDoc = await userRef.get();
    
    if (!userDoc.exists) {
      console.error(`❌ 错误: 用户 ${userId} 不存在`);
      process.exit(1);
    }
    
    const userData = userDoc.data();
    const fcmToken = userData?.fcmToken;
    
    if (!fcmToken) {
      console.error(`❌ 错误: 用户 ${userId} 没有 FCM Token`);
      console.log('💡 提示: 请确保 App 已运行并授予通知权限');
      console.log('💡 提示: 检查 Firestore users/{userId} 文档中是否有 fcmToken 字段');
      process.exit(1);
    }
    
    console.log(`✅ FCM Token 已找到: ${fcmToken.substring(0, 20)}...`);
    
    // 2. 构建推送消息
    console.log(`\n📋 步骤 2: 构建推送消息...`);
    const message = {
      notification: {
        title: "Lyra's Gift",
        body: "I've finished your song. Come and listen...",
      },
      data: {
        songId: songId,
        type: "song_completed",
      },
      token: fcmToken,
      apns: {
        payload: {
          aps: {
            sound: "default",
            badge: 1,
          },
        },
      },
    };
    
    console.log('✅ 推送消息已构建:');
    console.log(`   - 标题: ${message.notification.title}`);
    console.log(`   - 内容: ${message.notification.body}`);
    console.log(`   - Song ID: ${message.data.songId}`);
    
    // 3. 发送推送通知
    console.log(`\n📋 步骤 3: 发送推送通知...`);
    const response = await messaging.send(message);
    
    console.log(`✅ 推送通知发送成功!`);
    console.log(`   - Message ID: ${response}`);
    console.log(`\n📱 请检查你的 iOS 设备，应该会收到推送通知`);
    console.log(`💡 如果 App 在前台，通知会以横幅形式显示`);
    console.log(`💡 如果 App 在后台，通知会出现在通知中心`);
    
  } catch (error) {
    console.error(`\n❌ 错误: ${error.message}`);
    
    // 详细的错误信息
    if (error.code === 'messaging/invalid-registration-token') {
      console.error('💡 提示: FCM Token 无效或已过期');
      console.error('💡 提示: 请重新运行 App 获取新的 Token');
    } else if (error.code === 'messaging/registration-token-not-registered') {
      console.error('💡 提示: FCM Token 未注册');
      console.error('💡 提示: 用户可能已卸载 App 或 Token 已失效');
    } else if (error.code === 'messaging/invalid-argument') {
      console.error('💡 提示: 推送消息格式错误');
    } else {
      console.error('💡 错误详情:', error);
    }
    
    process.exit(1);
  }
}

// 主函数
async function main() {
  const args = process.argv.slice(2);
  
  if (args.length === 0) {
    console.log('📖 使用方法:');
    console.log('   node test-push-notification.js <userId> [songId]');
    console.log('');
    console.log('📖 示例:');
    console.log('   node test-push-notification.js TiZ5kGg38ue8SuwNJSER0KyxZxi1');
    console.log('   node test-push-notification.js TiZ5kGg38ue8SuwNJSER0KyxZxi1 test-song-123');
    console.log('');
    console.log('💡 提示: userId 可以从 Firestore users 集合中获取');
    console.log('💡 提示: songId 是可选的，如果不提供会自动生成');
    process.exit(0);
  }
  
  const userId = args[0];
  const songId = args[1];
  
  await testPushNotification(userId, songId);
}

main().catch(console.error);
