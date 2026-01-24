import SwiftUI
import AVFoundation
import Combine
import FirebaseFunctions

struct HomeView: View {
    @Environment(FirebaseService.self)
    private var firebaseService
    
    @Binding var selectedTab: Int  // ✅ 新增：用于程序化跳转到 Gallery
    
    @State private var viewModel = HomeViewModel()
    @State private var showSubscriptionSheet = false
    
    // ✅ 直接观察 AudioService，确保录音时长变化时 UI 会更新
    // 这样即使切换 tab 后回来，也能显示正确的录音时长
    @State private var audioService = AudioService.shared
    
    // ✅ 状态驱动：判断是否显示播放结果
    private var isShowingResult: Bool {
        viewModel.currentPlayingSong != nil || viewModel.showLyraReply
    }
    
    // ✅ 时间感知问候
    private var timeBasedGreeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<6:
            return "Late night thoughts? I'm Lyra, tell me everything."
        case 6..<12:
            return "Good morning. I'm Lyra."
        case 12..<18:
            return "Good afternoon. I'm Lyra."
        case 18..<22:
            return "Good evening. I'm Lyra."
        default:
            return "Late night? I'm here, listening."
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // ✅ 深色渐变背景（替代纯黑）
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.05, blue: 0.15),
                        Color(red: 0.1, green: 0.05, blue: 0.2)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                // ✅ 原来的录音UI（标题、波形图、状态信息、按钮）
                VStack(spacing: 40) {
                    // ✅ 添加顶部 padding，与 Settings/Gallery 导航标题位置对齐
                    // .large 导航标题高度约为 96-100 点（包括安全区域）
                    Spacer()
                        .frame(height: 96)
                    
                    // ✅ 当 limitReached 时，隐藏标题和波形图
                    if viewModel.recordAvailability != .limitReached {
                        // ✅ 时间感知问候
                        VStack(spacing: 12) {
                            Text(timeBasedGreeting)
                                .font(.system(size: 28, weight: .light))
                                .foregroundColor(.white.opacity(0.9))
                                .multilineTextAlignment(.center)
                                .lineLimit(nil)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 40)
                            
                            Text("Tell me a story, or let's write a song for someone you love.")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.gray.opacity(0.8))
                                .multilineTextAlignment(.center)
                                .lineLimit(nil)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 40)
                            
                            // ✅ 灵感提示轮播（仅在可用状态时显示）
                            if viewModel.recordAvailability == .available && !viewModel.isRecording {
                                HintCarouselView()
                                    .padding(.top, 8)
                            }
                        }
                        
                        // Waveform（仅在录音时显示）
                        if viewModel.isRecording {
                            WaveformView(
                                audioLevel: viewModel.audioLevel,
                                isActive: viewModel.isRecording
                            )
                            .frame(height: 120)
                            .padding(.horizontal, 40)
                            .padding(.top, 20)
                        }
                    }
                    
                    // Timer / Status Info
                    if viewModel.isRecording {
                        VStack(spacing: 4) {
                            // ✅ 直接使用 audioService 计算剩余时间，确保切换 tab 后仍能正确显示
                            Text("\(Int(max(0, 60.0 - audioService.recordingDuration)))")
                                .font(.system(size: 64, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .contentTransition(.numericText())
                            
                            Text("seconds remaining")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                        }
                    } else {
                        // 根據錄製可用性狀態顯示不同信息
                        switch viewModel.recordAvailability {
                        case .disabled(let reason):
                            VStack(spacing: 16) {
                                VStack(spacing: 8) {
                                    if reason.contains("subscription") {
                                        Text("You've used all your free songs")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(.white)
                                        
                                        Text("Subscribe to continue creating")
                                            .font(.system(size: 14))
                                            .foregroundColor(.gray)
                                    } else {
                                        Text("I need to know you first")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(.white)
                                        
                                        Text(reason)
                                            .font(.system(size: 14))
                                            .foregroundColor(.gray)
                                    }
                                }
                                
                                // 如果是需要订阅的情况，显示订阅按钮
                                if reason.contains("subscription") {
                                    Button {
                                        showSubscriptionSheet = true
                                    } label: {
                                        HStack {
                                            Image(systemName: "crown.fill")
                                            Text("Subscribe to Pro")
                                        }
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(maxWidth: 200)
                                        .frame(height: 50)
                                        .background(
                                            LinearGradient(
                                                colors: [.blue, .purple],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .cornerRadius(25)
                                    }
                                }
                            }
                            
                        case .loading:
                            VStack(spacing: 12) {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(1.2)
                                
                                Text("Getting ready for you...")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.gray)
                            }
                            
                        case .limitReached:
                            // ✅ 休息室界面（全屏显示）
                            LyraRestingView(selectedTab: $selectedTab)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            
                               case .available:
                                   VStack(spacing: 4) {
                                       Text("I'm here, listening")
                                           .font(.system(size: 24, weight: .semibold))
                                           .foregroundColor(.white)
                                       
                                       Text("Tap when you're ready to share")
                                           .font(.system(size: 14, weight: .medium))
                                           .foregroundColor(.gray)
                                       
                                       // ✅ 配额显示优化（更明显的格式）
                                       if let quotaInfo = viewModel.dailyQuotaInfo {
                                           Text("\(quotaInfo.remaining) of \(quotaInfo.limit) today")
                                               .font(.system(size: 13, weight: .medium))
                                               .foregroundColor(.white.opacity(0.6))
                                               .padding(.top, 6)
                                               .padding(.horizontal, 12)
                                               .padding(.vertical, 4)
                                               .background(
                                                   Capsule()
                                                       .fill(Color.white.opacity(0.1))
                                               )
                                       }
                                   }
                        }
                    }
                    
                    Spacer()
                    
                    // ✅ Record Button（limitReached 时隐藏，在 LyraRestingView 中显示按钮）
                    if viewModel.recordAvailability != .limitReached {
                        Button {
                            if viewModel.isRecording {
                                Task { await viewModel.stopRecording() }
                            } else {
                                Task { await viewModel.handleRecordTap() }
                            }
                        } label: {
                            recordButtonLabel
                        }
                        .disabled(shouldDisableRecordButton)
                        .opacity(recordButtonOpacity)
                        .scaleEffect(viewModel.isRecording ? 1.1 : 1.0)
                        .animation(.spring(response: 0.3), value: viewModel.isRecording)
                        .animation(.spring(response: 0.3), value: viewModel.recordAvailability)
                        .onChange(of: viewModel.isRecording) { _ in
                            startBreathingAnimation()
                        }
                        .onChange(of: viewModel.recordAvailability) { _ in
                            startBreathingAnimation()
                        }
                        // ✅ 使用 offset 上移 Orb，不影响其他布局
                        .offset(y: -40)
                        // ✅ 添加底部 padding，让 Orb 离 Tab Bar 更远
                        .padding(.bottom, 100)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
                // ✅ 状态驱动可见性：播放器显示时，录音UI完全隐藏
                .opacity(isShowingResult ? 0 : 1)
                // ✅ 背景模糊：增加深度感
                .blur(radius: isShowingResult ? 20 : 0)
                // ✅ 转场动画优化：平滑过渡
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: isShowingResult)
            }
            // ✅ Listen 页面不显示导航标题
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                // ✅ 隐藏导航标题
                ToolbarItem(placement: .principal) {
                    EmptyView()
                }
            }
            
            // Subscription Sheet
            .sheet(isPresented: $showSubscriptionSheet) {
                SubscriptionSheet(
                    subscriptionTier: firebaseService.currentUser?.subscriptionTier ?? .none
                )
            }
            
            // State-based overlays
            .overlay {
                // ✅ 上传中
                if case .uploading = viewModel.state {
                    uploadingOverlay
                }
                
                // ✅ 创作中（新增：全屏创作空间）
                if case .processing = viewModel.state {
                    ComposingView()
                        .transition(.opacity)
                        .zIndex(1000)  // 确保在最上层
                }
            }
            
            // ✅ 播放器 overlay（浮在内容上方，不占用布局空间）
            .overlay(alignment: .center) {
                if isShowingResult {
                    // ✅ 移除顶部的 Spacer，让播放器稍微靠下，更符合视觉习惯
                    VStack {
                        // ✅ 固定顶部间距，而不是占满空间
                        Spacer()
                            .frame(height: 60)
                        
                        // Lyra 共情回复转场（在播放器之前显示）
                        if viewModel.showLyraReply {
                            LyraReplyView(
                                empatheticReply: viewModel.lyraReplyText,
                                onTransitionComplete: {
                                    viewModel.handleLyraReplyTransitionComplete()
                                }
                            )
                            .transition(.opacity.combined(with: .scale))
                            .padding(.horizontal, 24)
                        }
                        
                        // 播放界面（当歌曲生成完成时显示）- 全屏覆盖
                        if let playingSong = viewModel.currentPlayingSong, !viewModel.showLyraReply {
                            PlayerView(
                                song: playingSong,
                                onClose: {
                                    viewModel.stopPlayback()
                                }
                            )
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .ignoresSafeArea()  // ✅ 全屏覆盖
                        }
                        
                        Spacer()
                    }
                    // ✅ 转场动画优化：平滑出现
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: isShowingResult)
                }
            }
            
            // Error alert (using mutable state, not constant)
            .alert("Something went wrong", isPresented: $viewModel.showError) {
                Button("OK") {
                    viewModel.reset()
                }
            } message: {
                Text(viewModel.errorMessage)
            }
            
            // Success alert (using mutable state, not constant)
            .alert("I've received your words", isPresented: $viewModel.showSuccess) {
                Button("OK") {
                    viewModel.reset()
                }
            } message: {
                Text("I'm working on your song now. It'll be ready soon.")
            }
            
            // Permission denied alert (符合 Apple HIG 最佳實踐)
            .alert("I need to hear you", isPresented: $viewModel.showPermissionDeniedAlert) {
                Button("Cancel", role: .cancel) {
                    viewModel.reset()
                }
                Button("Open Settings") {
                    viewModel.openSettings()
                }
            } message: {
                Text("Please allow me to access your microphone in Settings so I can listen to you.")
            }
            // ✅ 监听推送通知点击
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenSongFromNotification"))) { notification in
                if let userInfo = notification.userInfo,
                   let songId = userInfo["songId"] as? String {
                    viewModel.handleNotificationSongId(songId)
                }
            }
            // ✅ 当 HomeView 显示时，检查并重置每日配额（如果日期已变化）
            .onAppear {
                Task {
                    await checkAndResetDailyQuota()
                }
            }
        }
    }
    
    // MARK: - Daily Quota Reset Check
    
    /// 检查并重置每日配额（如果日期已变化）
    private func checkAndResetDailyQuota() async {
        guard firebaseService.isAuthenticated else { return }
        
        do {
            let functions = Functions.functions()
            let checkFunction = functions.httpsCallable("checkAndResetDailyQuota")
            
            let result = try await checkFunction.call()
            
            if let data = result.data as? [String: Any],
               let success = data["success"] as? Bool,
               success {
                if let reset = data["reset"] as? Bool, reset {
                    Logger.info("Daily quota reset: \(data["message"] as? String ?? "success")", category: "HomeView")
                    // 重置后刷新用户数据
                    await firebaseService.refreshUserData()
                } else {
                    Logger.debug("Daily quota check: \(data["message"] as? String ?? "no reset needed")", category: "HomeView")
                }
            }
        } catch {
            Logger.warning("Failed to check/reset daily quota: \(error.localizedDescription)", category: "HomeView")
            // 不显示错误给用户，静默失败
        }
    }
    
    private var uploadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
            
            VStack(spacing: 16) {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.5)
                
                Text("I'm receiving your words...")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
            }
            .padding(32)
            .background(.ultraThinMaterial)
            .cornerRadius(16)
        }
    }
    
    // MARK: - Record Button
    
    @State private var orbScale: CGFloat = 1.0
    @State private var orbRotation: Double = 0
    
    private var recordButtonLabel: some View {
        ZStack {
            // ✅ 外圈光晕（呼吸效果）
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.purple.opacity(0.3), .pink.opacity(0.1)],
                        center: .center,
                        startRadius: 30,
                        endRadius: 80
                    )
                )
                .frame(width: 160, height: 160)
                .blur(radius: 15)
                .scaleEffect(orbScale)
            
            // ✅ 主按钮（呼吸的 Orb）
            Circle()
                .fill(recordButtonGradient)
                .frame(width: 100, height: 100)
                .shadow(color: .purple.opacity(0.5), radius: 20)
                .scaleEffect(orbScale)
                .rotationEffect(.degrees(orbRotation))
            
            recordButtonIcon
        }
        .onAppear {
            startBreathingAnimation()
        }
    }
    
    private func startBreathingAnimation() {
        // ✅ 呼吸动画（仅在非录音且可用时）
        if !viewModel.isRecording && viewModel.recordAvailability == .available {
            withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                orbScale = 1.15
            }
            withAnimation(.linear(duration: 15).repeatForever(autoreverses: false)) {
                orbRotation = 360
            }
        } else {
            orbScale = 1.0
            orbRotation = 0
        }
    }
    
    private var recordButtonGradient: LinearGradient {
        LinearGradient(
            colors: viewModel.isRecording
                ? [.red, .orange]
                : [.purple, .pink],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    @ViewBuilder
    private var recordButtonIcon: some View {
        if viewModel.isRecording {
            Image(systemName: "stop.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundColor(.white)
        } else {
            switch viewModel.recordAvailability {
            case .disabled:
                Image(systemName: "lock.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                
            case .loading:
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.2)
                
            case .limitReached:
                // ✅ 移除 X 图标，在 LyraRestingView 中显示 Orb
                EmptyView()
                
            case .available:
                Image(systemName: "mic.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(.white)
            }
        }
    }
    
    // MARK: - Button State Helpers
    
    /// 是否應該禁用錄製按鈕
    private var shouldDisableRecordButton: Bool {
        // 如果正在播放，禁用录音按钮
        if viewModel.isPlaying || viewModel.currentPlayingSong != nil {
            return true
        }
        
        // 只有在 disabled 狀態或 limitReached 時禁用（loading 和 available 時可點）
        switch viewModel.recordAvailability {
        case .disabled, .limitReached:
            return !viewModel.isRecording  // 錄製中時不禁用
        case .loading, .available:
            return false  // 可點擊
        }
    }
    
    /// 錄製按鈕的透明度
    private var recordButtonOpacity: Double {
        // 如果正在播放，降低透明度
        if viewModel.isPlaying || viewModel.currentPlayingSong != nil {
            return 0.3
        }
        
        switch viewModel.recordAvailability {
        case .disabled, .limitReached:
            return viewModel.isRecording ? 1.0 : 0.5
        case .loading, .available:
            return 1.0
        }
    }
}
