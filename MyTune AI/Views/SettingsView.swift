import SwiftUI
import RevenueCat

// MARK: - Active Sheet Enum

enum ActiveSheet: Identifiable {
    case signIn
    case subscription
    case usage
    case privacyPolicy
    case termsOfService
    
    var id: Int {
        switch self {
        case .signIn: return 1
        case .subscription: return 2
        case .usage: return 3
        case .privacyPolicy: return 4
        case .termsOfService: return 5
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @Environment(FirebaseService.self)
    private var firebaseService
    @Environment(LanguageManager.self)
    private var languageManager
    
    // ✅ 新增：用于程序化跳转到 Gallery
    @Binding var selectedTab: Int
    
    // Sheet state (統一管理)
    @State private var activeSheet: ActiveSheet?
    
    // Delete account states
    @State private var showDeleteConfirm = false
    @State private var showSuccess = false
    @State private var showError = false
    @State private var successMessage: String?
    @State private var errorMessage: String?
    @State private var isDeleting = false
    
    var body: some View {
        @Bindable var lm = languageManager
        NavigationStack {
            ZStack {
                // ✅ 背景放在 ZStack 外層
                Color.black.ignoresSafeArea()
                
                List {
                    // MARK: - Language Section (iOS native dropdown menu)
                    Section {
                        Picker(selection: $lm.currentLanguage) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang == .system ? L10n.Settings.languageSystemDefault : lang.displayName)
                                    .tag(lang)
                            }
                        } label: {
                            HStack {
                                Image(systemName: "globe")
                                    .foregroundColor(.blue)
                                Text(L10n.Settings.language)
                                    .foregroundColor(.white)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.gray)
                    } header: {
                        Text(L10n.Settings.language)
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Account Section
                    Section {
                        Button {
                            activeSheet = .signIn
                        } label: {
                            clickableRow(
                                L10n.Settings.signInMethod,
                                firebaseService.signInMethod.displayName
                            )
                        }
                        .buttonStyle(.plain)
                        
                        if let user = firebaseService.currentUser {
                            Button {
                                activeSheet = .subscription
                            } label: {
                                clickableRow(
                                    L10n.Settings.subscription,
                                    user.subscriptionTier == .none
                                        ? L10n.Common.free
                                        : user.subscriptionTier.rawValue.capitalized
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(L10n.Settings.account)
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Storage Section
                    Section {
                        Button {
                            selectedTab = 1
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.Settings.offlineLibrary)
                                        .foregroundColor(.white)
                                    Text(String(format: L10n.Settings.localSongsCountFormat, LibraryService.shared.getLocalSongCount()))
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.gray.opacity(0.5))
                            }
                        }
                        .buttonStyle(.plain)
                    } header: {
                        Text(L10n.Settings.storage)
                    } footer: {
                        Text(L10n.Settings.storageFooter)
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Legal Section
                    Section {
                        Button {
                            activeSheet = .privacyPolicy
                        } label: {
                            HStack {
                                Text(L10n.Settings.privacyPolicy)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.gray.opacity(0.5))
                            }
                        }
                        .buttonStyle(.plain)
                        
                        Button {
                            activeSheet = .termsOfService
                        } label: {
                            HStack {
                                Text(L10n.Settings.termsOfService)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.gray.opacity(0.5))
                            }
                        }
                        .buttonStyle(.plain)
                    } header: {
                        Text(L10n.Settings.legal)
                    } footer: {
                        Text(L10n.Settings.legalFooter)
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Danger Zone
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            centerRow(
                                isLoading: isDeleting,
                                title: L10n.Settings.deleteAccount
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isDeleting)
                    } header: {
                        Text(L10n.Settings.dangerZone)
                    } footer: {
                        if firebaseService.isAnonymousUser {
                            Text(L10n.Settings.dangerZoneFooterGuest)
                        } else {
                            Text(L10n.Settings.dangerZoneFooterSignedIn)
                        }
                    }
                    .listRowBackground(Color.red.opacity(0.25))
                }
                .scrollContentBackground(.hidden)
                .foregroundColor(.white)
            }
            .navigationTitle(L10n.Settings.title)
            .navigationBarTitleDisplayMode(.large)
            
            // MARK: - Unified Sheet (統一管理)
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .signIn:
                    SignInInfoSheet(
                        signInMethod: firebaseService.signInMethod,
                        isAnonymous: firebaseService.isAnonymousUser
                    )
                case .subscription:
                    SubscriptionSheet(
                        subscriptionTier: firebaseService.currentUser?.subscriptionTier ?? .none
                    )
                case .usage:
                    // 根据新配额系统，不显示具体次数
                    // 可以显示订阅状态或移除这个 sheet
                    Text(L10n.Settings.usageInfoManaged)
                        .padding()
                case .privacyPolicy:
                    PrivacyPolicyView()
                case .termsOfService:
                    SupportTermsView()
                }
            }
            
            // MARK: - Delete Alert
            .alert(L10n.Settings.deleteAccount, isPresented: $showDeleteConfirm) {
                Button(L10n.Common.cancel, role: .cancel) {}
                Button(L10n.Common.delete, role: .destructive) {
                    Task { await deleteAccount() }
                }
            } message: {
                if firebaseService.isAnonymousUser {
                    Text(L10n.Settings.deleteConfirmGuest)
                } else {
                    Text(L10n.Settings.deleteConfirmSignedIn)
                }
            }
            
            // MARK: - Success Alert
            .alert(L10n.Common.success, isPresented: $showSuccess) {
                Button(L10n.Common.ok) {
                    successMessage = nil
                }
            } message: {
                if let message = successMessage {
                    Text(message)
                }
            }
            
            // MARK: - Error Alert
            .alert(L10n.Common.error, isPresented: $showError) {
                Button(L10n.Common.ok) {
                    errorMessage = nil
                }
            } message: {
                if let error = errorMessage {
                    Text(error)
                } else {
                    Text(L10n.Common.unknownError)
                }
            }
        }
    }
    
    // MARK: - Helper Views
    
    private func clickableRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            HStack(spacing: 4) {
                Text(value)
                    .foregroundColor(.gray)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.gray.opacity(0.5))
            }
        }
        .contentShape(Rectangle())
    }
    
    private func centerRow(isLoading: Bool, title: String) -> some View {
        HStack {
            Spacer()
            if isLoading {
                ProgressView()
                    .tint(.white)
            } else {
                Text(title)
            }
            Spacer()
        }
    }
    
    // MARK: - Actions
    
    private func deleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }
        
        do {
            try await firebaseService.deleteAccount()
            successMessage = L10n.Settings.accountDeletedSuccess
            showSuccess = true
        } catch let error as AccountDeletionError {
            if case .notFound = error {
                successMessage = L10n.Settings.accountDeletedSuccess
                showSuccess = true
                return
            }
            errorMessage = L10n.Settings.deleteAccountFailed
            showError = true
        } catch {
            errorMessage = L10n.Settings.deleteAccountFailed
            showError = true
            Logger.error(error, category: "SettingsView")
        }
    }
}

