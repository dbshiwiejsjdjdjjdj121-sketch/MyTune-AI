import Foundation
import RevenueCat
import FirebaseAuth

// MARK: - PurchasesDelegate Wrapper

/// 独立的 Delegate 类（继承 NSObject，符合 PurchasesDelegate）
@MainActor
final class RevenueCatDelegate: NSObject, PurchasesDelegate {
    func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        // Handle subscription status updates
        // RevenueCat webhook will handle Firestore updates
        print("✅ RevenueCat customer info updated")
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
    func loadOfferings() async throws {
        do {
            let offerings = try await Purchases.shared.offerings()
            self.currentOfferings = offerings
        } catch {
            print("❌ Failed to load RevenueCat offerings: \(error)")
            throw error
        }
    }
    
    /// Set RevenueCat app user ID to Firebase UID (must be called after user signs in)
    func syncAppUserID() async {
        guard let uid = Auth.auth().currentUser?.uid else {
            return
        }
        
        do {
            _ = try await Purchases.shared.logIn(uid)
            print("✅ RevenueCat app user ID synced with Firebase UID: \(uid)")
        } catch {
            print("⚠️ Failed to sync RevenueCat app user ID: \(error)")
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
            
            if userCancelled {
                throw RevenueCatError.userCancelled
            }
            
            let transactionId = transaction?.transactionIdentifier ?? "unknown"
            print("✅ Purchase successful: \(transactionId)")
            return
            
        } catch {
            print("❌ Purchase failed: \(error)")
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
            print("✅ Purchases restored")
            
        } catch {
            print("❌ Failed to restore purchases: \(error)")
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
