import Foundation

struct User: Codable, Identifiable {
    let id: String
    var isPro: Bool
    var subscriptionTier: SubscriptionTier
    
    // 每日配额相关（所有订阅都是每天5首）
    var dailyQuotaUsed: Int     // 今日已使用的配额
    var dailyQuotaReserved: Int // 今日正在生成中占位的配额
    var dailyQuotaLimit: Int    // 每日配额限制（默认 5）
    var lastDailyResetDate: String?  // 上次每日重置的日期（ISO 8601 格式，只包含日期部分）
    
    // 免费配额相关（新用户5首免费）
    var freeQuotaUsed: Int      // 已使用的免费配额
    var freeQuotaLimit: Int     // 免费配额限制（默认 5）
    
    // ✅ Onboarding 状态（与用户账户绑定，跨设备同步）
    var hasSeenOnboarding: Bool  // 是否已看过 onboarding
    
    enum SubscriptionTier: String, Codable {
        case weekly
        case monthly
        case yearly
        case none
    }
    
    // 简化的订阅状态（仅用于 UI）
    var subscriptionStatus: SubscriptionStatus {
        if isPro && subscriptionTier != .none {
            return .subscribed
        }
        return .none
    }
    
    enum SubscriptionStatus {
        case subscribed
        case none
    }
    
    init(
        id: String,
        isPro: Bool = false,
        subscriptionTier: SubscriptionTier = .none,
        dailyQuotaUsed: Int = 0,
        dailyQuotaReserved: Int = 0,
        dailyQuotaLimit: Int = 5,
        lastDailyResetDate: String? = nil,
        freeQuotaUsed: Int = 0,
        freeQuotaLimit: Int = 5,
        hasSeenOnboarding: Bool = false
    ) {
        self.id = id
        self.isPro = isPro
        self.subscriptionTier = subscriptionTier
        self.dailyQuotaUsed = dailyQuotaUsed
        self.dailyQuotaReserved = dailyQuotaReserved
        self.dailyQuotaLimit = dailyQuotaLimit
        self.lastDailyResetDate = lastDailyResetDate
        self.freeQuotaUsed = freeQuotaUsed
        self.freeQuotaLimit = freeQuotaLimit
        self.hasSeenOnboarding = hasSeenOnboarding
    }
}
