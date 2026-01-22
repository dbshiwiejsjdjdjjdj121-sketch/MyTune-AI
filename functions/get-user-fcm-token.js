/**
 * 获取用户的 FCM Token 脚本
 * 
 * 使用方法：
 * node get-user-fcm-token.js [userId]
 * 
 * 如果不提供 userId，会列出所有有 FCM Token 的用户
 */

const admin = require('firebase-admin');

// 初始化 Firebase Admin
if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

async function getUserFCMToken(userId) {
  try {
    console.log(`📋 获取用户 ${userId} 的 FCM Token...\n`);
    
    const userRef = db.collection('users').doc(userId);
    const userDoc = await userRef.get();
    
    if (!userDoc.exists) {
      console.error(`❌ 错误: 用户 ${userId} 不存在`);
      process.exit(1);
    }
    
    const userData = userDoc.data();
    const fcmToken = userData?.fcmToken;
    
    if (!fcmToken) {
      console.error(`❌ 用户 ${userId} 没有 FCM Token`);
      console.log('💡 提示: 请确保 App 已运行并授予通知权限');
      return null;
    }
    
    console.log(`✅ FCM Token 已找到:`);
    console.log(`   - 用户 ID: ${userId}`);
    console.log(`   - FCM Token: ${fcmToken}`);
    console.log(`   - Token 长度: ${fcmToken.length} 字符`);
    
    return fcmToken;
    
  } catch (error) {
    console.error(`❌ 错误: ${error.message}`);
    process.exit(1);
  }
}

async function listAllUsersWithFCMToken() {
  try {
    console.log('📋 列出所有有 FCM Token 的用户...\n');
    
    const usersRef = db.collection('users');
    const snapshot = await usersRef.get();
    
    if (snapshot.empty) {
      console.log('ℹ️ 没有找到任何用户');
      return;
    }
    
    const usersWithToken = [];
    
    snapshot.forEach(doc => {
      const data = doc.data();
      if (data.fcmToken) {
        usersWithToken.push({
          userId: doc.id,
          fcmToken: data.fcmToken,
          email: data.email || 'N/A',
          displayName: data.displayName || 'N/A',
        });
      }
    });
    
    if (usersWithToken.length === 0) {
      console.log('ℹ️ 没有找到任何有 FCM Token 的用户');
      console.log('💡 提示: 请确保 App 已运行并授予通知权限');
      return;
    }
    
    console.log(`✅ 找到 ${usersWithToken.length} 个有 FCM Token 的用户:\n`);
    
    usersWithToken.forEach((user, index) => {
      console.log(`${index + 1}. 用户 ID: ${user.userId}`);
      console.log(`   - 显示名称: ${user.displayName}`);
      console.log(`   - 邮箱: ${user.email}`);
      console.log(`   - FCM Token: ${user.fcmToken.substring(0, 30)}...`);
      console.log('');
    });
    
    console.log('💡 使用以下命令测试推送通知:');
    console.log(`   node test-push-notification.js ${usersWithToken[0].userId}`);
    
  } catch (error) {
    console.error(`❌ 错误: ${error.message}`);
    process.exit(1);
  }
}

// 主函数
async function main() {
  const args = process.argv.slice(2);
  
  if (args.length === 0) {
    // 如果没有提供 userId，列出所有用户
    await listAllUsersWithFCMToken();
  } else {
    // 如果提供了 userId，获取该用户的 Token
    const userId = args[0];
    await getUserFCMToken(userId);
  }
}

main().catch(console.error);
