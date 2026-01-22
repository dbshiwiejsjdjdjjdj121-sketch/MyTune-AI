import Foundation
import SwiftUI
import FirebaseAuth
import FirebaseStorage
import FirebaseFunctions
import FirebaseFirestore

// MARK: - Home View State

enum HomeViewState {
    case idle
    case checkingPermission
    case ready
    case recording
    case processing
    case uploading
    case success
    case error(String)
}

// MARK: - Record Availability

enum RecordAvailability: Equatable {
    case disabled(reason: String)   // 不可點（未登錄）
    case loading                     // 可點，但顯示 loading（數據加載中）
    case available                   // 可錄製
    case limitReached                // 達到上限
}

// MARK: - Home View Model

@MainActor
@Observable
final class HomeViewModel {
    // Dependencies
    private let audioService = AudioService.shared
    private let firebaseService = FirebaseService.shared
    private let permissionManager = PermissionManager.shared
    private let audioPlayerService = AudioPlayerService.shared
    
    // State
    private(set) var state: HomeViewState = .idle
    private(set) var recordingDuration: TimeInterval = 0
    private(set) var audioLevel: Float = 0.0
    
    // Alert states (mutable, not constant)
    var showError = false
    var errorMessage: String = ""
    var showSuccess = false
    var showPermissionDeniedAlert = false
    
    // MARK: - Player State
    var currentPlayingSong: Song?
    var showLyraReply = false
    var lyraReplyText: String = ""
    
    // 移除试用期相关状态（已不再使用）
    
    // Observation task
    private var observationTask: Task<Void, Never>?
    
    // Song status listener
    private var songStatusListener: ListenerRegistration?
    
    // MARK: - Player State Computed Properties
    
    /// 是否正在播放
    var isPlaying: Bool {
        audioPlayerService.isPlaying && currentPlayingSong != nil
    }
    
    // Computed properties
    var isRecording: Bool {
        if case .recording = state {
            return true
        }
        return false
    }
    
    /// 錄製可用性狀態（基於新配額系統）
    var recordAvailability: RecordAvailability {
        // 1. 必須已認證
        guard firebaseService.isAuthenticated else {
            return .disabled(reason: "I need to know you first")
        }
        
        // 2. 如果 currentUser 為 nil，可能是 Firestore 還在加載
        // 但 Auth 已成功，允許嘗試錄製（會在錄製時創建用戶文檔）
        guard let user = firebaseService.currentUser else {
            return .available  // 允許嘗試，實際檢查在後端
        }
        
        // 3. 檢查配額狀態（訂閱用戶或免費配額未用完的用戶都可以使用）
        let isSubscribed = user.isPro && user.subscriptionTier != .none
        
        if isSubscribed {
            // 訂閱用戶：檢查每日配額
            let used = user.dailyQuotaUsed + user.dailyQuotaReserved
            let limit = user.dailyQuotaLimit
            if used >= limit {
                return .limitReached
            }
            return .available
        } else {
            // 未訂閱用戶：檢查免費配額
            let used = user.freeQuotaUsed
            let limit = user.freeQuotaLimit
            if used >= limit {
                return .disabled(reason: "I need your subscription to continue")
            }
            return .available
        }
    }
    
    /// 保留 canRecord 用於向後兼容（但使用新的狀態模型）
    var canRecord: Bool {
        switch recordAvailability {
        case .available:
            return true
        case .disabled, .loading, .limitReached:
            return false
        }
    }
    
    var timeRemaining: TimeInterval {
        max(0, 60.0 - recordingDuration)
    }
    
    /// 获取配额信息（用于UI显示）- 支持订阅用户的每日配额和未订阅用户的免费配额
    var dailyQuotaInfo: (used: Int, limit: Int, remaining: Int)? {
        guard let user = firebaseService.currentUser else {
            return nil
        }
        
        let isSubscribed = user.isPro && user.subscriptionTier != .none
        
        if isSubscribed {
            // 订阅用户：显示每日配额
            let used = user.dailyQuotaUsed + user.dailyQuotaReserved
            let limit = user.dailyQuotaLimit
            let remaining = max(0, limit - used)
            return (used: used, limit: limit, remaining: remaining)
        } else {
            // 未订阅用户：显示免费配额
            let used = user.freeQuotaUsed
            let limit = user.freeQuotaLimit
            let remaining = max(0, limit - used)
            return (used: used, limit: limit, remaining: remaining)
        }
    }
    
    // MARK: - Initialization
    
    init() {
        // Observation task will be started when recording begins
    }
    
    // MARK: - State Observation
    
