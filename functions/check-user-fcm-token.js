/**
 * 检查用户文档中的 FCM Token（只读，不修改）
 * 
 * 使用方法：
 * node check-user-fcm-token.js <userId>
 * 
 * 示例：
 * node check-user-fcm-token.js TiZ5kGg38ue8SuwNJSER0KyxZxi1
 */

const admin = require('firebase-admin');

// 初始化 Firebase Admin
if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();

async function checkUserFCMToken(userId) {
  try {
    console.log(`\n🔍 检查用户文档: ${userId}\n`);
    console.log('='.repeat(60));
    
    const userRef = db.collection('users').doc(userId);
    const userDoc = await userRef.get();
    
    if (!userDoc.exists) {
      console.log(`❌ 用户文档不存在`);
      console.log(`   Firestore 路径: users/${userId}`);
      console.log(`\n💡 可能的原因:`);
      console.log(`   1. 用户还未登录或创建账户`);
      console.log(`   2. 用户 ID 不正确`);
      console.log(`   3. Firestore 权限问题`);
      return;
    }
    
    const userData = userDoc.data();
    
    console.log(`✅ 用户文档存在`);
    console.log(`   Firestore 路径: users/${userId}`);
    console.log(`\n📋 用户文档字段:`);
    console.log(`   - 文档 ID: ${userDoc.id}`);
    console.log(`   - 创建时间: ${userData?.createdAt?.toDate?.() || 'N/A'}`);
    console.log(`   - 更新时间: ${userData?.updatedAt?.toDate?.() || 'N/A'}`);
    
    // 检查 FCM Token
    console.log(`\n📱 FCM Token 状态:`);
    const fcmToken = userData?.fcmToken;
    
    if (fcmToken) {
      console.log(`   ✅ FCM Token 存在`);
      console.log(`   - Token 长度: ${fcmToken.length} 字符`);
      console.log(`   - Token 前缀: ${fcmToken.substring(0, 30)}...`);
      console.log(`   - Token 后缀: ...${fcmToken.substring(fcmToken.length - 10)}`);
      
      // 检查更新时间
      if (userData?.fcmTokenUpdatedAt) {
        const updatedAt = userData.fcmTokenUpdatedAt.toDate();
        const now = new Date();
        const diffMs = now - updatedAt;
        const diffMins = Math.floor(diffMs / 60000);
        console.log(`   - 更新时间: ${updatedAt.toISOString()}`);
        console.log(`   - 距离现在: ${diffMins} 分钟前`);
      } else {
        console.log(`   - 更新时间: 未记录`);
      }
      
      // 检查错误信息
      if (userData?.fcmTokenError) {
        console.log(`\n   ⚠️ FCM Token 错误信息:`);
        console.log(`   - 错误代码: ${userData.fcmTokenError}`);
        if (userData?.fcmTokenErrorAt) {
          console.log(`   - 错误时间: ${userData.fcmTokenErrorAt.toDate().toISOString()}`);
        }
        console.log(`   - 说明: Token 可能已失效，需要重新获取`);
      }
    } else {
      console.log(`   ❌ FCM Token 不存在`);
      console.log(`\n💡 可能的原因:`);
      console.log(`   1. APNs Token 未设置，导致 FCM Token 无法获取`);
      console.log(`   2. 通知权限未授予`);
      console.log(`   3. 用户登录后 FCM Token 还未保存`);
      console.log(`   4. Token 保存逻辑未执行`);
    }
    
    // 显示其他相关字段
    console.log(`\n📋 其他用户信息:`);
    console.log(`   - Email: ${userData?.email || 'N/A'}`);
    console.log(`   - Display Name: ${userData?.displayName || 'N/A'}`);
    console.log(`   - Is Pro: ${userData?.isPro || false}`);
    console.log(`   - Subscription Tier: ${userData?.subscriptionTier || 'none'}`);
    
    // 显示所有字段（用于调试）
    console.log(`\n📋 用户文档所有字段:`);
    const allFields = Object.keys(userData || {});
    console.log(`   - 字段数量: ${allFields.length}`);
    console.log(`   - 字段列表: ${allFields.join(', ')}`);
    
    console.log('\n' + '='.repeat(60));
    
    // 总结
    console.log(`\n📊 检查总结:`);
    if (fcmToken) {
      console.log(`   ✅ 用户有 FCM Token，推送通知应该可以发送`);
      if (userData?.fcmTokenError) {
        console.log(`   ⚠️ 但 Token 有错误标记，可能需要重新获取`);
      }
    } else {
      console.log(`   ❌ 用户没有 FCM Token，推送通知无法发送`);
      console.log(`   💡 需要修复 APNs Token 设置问题`);
    }
    
  } catch (error) {
    console.error(`\n❌ 检查失败: ${error.message}`);
    console.error(`   错误详情:`, error);
    process.exit(1);
  }
}

// 主函数
async function main() {
  const args = process.argv.slice(2);
  
  if (args.length === 0) {
    console.log('📖 使用方法:');
    console.log('   node check-user-fcm-token.js <userId>');
    console.log('');
    console.log('📖 示例:');
    console.log('   node check-user-fcm-token.js TiZ5kGg38ue8SuwNJSER0KyxZxi1');
    process.exit(0);
  }
  
  const userId = args[0];
  await checkUserFCMToken(userId);
}

main().catch(console.error);
