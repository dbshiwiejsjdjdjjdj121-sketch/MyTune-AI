import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage
import FirebaseFunctions
import AuthenticationServices
import GoogleSignIn
import CryptoKit

// MARK: - Sign In Method

enum SignInMethod {
    case anonymous
    case apple
    case google
    case email
    
    var displayName: String {
        switch self {
        case .anonymous: return "Guest"
        case .apple: return "Apple ID"
        case .google: return "Google"
        case .email: return "Email"
        }
    }
}

// MARK: - Account Deletion Error

enum AccountDeletionError: Error {
    case notFound
    case networkError
    case permissionDenied
    case unknown(String)
    
    static func from(_ error: Error) -> AccountDeletionError {
        let errorString = error.localizedDescription.lowercased()
        if errorString.contains("not found") || errorString.contains("not_found") {
            return .notFound
        }
        if errorString.contains("permission") || errorString.contains("permission-denied") {
            return .permissionDenied
        }
        if errorString.contains("network") || errorString.contains("timeout") {
            return .networkError
        }
        return .unknown(error.localizedDescription)
    }
}

@MainActor
@Observable
final class FirebaseService {
    static let shared = FirebaseService()
    
    private(set) var currentUser: User?
    private(set) var isAuthenticated: Bool = false
    private(set) var signInMethod: SignInMethod = .anonymous
    private(set) var isAnonymousUser: Bool = true
    
    // 唯一的合法 uid 入口（ViewModel 永遠不應該直接訪問 Auth.auth()）
    var currentUID: String? {
        currentUser?.id
    }
    
    // Retain delegate to prevent deallocation during Apple Sign-In
    private var appleSignInDelegate: AppleSignInDelegate?
    
    let db: Firestore
    let storage: Storage
    
    // ✅ 本地缓存订阅状态
    private let userDefaults = UserDefaults.standard
    private let subscriptionStatusKey = "cached_subscription_status_"
    private let cacheExpirationHours: TimeInterval = 24 * 60 * 60 // 24小时
    
    private init() {
        self.db = Firestore.firestore()
        self.storage = Storage.storage()
        syncAuthState()
        // 異步加載用戶數據
        checkAuthState()
    }
    
    // MARK: - Auth State Sync
    
    private func syncAuthState() {
        guard let user = Auth.auth().currentUser else {
            isAuthenticated = false
            isAnonymousUser = true
            signInMethod = .anonymous
            currentUser = nil
            return
        }
        
        isAuthenticated = true
        isAnonymousUser = user.isAnonymous
        
        // 檢測登入方式
        if user.isAnonymous {
            signInMethod = .anonymous
        } else if user.providerData.contains(where: { $0.providerID == "apple.com" }) {
            signInMethod = .apple
        } else if user.providerData.contains(where: { $0.providerID == "google.com" }) {
            signInMethod = .google
        } else {
            signInMethod = .email
        }
        
        // 🔥 關鍵：如果 currentUser 為 nil，立即創建 fallback user
        // 這樣可以確保一旦認證成功，currentUID 就一定有值
        // 避免 race condition：loadUserData 是異步的，但我們需要立即有 uid
        if currentUser == nil {
            let fallbackUser = makeLocalUser(uid: user.uid)
            currentUser = fallbackUser
            Logger.info("Created fallback user immediately after auth success", category: "FirebaseService")
        }
    }
    
    // MARK: - Authentication State
    
    private func checkAuthState() {
        if let firebaseUser = Auth.auth().currentUser {
            Task {
                await loadUserData(uid: firebaseUser.uid)
            }
        }
    }
    
    // MARK: - Sign in with Apple

    private func authenticateWithCredential(_ credential: AuthCredential) async throws -> AuthDataResult {
        if let current = Auth.auth().currentUser, current.isAnonymous {
            do {
                return try await current.link(with: credential)
            } catch let error as NSError {
                let code = AuthErrorCode(rawValue: error.code)
                if code == .credentialAlreadyInUse || code == .providerAlreadyLinked || code == .emailAlreadyInUse {
                    Logger.warning("Anonymous account link failed; falling back to sign-in (UID may change)", category: "FirebaseService")
                    return try await Auth.auth().signIn(with: credential)
                }
                throw error
            }
        }

        return try await Auth.auth().signIn(with: credential)
    }
    
