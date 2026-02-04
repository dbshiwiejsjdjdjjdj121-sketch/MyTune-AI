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
import FBAudienceNetwork
import FBSDKCoreKit
import AppTrackingTransparency
import AdSupport

@main
struct MyTune_AIApp: App {
    // ✅ 使用 AppDelegate 來配置 Firebase
    @UIApplicationDelegateAdaptor(AppDelegate.self)
    var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentRootView()
                .environment(FirebaseService.shared)
                .environment(LanguageManager.shared)
                .id(LanguageManager.shared.currentLanguageCode)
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
        
        // ✅ Facebook SDK：初始化并上报应用事件到 Meta 数据集（App ID: 1167251365222765）
        ApplicationDelegate.shared.application(application, didFinishLaunchingWithOptions: launchOptions)
        AppEvents.shared.activateApp()
        Logger.info("Facebook SDK initialized, app events enabled", category: "AppDelegate")
        
        // 延迟 2 秒再请求 ATT，确保界面完全加载后系统才会弹窗（界面未准备好时 iOS 会跳过弹窗）
        if #available(iOS 14, *) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.requestATTAndSendTestEvent()
            }
        } else {
            AppEvents.shared.logEvent(AppEvents.Name("lyra_test_event"))
            print("Lyra SDK: Event sent (no ATT)")
        }
        
        // 探测 Facebook 服务器是否可达
        checkFacebookConnectivity()
        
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
        
        // ✅ Meta Audience Network 初始化（回调参数为 FBAdInitResults，用 isSuccess 判断）
        FBAudienceNetworkAds.initialize(with: nil) { results in
            if results.isSuccess {
                Logger.info("Meta Audience Network initialized", category: "AppDelegate")
            } else {
                Logger.info("Meta Audience Network init failed: \(results.message)", category: "AppDelegate")
            }
        }
        
        // ✅ RevenueCat SDK 配置：仅从 xcconfig/Info.plist 读取，不再使用硬编码回退
        let plistKey = (Bundle.main.infoDictionary?["REVENUECAT_PUBLIC_API_KEY"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let looksUnexpanded = (plistKey?.hasPrefix("$(") ?? false)
        Logger.info(
            "RevenueCat key injection check: present=\(plistKey != nil && !(plistKey?.isEmpty ?? true)), length=\(plistKey?.count ?? 0), expanded=\(!looksUnexpanded)",
            category: "AppDelegate"
        )
        if let rcKey = plistKey, !rcKey.isEmpty, !looksUnexpanded {
            RevenueCatService.shared.configure(apiKey: rcKey)
        } else {
            Logger.error("REVENUECAT_PUBLIC_API_KEY is missing; RevenueCat is disabled for this build", category: "AppDelegate")
        }
        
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
    
    @available(iOS 14, *)
    private func requestATTAndSendTestEvent() {
        ATTrackingManager.requestTrackingAuthorization { status in
            DispatchQueue.main.async {
                if status == .authorized {
                    Settings.shared.isAdvertiserTrackingEnabled = true
                    Settings.shared.isAdvertiserIDCollectionEnabled = true
                    AppEvents.shared.logEvent(AppEvents.Name("activated_app"))
                    print("Lyra SDK: Confirmed - IDFA tracking enabled and event sent")
                    Logger.info("Lyra SDK: Confirmed - IDFA tracking enabled and event sent", category: "AppDelegate")
                } else {
                    Settings.shared.isAdvertiserTrackingEnabled = false
                }
            }
        }
    }
    
    private func checkFacebookConnectivity() {
        guard let url = URL(string: "https://graph.facebook.com") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        URLSession.shared.dataTask(with: request) { _, response, error in
            if let error = error {
                print("Facebook Server Reachable: NO, error: \(error.localizedDescription)")
                Logger.info("Facebook Server Reachable: NO, error: \(error.localizedDescription)", category: "AppDelegate")
                return
            }
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                print("Facebook Server Reachable: YES")
                Logger.info("Facebook Server Reachable: YES", category: "AppDelegate")
            } else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                print("Facebook Server Reachable: NO, error: HTTP \(status)")
                Logger.info("Facebook Server Reachable: NO, error: HTTP \(status)", category: "AppDelegate")
            }
        }.resume()
    }
    
    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        ApplicationDelegate.shared.application(
            app,
            open: url,
            sourceApplication: options[.sourceApplication] as? String,
            annotation: options[.annotation]
        )
    }
}
