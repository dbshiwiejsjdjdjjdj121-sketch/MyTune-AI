import SwiftUI

struct ContentRootView: View {
    // ✅ 只能用 Environment 拿
    @Environment(FirebaseService.self)
    private var firebaseService
    
    var body: some View {
        Group {
            if firebaseService.isAuthenticated {
                MainTabView()
            } else {
                AuthView()
            }
        }
    }
}
