//
//  MyTune_AIApp.swift
//  MyTune AI
//
//  Created by 王彬 on 2026/1/15.
//

import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseAnalytics
import FirebaseCrashlytics
import FirebasePerformance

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
final class AppDelegate: NSObject, UIApplicationDelegate {
    
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        FirebaseApp.configure()
        
        // ✅ 启用 Firebase Analytics
        Analytics.setAnalyticsCollectionEnabled(true)
        Logger.info("Firebase Analytics enabled", category: "AppDelegate")
        
        // ✅ Crashlytics 默认已启用，无需手动设置
        // 注意：新版本的 Firebase Crashlytics 已移除 setCrashCollectionEnabled API
        Logger.info("Firebase Crashlytics enabled (default)", category: "AppDelegate")
        
        // ✅ 启用 Performance Monitoring
        Performance.sharedInstance().isInstrumentationEnabled = true
        Performance.sharedInstance().isDataCollectionEnabled = true
        Logger.info("Firebase Performance Monitoring enabled", category: "AppDelegate")
        
        // ✅ 启动网络监控
        _ = NetworkMonitor.shared
        Logger.info("Network Monitor started", category: "AppDelegate")
        
        // ✅ RevenueCat SDK 配置（生产环境）
        RevenueCatService.shared.configure(apiKey: "appl_uFqbLhIyQqNyDxiMjnbcyEashHH")
        
        // ✅ 监听 Auth 状态变化，设置 Analytics 用户 ID
        _ = Auth.auth().addStateDidChangeListener { _, user in
            if let user = user {
                // ✅ 设置 Analytics 用户 ID
                AnalyticsService.shared.setUserId(user.uid)
            } else {
                // ✅ 用户登出，清除 Analytics 用户 ID
                AnalyticsService.shared.setUserId(nil)
            }
        }
        
        return true
    }
}
