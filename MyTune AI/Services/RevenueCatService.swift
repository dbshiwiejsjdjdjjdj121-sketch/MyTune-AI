import Foundation
import RevenueCat
import FirebaseAuth
import FirebaseFunctions

// MARK: - PurchasesDelegate Wrapper

/// 独立的 Delegate 类（继承 NSObject，符合 PurchasesDelegate）
@MainActor
final class RevenueCatDelegate: NSObject, PurchasesDelegate {
    func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        // ✅ 订阅状态变化时，主动同步到 Firestore
        Task {
            await RevenueCatService.shared.syncSubscriptionStatusToFirestore(customerInfo: customerInfo)
            // ✅ 同步成功后，refreshUserData 已在 syncSubscriptionStatusToFirestore 中调用
        }
    }
}

@MainActor
@Observable
final class RevenueCatService {
    static let shared = RevenueCatService()
    
    // Subscription state
    var currentOfferings: Offerings?
    var isPurchasing = false
    var purchaseError: String?
    
    // Delegate 实例
    private let delegate = RevenueCatDelegate()
    
    private init() {}
    
    /// Initialize RevenueCat SDK
    /// Call this in AppDelegate after Firebase initialization
    func configure(apiKey: String) {
        // ⚠️ Note: apiKey should be from Firebase Functions environment variable or secure config
        // For now, we'll configure when RevenueCat SDK is added
        Purchases.configure(withAPIKey: apiKey)
        Purchases.shared.delegate = delegate  // 使用独立的 delegate
    }
    
    /// Fetch available subscription offerings
    func loadOfferings() async throws -> Offerings {
        do {
            let offerings = try await Purchases.shared.offerings()
            self.currentOfferings = offerings
            return offerings
        } catch {
            Logger.error("Failed to load RevenueCat offerings: \(error.localizedDescription)", category: "RevenueCatService")
            throw error
        }
    }
    
    /// Set RevenueCat app user ID to Firebase UID (must be called after user signs in)
    func syncAppUserID() async {
        guard let uid = Auth.auth().currentUser?.uid else {
            return
        }
        
        do {
            let (customerInfo, _) = try await Purchases.shared.logIn(uid)
            Logger.info("RevenueCat app user ID synced with Firebase UID: \(uid)", category: "RevenueCatService")
            
            // ✅ 登录后立即同步订阅状态到 Firestore
            await syncSubscriptionStatusToFirestore(customerInfo: customerInfo)
        } catch {
            Logger.warning("Failed to sync RevenueCat app user ID: \(error.localizedDescription)", category: "RevenueCatService")
        }
    }
    
    /// ✅ 新增：从 RevenueCat 获取订阅状态并同步到 Firestore
    func syncSubscriptionStatusToFirestore(customerInfo: CustomerInfo? = nil) async {
        guard let uid = Auth.auth().currentUser?.uid else {
            Logger.warning("User not authenticated, skipping subscription sync", category: "RevenueCatService")
            return
        }
        
        do {
            // ✅ 修复：如果没有传入 customerInfo，则获取最新的
            let info: CustomerInfo
            if let customerInfo = customerInfo {
                info = customerInfo
            } else {
                info = try await Purchases.shared.customerInfo()
            }
            
            // 检查是否有活跃的订阅
            let activeEntitlement = info.entitlements.active.first
            let isPro = activeEntitlement != nil
            let subscriptionTierString: String
            
            if let entitlement = activeEntitlement {
                // 从 productIdentifier 解析订阅周期
                let productId = entitlement.value.productIdentifier.lowercased()
                if productId.contains("yearly") {
                    subscriptionTierString = "yearly"
                } else if productId.contains("monthly") {
                    subscriptionTierString = "monthly"
                } else if productId.contains("weekly") {
                    subscriptionTierString = "weekly"
                } else {
                    subscriptionTierString = "none"
                }
            } else {
                subscriptionTierString = "none"
            }
            
            guard let subscriptionTier = User.SubscriptionTier(rawValue: subscriptionTierString) else {
                Logger.warning("Invalid subscription tier: \(subscriptionTierString)", category: "RevenueCatService")
                return
            }
            
            // ✅ 立即更新本地 currentUser 和缓存（乐观更新，UI 立即响应）
            if FirebaseService.shared.currentUser != nil {
                FirebaseService.shared.updateUserSubscriptionStatus(isPro: isPro, subscriptionTier: subscriptionTier)
                Logger.info("Local user subscription status updated immediately: isPro=\(isPro), tier=\(subscriptionTierString)", category: "RevenueCatService")
            }
            
            // ✅ 立即更新本地缓存
            FirebaseService.shared.cacheSubscriptionStatus(uid: uid, isPro: isPro, tier: subscriptionTier)
            
            // 调用 Cloud Function 同步到 Firestore（后台异步，不阻塞 UI）
            let functions = Functions.functions()
            let syncFunction = functions.httpsCallable("syncSubscriptionStatus")
            
            let result = try await syncFunction.call([
                "subscriptionData": [
                    "isPro": isPro,
                    "subscriptionTier": subscriptionTierString
                ]
            ])
            
            if let data = result.data as? [String: Any],
               let success = data["success"] as? Bool,
               success {
                Logger.info("Subscription status synced to Firestore: isPro=\(isPro), tier=\(subscriptionTierString)", category: "RevenueCatService")
                
                // ✅ 后台刷新用户数据（确保与 Firestore 同步，但不阻塞 UI）
                Task.detached {
                    await FirebaseService.shared.refreshUserData()
                    Logger.info("User data refreshed after subscription sync", category: "RevenueCatService")
                }
            } else {
                Logger.warning("Subscription sync returned unexpected result: \(String(describing: result.data))", category: "RevenueCatService")
            }
            
        } catch {
            Logger.warning("Failed to sync subscription status to Firestore: \(error.localizedDescription)", category: "RevenueCatService")
            // 不抛出错误，避免影响主流程
            // 注意：即使网络请求失败，本地状态和缓存已经更新，用户体验不受影响
        }
    }
    
