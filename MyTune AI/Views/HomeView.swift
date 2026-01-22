import SwiftUI
import AVFoundation
import Combine

struct HomeView: View {
    @Environment(FirebaseService.self)
    private var firebaseService
    
    @State private var viewModel = HomeViewModel()
    @State private var showSubscriptionSheet = false
    
    // ✅ 状态驱动：判断是否显示播放结果
    private var isShowingResult: Bool {
        viewModel.currentPlayingSong != nil || viewModel.showLyraReply
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                // ✅ 原来的录音UI（标题、波形图、状态信息、按钮）
                VStack(spacing: 40) {
                    Spacer()
                    
                    // Title
                    VStack(spacing: 8) {
                        Text("I'm listening.")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                        
                        Text("Share what's on your heart, up to 60 seconds")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.gray)
                    }
                    .padding(.top, 40)
                    
                    // Waveform
                    WaveformView(
                        audioLevel: viewModel.audioLevel,
                        isActive: viewModel.isRecording
                    )
                    .frame(height: 120)
                    .padding(.horizontal, 40)
                    
                    // Timer / Status Info
                    if viewModel.isRecording {
                        VStack(spacing: 4) {
                            Text("\(Int(viewModel.timeRemaining))")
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
                            VStack(spacing: 8) {
                                Text("I've reached my limit for today")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(.white)
                                
                                Text("I'll be ready again tomorrow")
                                    .font(.system(size: 14))
                                    .foregroundColor(.gray)
                            }
                            
                        case .available:
                            VStack(spacing: 4) {
                                Text("I'm here, listening")
                                    .font(.system(size: 24, weight: .semibold))
                                    .foregroundColor(.white)
                                
                                Text("Tap when you're ready to share")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.gray)
                                
                                // 每日配额显示（不显眼）
                                if let quotaInfo = viewModel.dailyQuotaInfo {
                                    Text("\(quotaInfo.remaining) of \(quotaInfo.limit) today")
                                        .font(.system(size: 11, weight: .regular))
                                        .foregroundColor(.gray.opacity(0.6))
                                        .padding(.top, 4)
                                }
                            }
                        }
                    }
                    
                    Spacer()
                    
                    // Record Button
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
            .navigationTitle("Lyra")
            .navigationBarTitleDisplayMode(.large)
            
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
                    VStack {
                        Spacer()
                        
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
    
    private var recordButtonLabel: some View {
        ZStack {
            Circle()
                .fill(recordButtonGradient)
                .frame(width: 100, height: 100)
                .shadow(color: .purple.opacity(0.5), radius: 20)
            
            recordButtonIcon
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
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
                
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
