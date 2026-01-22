//
//  MyTune_AIApp.swift
//  MyTune AI
//
//  Created by 王彬 on 2026/1/15.
//

import SwiftUI
import FirebaseCore
import FirebaseMessaging
import FirebaseAuth
import FirebaseFirestore
import UserNotifications

@main
struct MyTune_AIApp: App {
    // ✅ 使用 AppDelegate 來配置 Firebase
    @UIApplicationDelegateAdaptor(AppDelegate.self)
    var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentRootView()
                // ✅ 只在这里注入一次 shared
                .environment(FirebaseService.shared)
        }
    }
}

// ✅ Firebase 只在这里 configure
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    // ✅ Auth 状态监听器（用于用户登录后保存 FCM Token）
    private var authStateListener: AuthStateDidChangeListenerHandle?
    
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        FirebaseApp.configure()
        
        // ✅ RevenueCat SDK 配置（生产环境）
        RevenueCatService.shared.configure(apiKey: "appl_uFqbLhIyQqNyDxiMjnbcyEashHH")
        
        // ✅ FCM 配置
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self
        
        // ✅ 请求通知权限（延迟注册，确保系统准备就绪）
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                print("✅ 通知权限已授予")
                // ✅ 延迟 0.5 秒后再注册，确保系统准备就绪
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    application.registerForRemoteNotifications()
                }
            } else {
                print("⚠️ 通知权限被拒绝: \(error?.localizedDescription ?? "unknown")")
            }
        }
        
        // ✅ 监听 Auth 状态变化，用户登录后重新保存 Token
        authStateListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            if user != nil {
                print("📱 检测到用户登录，检查 FCM Token...")
                // ✅ 延迟获取，确保 APNs Token 已设置
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    self?.ensureFCMTokenSaved()
                }
            }
        }
        
        return true
    }
    
    // ✅ 获取 APNs Token 并设置到 FCM（关键修复）
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
        print("✅ APNs Token 已设置")
        
        // ✅ 主动获取 FCM Token（APNs Token 设置后立即获取）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.ensureFCMTokenSaved()
        }
    }
    
    // ✅ 新增：APNs Token 注册失败处理
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("❌ APNs Token 注册失败: \(error.localizedDescription)")
    }
    
    // ✅ 获取 FCM Token 并保存到 Firestore
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let token = fcmToken else {
            print("⚠️ FCM Token 为空")
            return
        }
        
        print("✅ FCM Token 已接收: \(token.prefix(20))...")
        saveFCMTokenToFirestore(token)
    }
    
    // ✅ 新增：确保 FCM Token 已保存（统一入口）
    private func ensureFCMTokenSaved() {
        guard Auth.auth().currentUser != nil else {
            print("⚠️ 用户未登录，跳过 FCM Token 保存")
            return
        }
        
        Messaging.messaging().token { [weak self] token, error in
            if let error = error {
                print("⚠️ 获取 FCM Token 失败: \(error.localizedDescription)")
            } else if let token = token {
                print("✅ 获取到 FCM Token，准备保存...")
                self?.saveFCMTokenToFirestore(token)
            } else {
                print("⚠️ FCM Token 为空")
            }
        }
    }
    
    // ✅ 保存 FCM Token 到 Firestore（增强版：添加重试机制）
    private func saveFCMTokenToFirestore(_ token: String) {
        guard let uid = Auth.auth().currentUser?.uid else {
            print("⚠️ 用户未登录，无法保存 FCM Token（将在登录后自动保存）")
            return
        }
        
        let userRef = Firestore.firestore().collection("users").document(uid)
        
        // ✅ 使用 setData 而不是 update，确保用户文档存在
        userRef.setData(
            [
                "fcmToken": token,
                "fcmTokenUpdatedAt": FieldValue.serverTimestamp()
            ],
            merge: true
        ) { error in
            if let error = error {
                print("⚠️ 保存 FCM Token 失败: \(error.localizedDescription)")
                // ✅ 重试一次
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    userRef.setData(
                        [
                            "fcmToken": token,
                            "fcmTokenUpdatedAt": FieldValue.serverTimestamp()
                        ],
                        merge: true
                    ) { retryError in
                        if let retryError = retryError {
                            print("⚠️ 重试保存 FCM Token 也失败: \(retryError.localizedDescription)")
                        } else {
                            print("✅ FCM Token 已保存到 Firestore（重试成功）")
                        }
                    }
                }
            } else {
                print("✅ FCM Token 已保存到 Firestore（用户: \(uid)）")
            }
        }
    }
    
    // ✅ 处理前台通知（即使在前台也显示）
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // 即使在前台也显示通知
        completionHandler([.banner, .sound, .badge])
    }
    
    // ✅ 处理通知点击
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        
        // 提取 songId
        if let songId = userInfo["songId"] as? String {
            print("📱 收到通知点击，songId: \(songId)")
            // 发送通知到 ViewModel 处理
            NotificationCenter.default.post(
                name: NSNotification.Name("OpenSongFromNotification"),
                object: nil,
                userInfo: ["songId": songId]
            )
        }
        
        completionHandler()
    }
}
