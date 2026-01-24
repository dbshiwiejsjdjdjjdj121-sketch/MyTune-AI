import SwiftUI

struct ContentRootView: View {
    // ✅ 只能用 Environment 拿
    @Environment(FirebaseService.self)
    private var firebaseService
    
    // ✅ 使用会话级状态（不持久化，每次打开都重置）
    @State private var hasCompletedOnboardingInSession = false
    
    var body: some View {
        Group {
            if firebaseService.isAuthenticated {
                // ✅ 已登录：直接显示主界面
                MainTabView()
            } else if !hasCompletedOnboardingInSession {
                // ✅ 未登录且未完成 onboarding：显示 onboarding
                OnboardingView(onComplete: {
                    hasCompletedOnboardingInSession = true
                })
            } else {
                // ✅ 未登录但已完成 onboarding：显示登录页
                AuthView()
            }
        }
    }
}
