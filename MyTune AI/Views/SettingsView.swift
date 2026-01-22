import SwiftUI
import RevenueCat
import UserNotifications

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
        NavigationStack {
            ZStack {
                // ✅ 背景放在 ZStack 外層
                Color.black.ignoresSafeArea()
                
                List {
                    // MARK: - Account Section
                    Section {
                        // Sign In Method - 可點擊
                        Button {
                            activeSheet = .signIn
                        } label: {
                            clickableRow(
                                "Sign In Method",
                                firebaseService.signInMethod.displayName
                            )
                        }
                        .buttonStyle(.plain)
                        
                        if let user = firebaseService.currentUser {
                            // Subscription - 可點擊
                            Button {
                                activeSheet = .subscription
                            } label: {
                                clickableRow(
                                    "Subscription",
                                    user.subscriptionTier == .none
                                        ? "Free"
                                        : user.subscriptionTier.rawValue.capitalized
                                )
                            }
                            .buttonStyle(.plain)
                            
                            // 根据新配额系统，不显示具体次数
                            // 只显示订阅状态
                        }
                    } header: {
                        Text("Account")
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Notifications Section
                    Section {
                        NotificationPermissionRow()
                    } header: {
                        Text("Notifications")
                    } footer: {
                        Text("Allow notifications so Lyra can whisper when your song is ready.")
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Legal Section
                    Section {
                        Button {
                            activeSheet = .privacyPolicy
                        } label: {
                            HStack {
                                Text("Privacy Policy")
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
                                Text("Terms of Service")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.gray.opacity(0.5))
                            }
                        }
                        .buttonStyle(.plain)
                    } header: {
                        Text("Legal")
                    } footer: {
                        Text("Review our privacy policy and terms of service.")
                    }
                    .listRowBackground(Color.gray.opacity(0.12))
                    
                    // MARK: - Danger Zone
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            centerRow(
                                isLoading: isDeleting,
                                title: "Delete Account"
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isDeleting)
                    } header: {
                        Text("Danger Zone")
                    } footer: {
                        if firebaseService.isAnonymousUser {
                            Text("Guest accounts are temporary. Deleting will permanently remove this session and all data.")
                        } else {
                            Text("This action permanently deletes your account and all associated data. This cannot be undone.")
                        }
                    }
                    .listRowBackground(Color.red.opacity(0.25))
                }
                .scrollContentBackground(.hidden)
                .foregroundColor(.white)
            }
            .navigationTitle("Settings")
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
                    Text("Usage information is managed automatically.")
                        .padding()
                case .privacyPolicy:
                    PrivacyPolicyView()
                case .termsOfService:
                    SupportTermsView()
                }
            }
            
            // MARK: - Delete Alert
            .alert("Delete Account", isPresented: $showDeleteConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    Task { await deleteAccount() }
                }
            } message: {
                if firebaseService.isAnonymousUser {
                    Text("This will permanently delete your guest account and all data. This cannot be undone.")
                } else {
                    Text("This action permanently deletes your account and all associated data. This cannot be undone.")
                }
            }
            
            // MARK: - Success Alert
            .alert("Success", isPresented: $showSuccess) {
                Button("OK") {
                    successMessage = nil
                }
            } message: {
                if let message = successMessage {
                    Text(message)
                }
            }
            
            // MARK: - Error Alert
            .alert("Error", isPresented: $showError) {
                Button("OK") {
                    errorMessage = nil
                }
            } message: {
                if let error = errorMessage {
                    Text(error)
                } else {
                    Text("Unknown error")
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
            successMessage = "Your account has been deleted."
            showSuccess = true
        } catch let error as AccountDeletionError {
            if case .notFound = error {
                successMessage = "Your account has been deleted."
                showSuccess = true
                return
            }
            errorMessage = "Failed to delete account. Please try again."
            showError = true
        } catch {
            errorMessage = "Failed to delete account. Please try again."
            showError = true
            print("Account deletion error: \(error)")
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
                        
                        Text(isAnonymous ? "Guest Account" : "Signed In")
                            .font(.title2)
                            .fontWeight(.semibold)
                            .foregroundColor(.white)
                        
                        Text("Sign In Method: \(signInMethod.displayName)")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                    .padding(.top, 40)
                    
                    if isAnonymous {
                        // Guest Account Info
                        VStack(alignment: .leading, spacing: 16) {
                            Text("About Guest Accounts")
                                .font(.headline)
                                .foregroundColor(.white)
                            
                            VStack(alignment: .leading, spacing: 12) {
                                infoRow("Your creations are stored locally")
                                infoRow("Guest accounts are temporary")
                                infoRow("Data may be lost if you delete the app")
                            }
                        }
                        .padding()
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(12)
                        
                        // Upgrade CTA
                        VStack(spacing: 12) {
                            Text("Sign in with Apple to securely save your creations")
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
                                    Text("Continue with Apple")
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
                            Text("Your account is securely signed in with \(signInMethod.displayName).")
                                .font(.body)
                                .foregroundColor(.gray)
                            
                            Text("Your creations are synced and saved to your account.")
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
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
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
    @State private var isSigningIn = false
    @State private var signInError: String?
    
    // 检查是否需要登录（匿名用户需要登录）
    private var needsLogin: Bool {
        firebaseService.isAnonymousUser || !firebaseService.isAuthenticated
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
                            
                            Text(subscriptionTier == .none ? "Free Plan" : "Pro Plan")
                                .font(.title2)
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                        }
                        .padding(.top, 20)
                        
                        // Features
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Lyra Pro Benefits")
                                .font(.headline)
                                .foregroundColor(.white)
                            
                            VStack(alignment: .leading, spacing: 12) {
                                featureRow("5 songs per day", subtitle: "All subscription plans")
                                featureRow("High-quality AI music generation")
                                featureRow("Priority processing")
                                featureRow("All advanced features")
                            }
                        }
                        .padding()
                        .background(Color.gray.opacity(0.15))
                        .cornerRadius(12)
                        
                        // 如果未登录，显示登录提示；已登录则显示订阅选项
                        if needsLogin {
                            signInRequiredView
                        } else {
                            // 已登录，显示订阅选项
                            subscriptionPlansView
                        }
                        
                        Spacer(minLength: 20)
                    }
                    .padding(.horizontal, 24)
                }
            }
            .navigationTitle("Subscription")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .alert("Purchase Successful", isPresented: $subscriptionViewModel.showPurchaseSuccess) {
                Button("OK") {
                    dismiss()
                }
            } message: {
                Text("Your subscription is now active. Enjoy unlimited creations!")
            }
            .alert("Purchase Failed", isPresented: $subscriptionViewModel.showPurchaseError) {
                Button("OK") { }
            } message: {
                Text(subscriptionViewModel.purchaseError ?? "Please try again.")
            }
            .alert("Restore Successful", isPresented: $subscriptionViewModel.showRestoreSuccess) {
                Button("OK") {
                    dismiss()
                }
            } message: {
                Text("Your purchases have been restored.")
            }
            .alert("Sign In Failed", isPresented: .constant(signInError != nil)) {
                Button("OK") {
                    signInError = nil
                }
            } message: {
                if let error = signInError {
                    Text(error)
                }
            }
        }
        .presentationDetents([.large])
        .task {
            if !needsLogin {
                await subscriptionViewModel.loadOfferings()
            }
        }
    }
    
    // MARK: - Sign In Required View
    
    private var signInRequiredView: some View {
        VStack(spacing: 20) {
            // 登录提示信息
            VStack(spacing: 16) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 48))
                    .foregroundColor(.blue)
                
                Text("Sign In to Subscribe")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .foregroundColor(.white)
                
                VStack(alignment: .leading, spacing: 12) {
                    benefitRow("Your subscription will be saved to your account")
                    benefitRow("Access your songs across all devices")
                    benefitRow("Secure subscription management")
                }
                .padding(.horizontal)
            }
            .padding()
            .background(Color.gray.opacity(0.15))
            .cornerRadius(12)
            
            // 登录按钮
            VStack(spacing: 12) {
                // Apple Sign In
                Button {
                    Task {
                        await signInWithApple()
                    }
                } label: {
                    HStack {
                        Image(systemName: "apple.logo")
                        Text("Continue with Apple")
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(12)
                }
                .disabled(isSigningIn)
                
                // Google Sign In
                Button {
                    Task {
                        await signInWithGoogle()
                    }
                } label: {
                    HStack {
                        Image(systemName: "globe")
                        Text("Continue with Google")
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(12)
                }
                .disabled(isSigningIn)
                
                if isSigningIn {
                    ProgressView()
                        .tint(.white)
                }
            }
        }
    }
    
    // MARK: - Subscription Plans View
    
    private var subscriptionPlansView: some View {
        VStack(spacing: 16) {
            // Subscription Plans
            if subscriptionTier == .none {
                VStack(spacing: 16) {
                    // Weekly Plan
                    subscriptionPlanCard(
                        title: "Weekly",
                        price: "$4.99",
                        period: "per week",
                        credits: nil,
                        isPopular: false,
                        tier: .weekly
                    )
                    
                    // Monthly Plan
                    subscriptionPlanCard(
                        title: "Monthly",
                        price: "$9.99",
                        period: "per month",
                        credits: nil,
                        isPopular: true,
                        tier: .monthly
                    )
                    
                    // Yearly Plan (Best Value)
                    subscriptionPlanCard(
                        title: "Yearly",
                        price: "$79.99",
                        period: "per year",
                        credits: nil,
                        isPopular: false,
                        tier: .yearly,
                        savings: "Save $40/year"
                    )
                }
            } else {
                // Already subscribed
                VStack(spacing: 12) {
                    Text("You're subscribed to \(subscriptionTier.rawValue.capitalized) Plan")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .background(Color.green.opacity(0.1))
                .cornerRadius(12)
            }
            
            // Restore Purchases
            Button {
                Task {
                    await subscriptionViewModel.restorePurchases()
                }
            } label: {
                Text("Restore Purchases")
                    .font(.system(size: 15))
                    .foregroundColor(.gray)
            }
        }
    }
    
    // MARK: - Sign In Actions
    
    private func signInWithApple() async {
        isSigningIn = true
        signInError = nil
        
        do {
            try await firebaseService.signInWithApple()
            // 等待用户数据加载完成
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5秒
            
            // 登录成功后，等待用户数据加载完成
            // 注意：FirebaseService 的 @Observable 会自动触发界面更新
            await firebaseService.refreshUserData()
            
            // 加载订阅选项
            await subscriptionViewModel.loadOfferings()
            // 同步 RevenueCat 用户 ID
            await RevenueCatService.shared.syncAppUserID()
        } catch {
            signInError = "Failed to sign in with Apple. Please try again."
            print("Apple Sign In Error: \(error)")
        }
        
        isSigningIn = false
    }
    
    private func signInWithGoogle() async {
        isSigningIn = true
        signInError = nil
        
        do {
            try await firebaseService.signInWithGoogle()
            // 等待用户数据加载完成
            try? await Task.sleep(nanoseconds: 500_000_000) // 0.5秒
            
            // 登录成功后，等待用户数据加载完成
            // 注意：FirebaseService 的 @Observable 会自动触发界面更新
            await firebaseService.refreshUserData()
            
            // 加载订阅选项
            await subscriptionViewModel.loadOfferings()
            // 同步 RevenueCat 用户 ID
            await RevenueCatService.shared.syncAppUserID()
        } catch {
            signInError = "Failed to sign in with Google. Please try again."
            print("Google Sign In Error: \(error)")
        }
        
        isSigningIn = false
    }
    
    private func benefitRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
                .font(.system(size: 16))
            Text(text)
                .font(.subheadline)
                .foregroundColor(.gray)
            Spacer()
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
    
    private func subscriptionPlanCard(
        title: String,
        price: String,
        period: String,
        credits: String?,
        isPopular: Bool,
        tier: User.SubscriptionTier,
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
                            
                            if isPopular {
                                Text("POPULAR")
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
                        
                        if let credits = credits {
                            Text(credits)
                                .font(.system(size: 14))
                                .foregroundColor(.gray)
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
                    .fill(isPopular ? Color.purple.opacity(0.2) : Color.gray.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isPopular ? Color.purple : Color.clear, lineWidth: 2)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(subscriptionViewModel.isPurchasing)
        .opacity(subscriptionViewModel.isPurchasing ? 0.6 : 1.0)
    }
}

// MARK: - Subscription ViewModel

@MainActor
@Observable
final class SubscriptionViewModel {
    var isPurchasing = false
    var showPurchaseSuccess = false
    var showPurchaseError = false
    var purchaseError: String?
    var showRestoreSuccess = false
    
    func loadOfferings() async {
        do {
            try await RevenueCatService.shared.loadOfferings()
        } catch {
            print("⚠️ Failed to load offerings: \(error)")
        }
    }
    
    func purchase(tier: User.SubscriptionTier) async {
        guard let offerings = RevenueCatService.shared.currentOfferings,
              let currentOffering = offerings.current else {
            purchaseError = "Subscription offerings not available. Please try again."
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
            purchaseError = "Subscription package not found. Please try again."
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
        do {
            try await RevenueCatService.shared.restorePurchases()
            showRestoreSuccess = true
        } catch {
            purchaseError = error.localizedDescription
            showPurchaseError = true
        }
    }
}

// MARK: - Notification Permission Row

struct NotificationPermissionRow: View {
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var isRequesting = false
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Push Notifications")
                    .foregroundColor(.white)
                
                Text(statusText)
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            if isRequesting {
                ProgressView()
                    .tint(.white)
            } else {
                Button {
                    requestNotificationPermission()
                } label: {
                    Text(buttonText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            notificationStatus == .authorized
                                ? Color.gray.opacity(0.3)
                                : Color.blue
                        )
                        .cornerRadius(8)
                }
                .disabled(notificationStatus == .authorized)
            }
        }
        .onAppear {
            checkNotificationStatus()
        }
    }
    
    private var statusText: String {
        switch notificationStatus {
        case .authorized:
            return "Enabled"
        case .denied:
            return "Disabled - Open Settings to enable"
        case .notDetermined:
            return "Not set - Tap to enable"
        case .provisional:
            return "Provisional"
        case .ephemeral:
            return "Ephemeral"
        @unknown default:
            return "Unknown"
        }
    }
    
    private var buttonText: String {
        switch notificationStatus {
        case .authorized:
            return "Enabled"
        case .denied:
            return "Open Settings"
        default:
            return "Enable"
        }
    }
    
    private func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationStatus = settings.authorizationStatus
            }
        }
    }
    
    private func requestNotificationPermission() {
        isRequesting = true
        
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            DispatchQueue.main.async {
                self.isRequesting = false
                
                if granted {
                    // 注册远程通知
                    UIApplication.shared.registerForRemoteNotifications()
                    print("✅ 通知权限已授予")
                } else {
                    print("⚠️ 通知权限被拒绝: \(error?.localizedDescription ?? "unknown")")
                }
                
                // 更新状态
                self.checkNotificationStatus()
            }
        }
    }
}