// MARK: - Sign In Info Sheet

struct SignInInfoSheet: View {
    let signInMethod: SignInMethod
    let isAnonymous: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(FirebaseService.self) private var firebaseService
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                VStack(spacing: 24) {
                    // Current Status
                    VStack(spacing: 12) {
                        Image(systemName: isAnonymous ? "person.crop.circle" : "person.crop.circle.fill.badge.checkmark")
                            .font(.system(size: 48))
                            .foregroundColor(.white)
                        
                        Text(isAnonymous ? L10n.SignInSheet.guestAccount : L10n.SignInSheet.signedIn)
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundColor(.white)
                        
                        Text(String(format: L10n.SignInSheet.methodFormat, signInMethod.displayName))
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                    .padding(.top, 40)
                    
                    if isAnonymous {
                        // Guest Account Info
                        VStack(alignment: .leading, spacing: 16) {
                            Text(L10n.SignInSheet.guestAboutTitle)
                                .font(.headline)
                                .foregroundColor(.white)
                            
                            VStack(alignment: .leading, spacing: 12) {
                                infoRow(L10n.SignInSheet.guestStoredLocally)
                                infoRow(L10n.SignInSheet.guestTemporary)
                                infoRow(L10n.SignInSheet.guestDataMayBeLost)
                            }
                        }
                        .padding()
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(12)

                        // Upgrade CTA
                        VStack(spacing: 12) {
                            Text(L10n.SignInSheet.guestUpgradePrompt)
                                .font(.subheadline)
                                .foregroundColor(.gray)
                                .multilineTextAlignment(.center)
                            
                            Button {
                                Task {
                                    do {
                                        try await firebaseService.signInWithApple()
                                        dismiss()
                                    } catch {
                                        // Error handling can be added here
                                    }
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "apple.logo")
                                    Text(L10n.SignInSheet.continueWithApple)
                                }
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .background(Color.white.opacity(0.1))
                                .cornerRadius(12)
                            }
                        }
                    } else {
                        // Signed In Info
                        VStack(alignment: .leading, spacing: 12) {
                            Text(String(format: L10n.SignInSheet.signedInSecurelyFormat, signInMethod.displayName))
                                .font(.body)
                                .foregroundColor(.gray)
                            
                            Text(L10n.SignInSheet.creationsSynced)
                                .font(.body)
                                .foregroundColor(.gray)
                        }
                        .padding()
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(12)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
            .navigationTitle(L10n.SignInSheet.accountTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.SignInSheet.done) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
    
    private func infoRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "circle.fill")
                .font(.system(size: 6))
                .foregroundColor(.gray)
                .padding(.top, 6)
            Text(text)
                .font(.body)
                .foregroundColor(.white)
            Spacer()
        }
    }
}