    /// Purchase a subscription package
    func purchase(package: Package) async throws {
        guard !isPurchasing else {
            throw RevenueCatError.purchaseInProgress
        }
        
        // Ensure app user ID is synced before purchase
        await syncAppUserID()
        
        isPurchasing = true
        purchaseError = nil
        
        defer { isPurchasing = false }
        
        do {
            let (transaction, customerInfo, userCancelled) = try await Purchases.shared.purchase(package: package)
            
            // ✅ 记录订阅开始事件
            if !userCancelled {
                let product = package.storeProduct
                // ✅ 将 Decimal 转换为 Double
                let price = Double(truncating: product.price as NSDecimalNumber)
                AnalyticsService.shared.logSubscriptionStarted(tier: package.identifier, price: price)
            }
            
            if userCancelled {
                throw RevenueCatError.userCancelled
            }
            
            let transactionId = transaction?.transactionIdentifier ?? "unknown"
            Logger.info("Purchase successful: \(transactionId)", category: "RevenueCatService")
            
            // ✅ 购买成功后，立即同步订阅状态到 Firestore
            await syncSubscriptionStatusToFirestore(customerInfo: customerInfo)
            
            return
            
        } catch {
            Logger.error("Purchase failed: \(error.localizedDescription)", category: "RevenueCatService")
            purchaseError = error.localizedDescription
            throw RevenueCatError.purchaseFailed(error.localizedDescription)
        }
    }
    
    /// Restore purchases
    func restorePurchases() async throws {
        // Ensure app user ID is synced before restore
        await syncAppUserID()
        
        do {
            let customerInfo = try await Purchases.shared.restorePurchases()
            
            // ✅ 记录订阅恢复事件
            if let activeEntitlement = customerInfo.entitlements.active.first {
                AnalyticsService.shared.logSubscriptionRestored(tier: activeEntitlement.value.productIdentifier)
            }
            
            // ✅ 恢复购买后，立即同步订阅状态到 Firestore
            await syncSubscriptionStatusToFirestore(customerInfo: customerInfo)
            
            Logger.info("Purchases restored and synced to Firestore", category: "RevenueCatService")
            
        } catch {
            Logger.error("Failed to restore purchases: \(error.localizedDescription)", category: "RevenueCatService")
            throw RevenueCatError.restoreFailed(error.localizedDescription)
        }
    }
}

// MARK: - RevenueCat Errors

enum RevenueCatError: LocalizedError {
    case purchaseInProgress
    case userCancelled
    case purchaseFailed(String)
    case restoreFailed(String)
    case offeringsNotLoaded
    
    var errorDescription: String? {
        switch self {
        case .purchaseInProgress:
            return "A purchase is already in progress"
        case .userCancelled:
            return "Purchase was cancelled"
        case .purchaseFailed(let message):
            return "Purchase failed: \(message)"
        case .restoreFailed(let message):
            return "Restore failed: \(message)"
        case .offeringsNotLoaded:
            return "Subscription offerings not loaded. Please try again."
        }
    }
}