    private func observeAudioService() async {
        // Update duration and level from audio service
        while !Task.isCancelled {
            if isRecording {
                recordingDuration = audioService.recordingDuration
                audioLevel = audioService.audioLevel
                
                // Auto-stop at 60 seconds (ViewModel controls the flow)
                if recordingDuration >= 60.0 {
                    await stopRecording()
                    break
                }
            }
            try? await Task.sleep(nanoseconds: 50_000_000) // 0.05 seconds
        }
    }
    
    // MARK: - Recording
    
    /// 處理錄製按鈕點擊（權限流程的入口）
    func handleRecordTap() async {
        // 1. 業務校驗
        switch recordAvailability {
        case .disabled(let reason):
            errorMessage = reason
            showError = true
            return
            
        case .limitReached:
            errorMessage = "I've reached my limit for today. I'll be ready again tomorrow."
            showError = true
            return
            
        case .loading:
            // 數據加載中，給輕反饋但不報錯
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            // 繼續執行，允許嘗試錄製
            
        case .available:
            break
        }
        
        // 2. 權限判斷（先判斷狀態，再決定動作）
        switch permissionManager.microphoneStatus() {
        case .notDetermined:
            // 首次請求權限
            let granted = await permissionManager.requestMicrophone()
            if granted {
                await startRecording()
            }
            // ❗這裡不彈 alert，給用戶心理緩衝（符合 Apple HIG）
            
        case .granted:
            // 已有權限，直接開始錄製
            await startRecording()
            
        case .denied:
            // 權限被拒絕，顯示可以打開設置的 Alert
            showPermissionDeniedAlert = true
        }
    }
    
    /// 開始錄製（權限已確認）
    private func startRecording() async {
        state = .checkingPermission
        
        // Start recording (pure async/await, no completion handler)
        do {
            try await audioService.startRecording()
            
            state = .recording
            
            // Start observation task for duration/level updates and auto-stop
            observationTask?.cancel()
            observationTask = Task {
                await observeAudioService()
            }
            
            // Haptic feedback
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            
        } catch {
            state = .error(error.localizedDescription)
            errorMessage = error.localizedDescription
            showError = true
        }
    }
    
    /// 打開系統設置頁面
    func openSettings() {
        permissionManager.openSettings()
    }
    
    func stopRecording() async {
        guard isRecording else { return }
        
        // Cancel observation task
        observationTask?.cancel()
        observationTask = nil
        
        do {
            let audioURL = try await audioService.stopRecording()
            state = .processing
            
            // Haptic feedback
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            // Upload to Firebase Storage
            await uploadAndGenerate(audioURL: audioURL)
        } catch {
            state = .error(error.localizedDescription)
            errorMessage = error.localizedDescription
            showError = true
        }
    }
    
    // MARK: - Upload & Generate
    
