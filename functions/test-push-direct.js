/**
 * 直接测试推送通知脚本（不需要从 Firestore 获取 Token）
 * 
 * 使用方法：
 * node test-push-direct.js <fcmToken> [songId]
 * 
 * 示例：
 * node test-push-direct.js "你的FCM Token" "test-song-123"
 * 
 * 如何获取 FCM Token：
 * 1. 运行 App 并授予通知权限
 * 2. 查看 Xcode 控制台，找到 "✅ FCM Token: [token]"
 * 3. 复制这个 Token
 */

const admin = require('firebase-admin');

// 初始化 Firebase Admin
if (!admin.apps.length) {
  admin.initializeApp();
}

const messaging = admin.messaging();

async function testPushDirect(fcmToken, songId = 'test-song-' + Date.now()) {
  try {
    console.log('🧪 开始测试推送通知...\n');
    console.log(`📋 FCM Token: ${fcmToken.substring(0, 30)}...`);
    console.log(`📋 Song ID: ${songId}\n`);
    
    // 构建推送消息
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
    
    console.log('📤 发送推送通知...');
    const response = await messaging.send(message);
    
    console.log(`\n✅ 推送通知发送成功!`);
    console.log(`   - Message ID: ${response}`);
    console.log(`\n📱 请检查你的 iOS 设备，应该会收到推送通知`);
    console.log(`💡 如果 App 在前台，通知会以横幅形式显示`);
    console.log(`💡 如果 App 在后台，通知会出现在通知中心`);
    console.log(`💡 点击通知应该会跳转到播放页面`);
    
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
    console.log('   node test-push-direct.js <fcmToken> [songId]');
    console.log('');
    console.log('📖 示例:');
    console.log('   node test-push-direct.js "你的FCM Token"');
    console.log('   node test-push-direct.js "你的FCM Token" "test-song-123"');
    console.log('');
    console.log('💡 如何获取 FCM Token:');
    console.log('   1. 运行 App 并授予通知权限');
    console.log('   2. 查看 Xcode 控制台，找到 "✅ FCM Token: [token]"');
    console.log('   3. 复制这个 Token（完整字符串）');
    process.exit(0);
  }
  
  const fcmToken = args[0];
  const songId = args[1];
  
  if (!fcmToken || fcmToken.length < 50) {
    console.error('❌ 错误: FCM Token 格式不正确');
    console.error('💡 提示: FCM Token 通常是一个很长的字符串（100+ 字符）');
    process.exit(1);
  }
  
  await testPushDirect(fcmToken, songId);
}

main().catch(console.error);