// MARK: - Subscription Sheet

struct SubscriptionSheet: View {
    let subscriptionTier: User.SubscriptionTier
    @Environment(\.dismiss) private var dismiss
    @Environment(FirebaseService.self) private var firebaseService
    @State private var subscriptionViewModel = SubscriptionViewModel()
    @State private var activeLegalSheet: ActiveSheet? // ✅ 用于法律链接 sheet
    
    private var isSubscriptionAvailable: Bool {
        RevenueCatService.shared.isConfigured
    }
    
    // ✅ 根据订阅状态显示不同的功能描述
    private var featuresList: [(title: String, subtitle: String?)] {
        if subscriptionTier == .none {
            // Free 用户：5首终身额度
            return [
                (L10n.Subscription.freeFeature1, nil),
                (L10n.Subscription.freeFeature2, nil),
                (L10n.Subscription.freeFeature3, nil)
            ]
        } else {
            // Pro 用户：5首每天
            return [
                (L10n.Subscription.proFeature1, L10n.Subscription.proFeature1Subtitle),
                (L10n.Subscription.proFeature2, nil),
                (L10n.Subscription.proFeature3, nil),
                (L10n.Subscription.proFeature4, nil)
            ]
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Current Status
                        VStack(spacing: 12) {
                            Image(systemName: subscriptionTier == .none ? "crown" : "crown.fill")
                                .font(.system(size: 48))
                                .foregroundColor(subscriptionTier == .none ? .gray : .yellow)
                            
                            Text(subscriptionTier == .none ? L10n.Subscription.currentPlanFree : L10n.Subscription.currentPlanPro)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                        }
                        .padding(.top, 20)
                        
                        // Features - ✅ 使用动态列表
                        VStack(alignment: .leading, spacing: 16) {
                            Text(L10n.Subscription.benefitsTitle)
                                .font(.headline)
                                .foregroundColor(.white)
                            
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(Array(featuresList.enumerated()), id: \.offset) { _, feature in
                                    featureRow(feature.title, subtitle: feature.subtitle)
                                }
                            }
                        }
                        .padding()
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(12)

                        if !isSubscriptionAvailable {
                            Text(SubscriptionViewModel.unavailableMessage)
                                .font(.subheadline)
                                .foregroundColor(.orange)
                                .multilineTextAlignment(.center)
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(Color.orange.opacity(0.12))
                                .cornerRadius(12)
                        }
                        
                        // ✅ 始终显示订阅选项（即使未登录）
                        subscriptionPlansView
                        
                        // ✅ 法律链接（必须放在底部）
                        legalLinksView
                            .padding(.top, 20)
                            .padding(.bottom, 40)
                    }
                    .padding(.horizontal, 24)
                }
            }
            .navigationTitle(L10n.Subscription.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // ✅ Restore Purchase 放在右上角
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.Subscription.restore) {
                        Task {
                            await subscriptionViewModel.restorePurchases()
                        }
                    }
                    .foregroundColor(.blue)
                    .disabled(!isSubscriptionAvailable)
                }
                
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L10n.Subscription.done) {
                        dismiss()
                    }
                }
            }
            .alert(L10n.Subscription.purchaseSuccessTitle, isPresented: $subscriptionViewModel.showPurchaseSuccess) {
                Button(L10n.Common.ok) {
                    dismiss()
                }
            } message: {
                Text(L10n.Subscription.purchaseSuccessMessage)
            }
            .alert(L10n.Subscription.purchaseFailedTitle, isPresented: $subscriptionViewModel.showPurchaseError) {
                Button(L10n.Common.ok) { }
            } message: {
                Text(subscriptionViewModel.purchaseError ?? L10n.Subscription.purchaseFailedDefaultMessage)
            }
            .alert(L10n.Subscription.restoreSuccessTitle, isPresented: $subscriptionViewModel.showRestoreSuccess) {
                Button(L10n.Common.ok) {
                    dismiss()
                }
            } message: {
                Text(L10n.Subscription.restoreSuccessMessage)
            }
        }
        .presentationDetents([.large])
        .task {
            if isSubscriptionAvailable {
                await subscriptionViewModel.loadOfferings()
            } else {
                subscriptionViewModel.purchaseError = SubscriptionViewModel.unavailableMessage
            }
        }
        // ✅ 法律链接 sheet
        .sheet(item: $activeLegalSheet) { sheet in
            switch sheet {
            case .privacyPolicy:
                PrivacyPolicyView()
            case .termsOfService:
                SupportTermsView()
            default:
                EmptyView()
            }
        }
    }
    
    // ✅ 法律链接视图
    private var legalLinksView: some View {
        VStack(spacing: 8) {
            Text(L10n.Subscription.legalIntro)
                .font(.system(size: 10))
                .foregroundColor(.gray.opacity(0.6))
            
            HStack(spacing: 8) {
                Button {
                    activeLegalSheet = .privacyPolicy
                } label: {
                    Text(L10n.Subscription.legalPrivacy)
                        .font(.system(size: 10))
                        .foregroundColor(.blue.opacity(0.7))
                }
                
                Text("•")
                    .font(.system(size: 10))
                    .foregroundColor(.gray.opacity(0.4))
                
                Button {
                    activeLegalSheet = .termsOfService
                } label: {
                    Text(L10n.Subscription.legalTermsOfUse)
                        .font(.system(size: 10))
                        .foregroundColor(.blue.opacity(0.7))
                }
                
                Text("•")
                    .font(.system(size: 10))
                    .foregroundColor(.gray.opacity(0.4))
                
                // ✅ Apple EULA 链接（打开网页）
                Link(L10n.Subscription.legalEula, destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    .font(.system(size: 10))
                    .foregroundColor(.blue.opacity(0.7))
            }
            
            Text(L10n.Subscription.legalAutoRenew)
                .font(.system(size: 9))
                .foregroundColor(.gray.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.top, 4)
        }
        .padding(.vertical, 12)
    }
    
    // MARK: - Subscription Plans View
    
    // ✅ 计算属性：排序后的 Packages（缓存排序结果）
    private var sortedPackages: [Package] {
        guard let offerings = subscriptionViewModel.currentOfferings,
              let currentOffering = offerings.current,
              !currentOffering.availablePackages.isEmpty else {
            return []
        }
        return sortPackagesByPriority(currentOffering.availablePackages)
    }
    
    // ✅ 订阅选项视图 - 从 RevenueCat 动态加载价格
    private var subscriptionPlansView: some View {
        VStack(spacing: 16) {
            if !isSubscriptionAvailable {
                EmptyView()
            } else if subscriptionTier == .none {
                if !sortedPackages.isEmpty {
                    // ✅ 从 RevenueCat 动态加载价格，并排序（Yearly 优先）
                    ForEach(Array(sortedPackages.enumerated()), id: \.element.identifier) { index, package in
                        subscriptionPlanCardFromPackage(package: package)
                    }
                } else {
                    // ✅ Fallback: 如果 RevenueCat 加载失败，显示硬编码价格
                    fallbackSubscriptionPlans
                }
            } else {
                // Already subscribed
                VStack(spacing: 12) {
                    Text(String(format: L10n.Subscription.alreadySubscribedFormat, subscriptionTier.rawValue.capitalized))
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .background(Color.green.opacity(0.1))
                .cornerRadius(12)
            }
        }
    }
    
    // ✅ 排序 Packages：Yearly 优先，然后是 Monthly，最后是 Weekly
    private func sortPackagesByPriority(_ packages: [Package]) -> [Package] {
        packages.sorted { p1, p2 in
            let priority1 = packagePriority(p1)
            let priority2 = packagePriority(p2)
            return priority1 < priority2
        }
    }
    
    private func packagePriority(_ package: Package) -> Int {
        switch package.packageType {
        case .annual: return 0  // Yearly 最高优先级
        case .monthly: return 1
        case .weekly: return 2
        default: return 3
        }
    }
    
    // ✅ 从 Package 创建订阅卡片（动态价格）
    private func subscriptionPlanCardFromPackage(package: Package) -> some View {
        let price = package.storeProduct.localizedPriceString
        let period = package.packageType == .weekly ? L10n.Subscription.periodPerWeek :
                     package.packageType == .monthly ? L10n.Subscription.periodPerMonth :
                     package.packageType == .annual ? L10n.Subscription.periodPerYear : ""
        
        let isYearly = package.packageType == .annual
        let isPopular = package.packageType == .monthly
        
        return Button {
            Task {
                await subscriptionViewModel.purchasePackage(package: package)
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                                Text(packageTitle(package.packageType))
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                            
                            // ✅ Yearly 显示 "Best Value" 标签
                            if isYearly {
                                Text(L10n.Subscription.badgeBestValue)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange)
                                    .cornerRadius(4)
                            }
                            
                            if isPopular && !isYearly {
                                Text(L10n.Subscription.badgePopular)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.purple)
                                    .cornerRadius(4)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(price)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        Text(period)
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    // ✅ Yearly 套餐使用更突出的样式
                    .fill(isYearly ? Color.orange.opacity(0.2) : 
                          isPopular ? Color.purple.opacity(0.2) : Color.gray.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isYearly ? Color.orange : 
                                   isPopular ? Color.purple : Color.clear, lineWidth: 2)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(subscriptionViewModel.isPurchasing || !isSubscriptionAvailable)
        .opacity((subscriptionViewModel.isPurchasing || !isSubscriptionAvailable) ? 0.6 : 1.0)
    }
    
    private func packageTitle(_ type: PackageType) -> String {
        switch type {
        case .weekly: return L10n.Subscription.packageWeekly
        case .monthly: return L10n.Subscription.packageMonthly
        case .annual: return L10n.Subscription.packageYearly
        default: return L10n.Subscription.packageGeneric
        }
    }
    
    // ✅ Fallback 订阅计划（硬编码价格）
    private var fallbackSubscriptionPlans: some View {
        VStack(spacing: 16) {
            subscriptionPlanCard(
                title: L10n.Subscription.packageWeekly,
                price: "$4.99",
                period: L10n.Subscription.periodPerWeek,
                tier: .weekly
            )
            
            subscriptionPlanCard(
                title: L10n.Subscription.packageMonthly,
                price: "$9.99",
                period: L10n.Subscription.periodPerMonth,
                tier: .monthly,
                isPopular: true
            )
            
            subscriptionPlanCard(
                title: L10n.Subscription.packageYearly,
                price: "$79.99",
                period: L10n.Subscription.periodPerYear,
                tier: .yearly,
                isBestValue: true,
                savings: L10n.Subscription.savingsYearly
            )
        }
    }
    
    private func featureRow(_ text: String, subtitle: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(.system(size: 18))
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .font(.body)
                    .foregroundColor(.white)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.gray)
                }
            }
            Spacer()
        }
    }
    
    // ✅ 保留原有的 subscriptionPlanCard 方法（用于 fallback）
    private func subscriptionPlanCard(
        title: String,
        price: String,
        period: String,
        tier: User.SubscriptionTier,
        isPopular: Bool = false,
        isBestValue: Bool = false,
        savings: String? = nil
    ) -> some View {
        Button {
            Task {
                await subscriptionViewModel.purchase(tier: tier)
            }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(title)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                            
                            if isBestValue {
                Text(L10n.Subscription.badgeBestValue)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange)
                                    .cornerRadius(4)
                            } else if isPopular {
                Text(L10n.Subscription.badgePopular)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.purple)
                                    .cornerRadius(4)
                            }
                            
                            if let savings = savings {
                                Text(savings)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.orange)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(price)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                        Text(period)
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isBestValue ? Color.orange.opacity(0.2) :
                          isPopular ? Color.purple.opacity(0.2) : Color.gray.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isBestValue ? Color.orange :
                                   isPopular ? Color.purple : Color.clear, lineWidth: 2)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(subscriptionViewModel.isPurchasing || !isSubscriptionAvailable)
        .opacity((subscriptionViewModel.isPurchasing || !isSubscriptionAvailable) ? 0.6 : 1.0)
    }
}