    private func uploadAndGenerate(audioURL: URL) async {
        guard let uid = firebaseService.currentUID else {
            print("❌ uploadAndGenerate: No UID found")
            errorMessage = "I need to know you first. Please sign in."
            showError = true
            reset()
            return
        }
        
        print("🎤 uploadAndGenerate: Starting upload for UID: \(uid)")
        state = .uploading
        
        do {
            // 1. 上传到 Storage
            print("📤 Step 1: Uploading audio to Storage...")
            let storageRef = firebaseService.storage.reference()
            let fileUUID = UUID().uuidString
            
            // ✅ 从实际音频文件获取扩展名（AudioService 现在录制的是 .wav）
            let fileExtension = audioURL.pathExtension.isEmpty ? "wav" : audioURL.pathExtension
            let uploadsRef = storageRef.child("uploads/\(uid)/\(fileUUID).\(fileExtension)")
            print("📁 Storage path: uploads/\(uid)/\(fileUUID).\(fileExtension)")
            
            let metadata = StorageMetadata()
            // ✅ 根据文件扩展名设置正确的 Content-Type
            metadata.contentType = fileExtension == "wav" ? "audio/wav" : "audio/m4a"
            
            let audioData = try Data(contentsOf: audioURL)
            print("📦 Audio file size: \(audioData.count) bytes")
            _ = try await uploadsRef.putDataAsync(audioData, metadata: metadata)
            print("✅ Step 1: Audio uploaded successfully")
            
            let downloadURL = try await uploadsRef.downloadURL()
            print("🔗 Download URL: \(downloadURL.absoluteString)")
            
            // 2. 调用 Cloud Function 生成歌曲（异步，快速返回）
            print("☁️ Step 2: Calling generateSong Cloud Function...")
            let functions = Functions.functions()
            let generateSongFunction = functions.httpsCallable("generateSong")
            
            let result = try await generateSongFunction.call([
                "audioUrl": downloadURL.absoluteString
            ])
            
            print("✅ generateSong Cloud Function called successfully")
            print("📦 Response data: \(result.data ?? "nil")")
            
            // 3. 获取 songId 并监听状态变化
            guard let data = result.data as? [String: Any],
                  let songId = data["songId"] as? String else {
                print("❌ Failed to extract songId from response")
                print("📄 Response data type: \(type(of: result.data))")
                print("📄 Response data: \(result.data ?? "nil")")
                throw NSError(
                    domain: "HomeViewModel",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to get song ID"]
                )
            }
            
            print("🎵 Song ID received: \(songId)")
            
            // 4. 检查是否需要 Optimistic 更新
            if let consumedQuota = data["consumedQuota"] as? Bool,
               consumedQuota {
                print("💳 Quota consumed: true")
                // 只有真正扣了配额才更新
                firebaseService.optimisticConsumeQuota()
            } else {
                print("🆓 Quota consumed: false (trial mode or no quota)")
            }
            
            // 5. 监听 Song 状态变化（processing → completed/failed）
            print("👂 Step 3: Starting to observe song status...")
            observeSongStatus(songId: songId)
            
            // 6. 后台同步真实数据（不阻塞 UI）
            Task.detached { [weak self] in
                await self?.firebaseService.refreshUserData()
            }
            
            // 7. 清理本地文件
            try? FileManager.default.removeItem(at: audioURL)
            print("🗑️ Local audio file cleaned up")
            
            // 8. 更新状态为 processing（等待生成完成）
            print("⏳ Step 4: Setting state to .processing, waiting for completion...")
            state = .processing
            
        } catch let error as NSError {
            // 错误处理
            if error.domain == "FIRFunctionsErrorDomain" {
                let code = FunctionsErrorCode(rawValue: error.code) ?? .unknown
                
                    switch code {
                case .resourceExhausted:
                    // 检查是否是每日配额或免费配额超限
                    let errorDescription = error.localizedDescription.lowercased()
                    if errorDescription.contains("daily") {
                        errorMessage = "I've reached my limit for today. I'll be ready again tomorrow."
                    } else if errorDescription.contains("free") || errorDescription.contains("all your free") {
                        errorMessage = "You've used all your free songs. Please subscribe to continue."
                    } else {
                        errorMessage = "I've reached my limit. Let me rest a moment."
                    }
                case .permissionDenied:
                    errorMessage = "I need your subscription to continue. Please upgrade to Pro."
                default:
                    errorMessage = "Something went wrong. Let me try again in a moment."
                }
            } else {
                errorMessage = "Something went wrong. Let me try again in a moment."
            }
            
            showError = true
            reset()
            print("Generate error: \(error)")
        }
    }
    
    // MARK: - Song Status Observer
    
    /// 监听 Song 状态变化
    private func observeSongStatus(songId: String) {
        // 先移除之前的监听器
        songStatusListener?.remove()
        
        let db = Firestore.firestore()
        let songRef = db.collection("songs").document(songId)
        
        print("🔍 observeSongStatus: Setting up listener for songId: \(songId)")
        print("📂 Firestore path: songs/\(songId)")
        
        songStatusListener = songRef.addSnapshotListener { [weak self] snapshot, error in
            guard let self = self else {
                print("⚠️ observeSongStatus: self is nil, listener callback ignored")
                return
            }
            
            if let error = error {
                print("❌ Error observing song status: \(error.localizedDescription)")
                print("🔍 Error details: \(error)")
                // 显示错误提示
                Task { @MainActor in
                    self.state = .error("I'm having trouble connecting. Could you check your internet for me?")
                    self.errorMessage = "I'm having trouble connecting. Could you check your internet for me?"
                    self.showError = true
                }
                return
            }
            
            // 增强调试：打印 snapshot 状态
            if snapshot == nil {
                print("⚠️ observeSongStatus: Song document does not exist yet: \(songId)")
                print("💡 This might be normal if the document hasn't been created yet")
                // 文档可能还没创建，继续等待
                return
            }
            
            guard let data = snapshot?.data() else {
                print("⚠️ observeSongStatus: Song document exists but has no data: \(songId)")
                print("📄 Snapshot exists: \(snapshot != nil), has metadata: \(snapshot?.metadata != nil)")
                return
            }
            
            guard let status = data["status"] as? String else {
                print("⚠️ observeSongStatus: Song document exists but has no status field: \(songId)")
                print("📄 Document data keys: \(Array(data.keys))")
                print("📄 Full document data: \(data)")
                return
            }
            
            print("✅ observeSongStatus: Song status update received - \(songId) -> \(status)")
            
            switch status {
            case "completed":
                print("🎉 Song generation completed: \(songId)")
                if let filePath = data["generatedAudioUrl"] as? String {
                    print("🎵 Generated audio path: \(filePath)")
                }
                
                // ⭐ 获取完整的 Song 对象并准备播放
                Task {
                    do {
                        // 重新获取完整的 Song 对象
                        let songRef = self.firebaseService.db.collection("songs").document(songId)
                        let snapshot = try await songRef.getDocument()
                        if let song = try? snapshot.data(as: Song.self) {
                            await MainActor.run {
                                // 设置当前播放歌曲
                                self.currentPlayingSong = song
                                
                                // 显示 Lyra 的共情回复（如果有）
                                if let reply = song.empatheticReply, !reply.isEmpty {
                                    self.lyraReplyText = reply
                                    self.showLyraReply = true
                                } else {
                                    // 如果没有共情回复，直接开始播放
                                    Task {
                                        try? await self.audioPlayerService.play(song: song)
                                    }
                                }
                            }
                            
                            // 后台启动下载（不阻塞播放）
                            Task {
                                try? await LibraryService.shared.autoDownloadSong(song)
                                print("✅ Song auto-downloaded to local storage")
                            }
                        }
                    } catch {
                        print("⚠️ Failed to load song for playback: \(error)")
                    }
                }
                
                // 生成成功（但不立即移除 listener，等待播放完成）
                Task { @MainActor in
                    print("📱 Song ready for playback")
                    self.state = .success
                    // 不显示成功 alert，因为会显示播放界面
                }
                
            case "failed":
                print("❌ Song generation failed: \(songId)")
                // 生成失败
                Task { @MainActor in
                    print("📱 Updating UI state to .error")
                    self.state = .error("I couldn't finish your song this time. Let me try again.")
                    self.errorMessage = "I couldn't finish your song this time. Let me try again."
                    self.showError = true
                    self.songStatusListener?.remove()
                    self.songStatusListener = nil
                    print("❌ Error state updated, listener removed")
                }
                
            case "processing":
                print("⏳ Song generation in progress: \(songId)")
                // 正在生成，继续等待
                break
                
            case "pending":
                print("⏸️ Song generation pending: \(songId)")
                // 等待开始处理
                break
                
            default:
                print("⚠️ Unknown song status: \(status) for songId: \(songId)")
                print("📄 Full document data: \(data)")
                break
            }
        }
        
        print("✅ observeSongStatus: Listener setup complete for songId: \(songId)")
    }
    