    func signInWithApple() async throws {
        // Generate a random nonce for security
        let nonce = try randomNonceString()
        
        let appleIDProvider = ASAuthorizationAppleIDProvider()
        let request = appleIDProvider.createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = sha256(nonce)
        
        let authorizationController = ASAuthorizationController(authorizationRequests: [request])
        
        // Execute Apple authorization flow with delegate retention
        let appleCredential = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>) in
            let delegate = AppleSignInDelegate { result in
                // Clear strong reference after completion
                self.appleSignInDelegate = nil
                continuation.resume(with: result)
            }
            
            // Retain delegate to prevent deallocation
            self.appleSignInDelegate = delegate
            
            authorizationController.delegate = delegate
            authorizationController.presentationContextProvider = delegate
            authorizationController.performRequests()
        }
        
        // Get Apple ID Token and convert to String
        guard let appleIDToken = appleCredential.identityToken,
              let idTokenString = String(data: appleIDToken, encoding: .utf8) else {
            throw AuthError.tokenError
        }
        
        // Create Firebase credential with fullName for first-time login
        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idTokenString,
            rawNonce: nonce,
            fullName: appleCredential.fullName
        )
        
        // Execute Firebase sign-in (link if current user is anonymous)
        let authResult = try await authenticateWithCredential(firebaseCredential)
        syncAuthState()  // 先同步狀態並創建 fallback user
        await loadUserData(uid: authResult.user.uid)  // 後台加載真實數據（不阻塞）
        
        // ✅ 登录后同步 RevenueCat 订阅状态到 Firestore
        await RevenueCatService.shared.syncAppUserID()
    }
    
    // MARK: - Helper Methods for Apple Sign-In
    
    private func randomNonceString(length: Int = 32) throws -> String {
        guard length > 0 else {
            throw AuthError.tokenError
        }
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length
        
        while remainingLength > 0 {
            let randoms: [UInt8] = try (0..<16).map { _ in
                var random: UInt8 = 0
                let errorCode = SecRandomCopyBytes(kSecRandomDefault, 1, &random)
                if errorCode != errSecSuccess {
                    throw AuthError.tokenError
                }
                return random
            }
            
            randoms.forEach { random in
                if remainingLength == 0 {
                    return
                }
                
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remainingLength -= 1
                }
            }
        }
        
        return result
    }
    
    private func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        let hashString = hashedData.compactMap {
            String(format: "%02x", $0)
        }.joined()
        
        return hashString
    }
    
    // MARK: - Google Sign In
    
    /// 獲取 root view controller（穩定的方式）
    private func topViewController() throws -> UIViewController {
        guard
            let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first,
            let root = scene.windows.first?.rootViewController
        else {
            throw AuthError.presentationError
        }
        
        return root
    }
    
    func signInWithGoogle() async throws {
        // 1. 從 Firebase 配置獲取 Web Client ID（官方推薦方式）
        // Firebase 在 options.clientID 裡返回的就是 Google Sign-In 要用的 Web Client ID
        guard let webClientID = FirebaseApp.app()?.options.clientID else {
            Logger.error("Google Sign-In: Missing Web Client ID in Firebase configuration", category: "FirebaseService")
            throw AuthError.configurationError
        }
        
        // 2. 配置 Google Sign-In（使用 Web Client ID）
        let config = GIDConfiguration(clientID: webClientID)
        GIDSignIn.sharedInstance.configuration = config
        
        // 3. 獲取 root view controller（穩定方式）
        let rootVC = try topViewController()
        
        // 4. 執行 Google Sign-In
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootVC)
        
        // 5. 獲取 ID Token
        guard let idToken = result.user.idToken?.tokenString else {
            Logger.error("Google Sign-In: Missing ID token", category: "FirebaseService")
            throw AuthError.tokenError
        }
        
        // 6. 創建 Firebase credential
        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
        
        // 7. 使用 Firebase 登錄（匿名用户优先 link，避免丢失 guest 数据）
        let authResult = try await authenticateWithCredential(credential)
        
        // 8. 同步狀態、加載用戶數據、同步 RevenueCat（單一路徑，避免重複調用）
        syncAuthState()
        await loadUserData(uid: authResult.user.uid)
        await RevenueCatService.shared.syncAppUserID()
    }
    
    // MARK: - Anonymous Sign In
    
    func signInAnonymously() async throws {
        let authResult = try await Auth.auth().signInAnonymously()
        syncAuthState()  // 先同步狀態並創建 fallback user
        await loadUserData(uid: authResult.user.uid)  // 後台加載真實數據（不阻塞）
    }
    
    // MARK: - Subscription Status Caching
    
    /// 保存订阅状态到本地缓存
    func cacheSubscriptionStatus(uid: String, isPro: Bool, tier: User.SubscriptionTier) {
        let key = "\(subscriptionStatusKey)\(uid)"
        let data: [String: Any] = [
            "isPro": isPro,
            "subscriptionTier": tier.rawValue,
            "cachedAt": Date().timeIntervalSince1970
        ]
        userDefaults.set(data, forKey: key)
        Logger.info("Subscription status cached: isPro=\(isPro), tier=\(tier.rawValue)", category: "FirebaseService")
    }
    
    /// 从本地缓存读取订阅状态
    private func loadCachedSubscriptionStatus(uid: String) -> (isPro: Bool, tier: User.SubscriptionTier)? {
        let key = "\(subscriptionStatusKey)\(uid)"
        guard let data = userDefaults.dictionary(forKey: key),
              let isPro = data["isPro"] as? Bool,
              let tierString = data["subscriptionTier"] as? String,
              let tier = User.SubscriptionTier(rawValue: tierString),
              let cachedAt = data["cachedAt"] as? TimeInterval else {
            return nil
        }
        
        // 检查缓存是否过期（24小时）
        let cacheAge = Date().timeIntervalSince1970 - cachedAt
        if cacheAge > cacheExpirationHours {
            Logger.debug("Cached subscription status expired (age: \(Int(cacheAge/3600))h), ignoring", category: "FirebaseService")
            return nil
        }
        
        return (isPro, tier)
    }
    
    /// 清除指定用户的订阅状态缓存
    private func clearCachedSubscriptionStatus(uid: String) {
        let key = "\(subscriptionStatusKey)\(uid)"
        userDefaults.removeObject(forKey: key)
        Logger.debug("Cleared cached subscription status for user: \(uid)", category: "FirebaseService")
    }
    
    /// 更新当前用户的订阅状态（内部方法，供 RevenueCatService 调用）
    func updateUserSubscriptionStatus(isPro: Bool, subscriptionTier: User.SubscriptionTier) {
        if var user = currentUser {
            user.isPro = isPro
            user.subscriptionTier = subscriptionTier
            currentUser = user
            Logger.info("User subscription status updated: isPro=\(isPro), tier=\(subscriptionTier.rawValue)", category: "FirebaseService")
        }
    }
    
    // MARK: - User Data Management
    
    /// 創建本地 fallback 用戶（用於 Firestore 失敗時）
    private func makeLocalUser(uid: String) -> User {
        // 獲取今天的日期字符串（用於每日重置）
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let todayString = dateFormatter.string(from: Date())
        
        return User(
            id: uid,
            isPro: false,
            subscriptionTier: .none,
            dailyQuotaUsed: 0,
            dailyQuotaReserved: 0,
            dailyQuotaLimit: 5,
            lastDailyResetDate: todayString,
            freeQuotaUsed: 0,
            freeQuotaLimit: 5,
            hasSeenOnboarding: false
        )
    }
    
    private func loadUserData(uid: String) async {
        // ✅ 先读取本地缓存的订阅状态，立即更新 UI（乐观更新）
        if let cached = loadCachedSubscriptionStatus(uid: uid) {
            if var user = currentUser {
                // 如果已有用户数据，立即更新订阅状态
                user.isPro = cached.isPro
                user.subscriptionTier = cached.tier
                currentUser = user
                Logger.info("Using cached subscription status: isPro=\(cached.isPro), tier=\(cached.tier.rawValue)", category: "FirebaseService")
            } else {
                // 如果还没有用户数据，创建带缓存订阅状态的用户
                var user = makeLocalUser(uid: uid)
                user.isPro = cached.isPro
                user.subscriptionTier = cached.tier
                currentUser = user
                Logger.info("Created user with cached subscription status: isPro=\(cached.isPro), tier=\(cached.tier.rawValue)", category: "FirebaseService")
            }
        }
        
        // 然后从 Firestore 读取完整数据（后台同步）
        do {
            let document = try await db.collection("users").document(uid).getDocument()
            
            if document.exists {
                if let userData = try? document.data(as: User.self) {
                    currentUser = userData
                    
                    // ✅ 更新本地缓存
                    cacheSubscriptionStatus(uid: uid, isPro: userData.isPro, tier: userData.subscriptionTier)
                    
                    Logger.info("User data loaded from Firestore and cache updated", category: "FirebaseService")
                    return
                }
            }
            
            // 文檔不存在或解析失敗，創建新文檔
            Logger.warning("User document not found or invalid, creating...", category: "FirebaseService")
            await createUserDocument(uid: uid)
            
        } catch {
            Logger.error(error, category: "FirebaseService")
            // 🔥 關鍵：即使 Firestore 失敗，也設置本地用戶（解鎖 UI）
            // 如果已经有缓存的订阅状态，使用它；否则创建 fallback user
            if currentUser == nil {
                let fallbackUser = makeLocalUser(uid: uid)
                currentUser = fallbackUser
                Logger.warning("Using fallback user (Firestore unavailable)", category: "FirebaseService")
            }
            
            // 後台嘗試創建文檔（不阻塞 UI）
            Task.detached { [weak self] in
                await self?.createUserDocument(uid: uid)
            }
        }
    }
    
    private func createUserDocument(uid: String) async {
        let user = makeLocalUser(uid: uid)
        
        do {
            try db.collection("users").document(uid).setData(from: user)
            // 只有在成功時才更新（避免覆蓋可能的更新）
            if currentUser == nil || currentUser?.id == uid {
                currentUser = user
            }
            Logger.info("User document created in Firestore", category: "FirebaseService")
        } catch {
            Logger.error(error, category: "FirebaseService")
            // 即使 Firestore 寫失敗，也設置本地用戶
            if currentUser == nil {
                currentUser = user
                Logger.warning("Using local user (Firestore write failed)", category: "FirebaseService")
            }
        }
    }
    
    // MARK: - Quota Management
    
    /// Optimistic 更新配额（用于 UI 立即响应）
    func optimisticConsumeQuota() {
        guard var user = currentUser else { return }
        
        let isSubscribed = user.isPro && user.subscriptionTier != .none
        
        if isSubscribed {
            // 订阅用户：更新每日配额
            user.dailyQuotaUsed += 1
            Logger.debug("Optimistic quota update: dailyQuotaUsed = \(user.dailyQuotaUsed)", category: "FirebaseService")
        } else {
            // 未订阅用户：更新免费配额
            user.freeQuotaUsed += 1
            Logger.debug("Optimistic quota update: freeQuotaUsed = \(user.freeQuotaUsed)", category: "FirebaseService")
        }
        
        currentUser = user
    }
    
    /// 刷新用户数据（后台同步）
    func refreshUserData() async {
        guard let uid = currentUID else { return }
        await loadUserData(uid: uid)
    }
    
    // MARK: - Onboarding Management
    
    /// 标记用户已完成 onboarding（更新 Firestore 和本地状态）
    func markOnboardingComplete() async {
        guard let uid = currentUID else {
            Logger.warning("Cannot mark onboarding complete: no user ID", category: "FirebaseService")
            return
        }
        
        // 乐观更新本地状态
        if var user = currentUser {
            user.hasSeenOnboarding = true
            currentUser = user
        }
        
        // 更新 Firestore
        do {
            try await db.collection("users").document(uid).updateData([
                "hasSeenOnboarding": true
            ])
            Logger.info("Onboarding status updated in Firestore", category: "FirebaseService")
        } catch {
            Logger.error(error, category: "FirebaseService")
            // 即使 Firestore 更新失败，本地状态已更新，用户体验不受影响
        }
    }
    
    // MARK: - Account Deletion
    
    func deleteAccount() async throws {
        guard let uid = Auth.auth().currentUser?.uid else {
            throw AuthError.notAuthenticated
        }
        
        // Call Cloud Function to delete all user data
        let functions = Functions.functions()
        let deleteAccountFunction = functions.httpsCallable("deleteUserAccount")
        
        do {
            _ = try await deleteAccountFunction.call(["uid": uid])
        } catch let error as NSError {
            // ✅ 處理 NOT FOUND 錯誤（帳號可能已經被刪除）
            let errorCode = error.domain
            let errorMessage = error.localizedDescription.lowercased()
            
            if errorCode == "FIRFunctionsErrorDomain" && 
               (errorMessage.contains("not found") || errorMessage.contains("not_found")) {
                // NOT FOUND = 帳號已經被刪除，視為成功
                Logger.info("Account already deleted or not found, treating as success", category: "FirebaseService")
            } else {
                throw AccountDeletionError.from(error)
            }
        }
        
        // 刪除 Auth 記錄（如果是匿名用戶，這會自動處理）
        if let user = Auth.auth().currentUser, !user.isAnonymous {
            try? await user.delete()
        }
        
        // Sign out after successful deletion
        try Auth.auth().signOut()
        syncAuthState()
    }
    
    // MARK: - Sign Out
    
    func signOut() throws {
        // ✅ 清除当前用户的缓存（登出时清除）
        if let uid = currentUID {
            clearCachedSubscriptionStatus(uid: uid)
        }
        
        try Auth.auth().signOut()
        syncAuthState()
    }
    
    // MARK: - Song Signed URL
    
    /// 获取歌曲的 Signed URL（用于播放）
    func getSongSignedUrl(songId: String) async throws -> String {
        let functions = Functions.functions()
        let getSignedUrlFunction = functions.httpsCallable("getSongSignedUrl")
        
        let result = try await getSignedUrlFunction.call(["songId": songId])
        
        guard let data = result.data as? [String: Any],
              let signedUrl = data["signedUrl"] as? String else {
            throw NSError(
                domain: "FirebaseService",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to get signed URL"]
            )
        }
        
        return signedUrl
    }
}

// MARK: - Auth Error

enum AuthError: LocalizedError {
    case tokenError
    case configurationError
    case presentationError
    case notAuthenticated
    case deletionFailed(String)
    
    var errorDescription: String? {
        switch self {
        case .tokenError:
            return "Failed to get authentication token"
        case .configurationError:
            return "Firebase configuration error"
        case .presentationError:
            return "Unable to present sign-in view"
        case .notAuthenticated:
            return "User is not authenticated"
        case .deletionFailed(let message):
            return "Account deletion failed: \(message)"
        }
    }
}

// MARK: - Apple Sign In Delegate

class AppleSignInDelegate: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private let completion: (Result<ASAuthorizationAppleIDCredential, Error>) -> Void
    
    init(completion: @escaping (Result<ASAuthorizationAppleIDCredential, Error>) -> Void) {
        self.completion = completion
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        if let appleIDCredential = authorization.credential as? ASAuthorizationAppleIDCredential {
            completion(.success(appleIDCredential))
        }
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        completion(.failure(error))
    }
    
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first {
            return window
        }
        return UIWindow()
    }
}