// MARK: - Subscription ViewModel

@MainActor
@Observable
final class SubscriptionViewModel {
    static let unavailableMessage = "Subscription is not available in this build."

    var isPurchasing = false
    var showPurchaseSuccess = false
    var showPurchaseError = false
    var purchaseError: String?
    var showRestoreSuccess = false
    var currentOfferings: Offerings? // ✅ 添加这个属性用于动态价格
    
    func loadOfferings() async {
        guard RevenueCatService.shared.isConfigured else {
            purchaseError = Self.unavailableMessage
            return
        }
        do {
            let offerings = try await RevenueCatService.shared.loadOfferings()
            currentOfferings = offerings // ✅ 保存 offerings
        } catch {
            Logger.warning("Failed to load offerings: \(error.localizedDescription)", category: "SettingsView")
        }
    }
    
    // ✅ 新增：直接购买 Package（用于动态价格）
    func purchasePackage(package: Package) async {
        guard RevenueCatService.shared.isConfigured else {
            purchaseError = Self.unavailableMessage
            showPurchaseError = true
            return
        }
        isPurchasing = true
        defer { isPurchasing = false }
        
        do {
            try await RevenueCatService.shared.purchase(package: package)
            showPurchaseSuccess = true
        } catch {
            if let rcError = error as? RevenueCatError,
               case .userCancelled = rcError {
                return
            }
            purchaseError = error.localizedDescription
            showPurchaseError = true
        }
    }
    