    // MARK: - Player Methods
    
    /// 处理 Lyra 回复转场完成
    func handleLyraReplyTransitionComplete() {
        showLyraReply = false
        
        // 开始流式播放
        if let song = currentPlayingSong {
            Task {
                do {
                    try await audioPlayerService.play(song: song)
                    print("✅ Started streaming playback")
                } catch {
                    print("❌ Failed to start playback: \(error)")
                }
            }
        }
    }
    
    /// 停止播放并重置
    func stopPlayback() {
        audioPlayerService.stop()
        currentPlayingSong = nil
        showLyraReply = false
        lyraReplyText = ""
    }
    
    // MARK: - Notification Handler
    
    /// 处理从推送通知点击跳转过来的歌曲
    func handleNotificationSongId(_ songId: String) {
        print("📱 [HomeViewModel] 处理通知歌曲: \(songId)")
        
        // 加载歌曲并显示播放器
        Task {
            do {
                let songRef = firebaseService.db.collection("songs").document(songId)
                let snapshot = try await songRef.getDocument()
                
                if let song = try? snapshot.data(as: Song.self) {
                    await MainActor.run {
                        self.currentPlayingSong = song
                        
                        // 如果有共情回复，先显示回复
                        if let reply = song.empatheticReply, !reply.isEmpty {
                            self.lyraReplyText = reply
                            self.showLyraReply = true
                        } else {
                            // 直接播放
                            Task {
                                do {
                                    try await self.audioPlayerService.play(song: song)
                                    print("✅ 从通知启动播放成功")
                                } catch {
                                    print("⚠️ 从通知启动播放失败: \(error)")
                                }
                            }
                        }
                    }
                } else {
                    print("⚠️ 无法解析歌曲数据: \(songId)")
                    await MainActor.run {
                        self.showError = true
                        self.errorMessage = "无法加载歌曲数据，请稍后重试"
                    }
                }
            } catch {
                print("⚠️ 加载通知歌曲失败: \(error.localizedDescription)")
                await MainActor.run {
                    self.showError = true
                    self.errorMessage = "无法加载歌曲，请稍后重试"
                }
            }
        }
    }
    
    // MARK: - Reset
    
    func reset() {
        // Cancel observation task (cleaner than deinit)
        observationTask?.cancel()
        observationTask = nil
        
        // Remove song status listener
        songStatusListener?.remove()
        songStatusListener = nil
        
        state = .idle
        recordingDuration = 0
        audioLevel = 0.0
        showError = false
        errorMessage = ""
        showSuccess = false
        
        // 停止播放
        stopPlayback()
    }
}