    func purchase(tier: User.SubscriptionTier) async {
        guard RevenueCatService.shared.isConfigured else {
            purchaseError = Self.unavailableMessage
            showPurchaseError = true
            return
        }
        // ✅ 优先使用 ViewModel 的 currentOfferings，fallback 到 shared
        let offerings = currentOfferings ?? RevenueCatService.shared.currentOfferings
        guard let offerings = offerings,
              let currentOffering = offerings.current else {
            purchaseError = L10n.Subscription.offeringsUnavailable
            showPurchaseError = true
            return
        }
        
        // Map tier to RevenueCat package identifier (try default identifiers first)
        let preferredIdentifiers: [String]
        switch tier {
        case .weekly:
            preferredIdentifiers = ["$rc_weekly", "$weekly", "weekly"]
        case .monthly:
            preferredIdentifiers = ["$rc_monthly", "$monthly", "monthly"]
        case .yearly:
            preferredIdentifiers = ["$rc_annual", "$yearly", "annual", "yearly"]
        case .none:
            return
        }
        
        // Try to find package by preferred identifiers
        var package: Package?
        for identifier in preferredIdentifiers {
            if let found = currentOffering.availablePackages.first(where: { $0.identifier == identifier }) {
                package = found
                break
            }
        }
        
        // Fallback: try matching by package type
        if package == nil {
            switch tier {
            case .weekly:
                package = currentOffering.weekly
            case .monthly:
                package = currentOffering.monthly
            case .yearly:
                package = currentOffering.annual
            case .none:
                return
            }
        }
        
        // Final fallback: use first available package
        if package == nil {
            package = currentOffering.availablePackages.first
        }
        
        guard let selectedPackage = package else {
            purchaseError = L10n.Subscription.packageNotFound
            showPurchaseError = true
            return
        }
        
        isPurchasing = true
        defer { isPurchasing = false }
        
        do {
            try await RevenueCatService.shared.purchase(package: selectedPackage)
            showPurchaseSuccess = true
        } catch {
            if let rcError = error as? RevenueCatError,
               case .userCancelled = rcError {
                // User cancelled, don't show error
                return
            }
            purchaseError = error.localizedDescription
            showPurchaseError = true
        }
    }
    
    func restorePurchases() async {
        guard RevenueCatService.shared.isConfigured else {
            purchaseError = Self.unavailableMessage
            showPurchaseError = true
            return
        }
        do {
            try await RevenueCatService.shared.restorePurchases()
            showRestoreSuccess = true
        } catch {
            purchaseError = error.localizedDescription
            showPurchaseError = true
        }
    }
}
