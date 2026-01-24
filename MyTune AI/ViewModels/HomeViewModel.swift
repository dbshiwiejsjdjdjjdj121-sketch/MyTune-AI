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
            // ✅ 訂閱用戶：檢查每日配額（考慮日期重置）
            let (used, limit) = getEffectiveDailyQuota(user: user)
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
    
    /// ✅ 新增：获取有效的每日配额（考虑日期重置）
    private func getEffectiveDailyQuota(user: User) -> (used: Int, limit: Int) {
        // 检查日期是否需要重置
        let todayString = getTodayString()
        let lastDailyResetDate = user.lastDailyResetDate
        
        // 如果日期不同，配额应该被视为已重置
        if lastDailyResetDate != todayString {
            // 日期已变化，配额已重置（即使 Firestore 还没更新）
            return (used: 0, limit: user.dailyQuotaLimit)
        }
        
        // 日期相同，使用实际值
        let used = user.dailyQuotaUsed + user.dailyQuotaReserved
        let limit = user.dailyQuotaLimit
        return (used: used, limit: limit)
    }
    
    /// ✅ 新增：获取今天的日期字符串（YYYY-MM-DD，UTC）
    private func getTodayString() -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateFormatter.timeZone = TimeZone(identifier: "UTC")
        return dateFormatter.string(from: Date())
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
    
    /// 剩余录音时间（秒）- 使用 audioService 的实际录音时长
    var timeRemaining: TimeInterval {
        let maxDuration: TimeInterval = 60.0
        return max(0, maxDuration - audioService.recordingDuration)
    }
    
    /// 获取配额信息（用于UI显示）- 支持订阅用户的每日配额和未订阅用户的免费配额
    var dailyQuotaInfo: (used: Int, limit: Int, remaining: Int)? {
        guard let user = firebaseService.currentUser else {
            return nil
        }
        
        let isSubscribed = user.isPro && user.subscriptionTier != .none
        
        if isSubscribed {
            // ✅ 订阅用户：显示每日配额（考虑日期重置）
            let (used, limit) = getEffectiveDailyQuota(user: user)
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
            
            // ✅ 记录录制开始事件
            AnalyticsService.shared.logRecordingStarted()
            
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
            // ✅ 记录错误
            AnalyticsService.shared.recordError(error)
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
    
    /// ✅ 通用重试机制（指数退避）
    private func retryWithBackoff<T>(
        maxRetries: Int = 3,
        initialDelay: TimeInterval = 1.0,
        maxDelay: TimeInterval = 10.0,
        operationName: String = "Operation",
        operation: () async throws -> T
    ) async throws -> T {
        var lastError: Error?
        var delay = initialDelay
        
        for attempt in 0..<maxRetries {
            do {
                return try await operation()
            } catch {
                lastError = error
                
                // 如果是最后一次尝试，直接抛出错误
                if attempt >= maxRetries - 1 {
                    Logger.error("\(operationName) failed after \(maxRetries) attempts: \(error.localizedDescription)", category: "HomeViewModel")
                    throw error
                }
                
                // 计算退避延迟（指数退避，但不超过最大值）
                let backoffMultiplier = pow(2.0, Double(attempt))
                let backoffDelay = min(delay * backoffMultiplier, maxDelay)
                
                Logger.warning("\(operationName) failed (attempt \(attempt + 1)/\(maxRetries)): \(error.localizedDescription)", category: "HomeViewModel")
                Logger.debug("Retrying in \(String(format: "%.1f", backoffDelay))s...", category: "HomeViewModel")
                
                // 等待后重试
                try await Task.sleep(nanoseconds: UInt64(backoffDelay * 1_000_000_000))
                delay = backoffDelay
            }
        }
        
        // 理论上不会到达这里
        throw lastError ?? NSError(domain: "HomeViewModel", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unknown error"])
    }
    
    private func uploadAndGenerate(audioURL: URL) async {
        guard let uid = firebaseService.currentUID else {
            Logger.error("uploadAndGenerate: No UID found", category: "HomeViewModel")
            errorMessage = "I need to know you first. Please sign in."
            showError = true
            reset()
            return
        }
        
        Logger.info("uploadAndGenerate: Starting upload for UID: \(uid)", category: "HomeViewModel")
        state = .uploading
        
        do {
            // 1. 上传到 Storage（带重试机制）
            Logger.debug("Step 1: Uploading audio to Storage...", category: "HomeViewModel")
            let storageRef = firebaseService.storage.reference()
            let fileUUID = UUID().uuidString
            
            // ✅ 从实际音频文件获取扩展名（AudioService 现在录制的是 .wav）
            let fileExtension = audioURL.pathExtension.isEmpty ? "wav" : audioURL.pathExtension
            let uploadsRef = storageRef.child("uploads/\(uid)/\(fileUUID).\(fileExtension)")
            Logger.debug("Storage path: uploads/\(uid)/\(fileUUID).\(fileExtension)", category: "HomeViewModel")
            
            let metadata = StorageMetadata()
            // ✅ 根据文件扩展名设置正确的 Content-Type
            metadata.contentType = fileExtension == "wav" ? "audio/wav" : "audio/m4a"
            
            let audioData = try Data(contentsOf: audioURL)
            Logger.debug("Audio file size: \(audioData.count) bytes", category: "HomeViewModel")
            
            // ✅ 带重试的上传
            try await retryWithBackoff(
                maxRetries: 3,
                initialDelay: 1.0,
                maxDelay: 10.0,
                operationName: "Storage upload",
                operation: {
                    try await uploadsRef.putDataAsync(audioData, metadata: metadata)
                }
            )
            Logger.info("Step 1: Audio uploaded successfully", category: "HomeViewModel")
            
            // ✅ 获取下载 URL（也添加重试）
            let downloadURL = try await retryWithBackoff(
                maxRetries: 3,
                initialDelay: 0.5,
                maxDelay: 5.0,
                operationName: "Get download URL",
                operation: {
                    try await uploadsRef.downloadURL()
                }
            )
            Logger.debug("Download URL: \(downloadURL.absoluteString)", category: "HomeViewModel")
            
            // 2. 确保用户数据已刷新（订阅状态同步后）
            Logger.debug("Step 2: Refreshing user data before generating song...", category: "HomeViewModel")
            await firebaseService.refreshUserData()
            Logger.info("User data refreshed", category: "HomeViewModel")
            
            // 3. 调用 Cloud Function 生成歌曲（带重试机制）
            Logger.debug("Step 3: Calling generateSong Cloud Function...", category: "HomeViewModel")
            let functions = Functions.functions()
            let generateSongFunction = functions.httpsCallable("generateSong")
            
            let result = try await retryWithBackoff(
                maxRetries: 3,
                initialDelay: 1.0,
                maxDelay: 10.0,
                operationName: "Call generateSong Cloud Function",
                operation: {
                    try await generateSongFunction.call([
                        "audioUrl": downloadURL.absoluteString
                    ])
                }
            )
            
            Logger.info("generateSong Cloud Function called successfully", category: "HomeViewModel")
            Logger.debug("Response data: \(result.data ?? "nil")", category: "HomeViewModel")
            
            // 4. 获取 songId 并监听状态变化
            guard let data = result.data as? [String: Any],
                  let songId = data["songId"] as? String else {
                Logger.error("Failed to extract songId from response", category: "HomeViewModel")
                Logger.debug("Response data type: \(type(of: result.data))", category: "HomeViewModel")
                Logger.debug("Response data: \(result.data ?? "nil")", category: "HomeViewModel")
                throw NSError(
                    domain: "HomeViewModel",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to get song ID"]
                )
            }
            
            Logger.info("Song ID received: \(songId)", category: "HomeViewModel")
            
            // ✅ 记录歌曲生成开始事件
            AnalyticsService.shared.logSongGenerationStarted(songId: songId)
            
            // 5. 检查是否需要 Optimistic 更新
            if let consumedQuota = data["consumedQuota"] as? Bool,
               consumedQuota {
                Logger.debug("Quota consumed: true", category: "HomeViewModel")
                // 只有真正扣了配额才更新
                firebaseService.optimisticConsumeQuota()
            } else {
                Logger.debug("Quota consumed: false (trial mode or no quota)", category: "HomeViewModel")
            }
            
            // 6. 监听 Song 状态变化（processing → completed/failed）
            Logger.debug("Step 4: Starting to observe song status...", category: "HomeViewModel")
            observeSongStatus(songId: songId)
            
            // 7. 后台同步真实数据（不阻塞 UI）
            Task.detached { [weak self] in
                await self?.firebaseService.refreshUserData()
            }
            
            // 8. 清理本地文件
            try? FileManager.default.removeItem(at: audioURL)
            Logger.debug("Local audio file cleaned up", category: "HomeViewModel")
            
            // 9. 更新状态为 processing（等待生成完成）
            Logger.debug("Step 5: Setting state to .processing, waiting for completion...", category: "HomeViewModel")
            state = .processing
            
        } catch let error as NSError {
            // ✅ 增强错误日志：记录完整的错误信息
            Logger.error("uploadAndGenerate error: Domain: \(error.domain), Code: \(error.code), Description: \(error.localizedDescription)", category: "HomeViewModel")
            if let userInfo = error.userInfo as? [String: Any] {
                Logger.debug("UserInfo: \(userInfo)", category: "HomeViewModel")
            }
            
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
            Logger.error(error, category: "HomeViewModel")
        }
    }
    
    // MARK: - Song Status Observer
    
    /// 监听 Song 状态变化（带延迟重试机制）
    private func observeSongStatus(songId: String, retryCount: Int = 0) {
        // 先移除之前的监听器
        songStatusListener?.remove()
        
        let db = Firestore.firestore()
        let songRef = db.collection("songs").document(songId)
        
        Logger.debug("observeSongStatus: Setting up listener for songId: \(songId) (retry: \(retryCount))", category: "HomeViewModel")
        Logger.debug("Firestore path: songs/\(songId)", category: "HomeViewModel")
        
        // ✅ 如果文档不存在且重试次数未达上限，延迟后重试
        var documentCheckTask: Task<Void, Never>?
        documentCheckTask = Task {
            // 等待 2 秒后检查文档是否存在
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            
            // 如果任务被取消，不执行
            guard !Task.isCancelled else { return }
            
            do {
                let snapshot = try await songRef.getDocument()
                if !snapshot.exists && retryCount < 3 {
                    Logger.warning("Document still doesn't exist after 2s, retrying listener setup (retry \(retryCount + 1)/3)...", category: "HomeViewModel")
                    await MainActor.run {
                        self.observeSongStatus(songId: songId, retryCount: retryCount + 1)
                    }
                    return
                }
            } catch {
                Logger.warning("Error checking document existence: \(error.localizedDescription)", category: "HomeViewModel")
            }
        }
        
        songStatusListener = songRef.addSnapshotListener { [weak self] snapshot, error in
            // ✅ 取消文档检查任务（因为监听器已经激活）
            documentCheckTask?.cancel()
            
            guard let self = self else {
                Logger.warning("observeSongStatus: self is nil, listener callback ignored", category: "HomeViewModel")
                return
            }
            
            if let error = error {
                Logger.error("Error observing song status: \(error.localizedDescription)", category: "HomeViewModel")
                Logger.debug("Error details: \(error)", category: "HomeViewModel")
                
                // ✅ 如果是网络错误且重试次数未达上限，延迟后重试
                let isNetworkError = error.localizedDescription.contains("network") || 
                                   error.localizedDescription.contains("unavailable") ||
                                   error.localizedDescription.contains("timeout")
                
                if isNetworkError && retryCount < 3 {
                    Logger.warning("Network error detected, will retry listener setup in 3s (retry \(retryCount + 1)/3)...", category: "HomeViewModel")
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        self.observeSongStatus(songId: songId, retryCount: retryCount + 1)
                    }
                    return
                }
                
                // 显示错误提示
                Task { @MainActor in
                    self.state = .error("I'm having trouble connecting. Could you check your internet for me?")
                    self.errorMessage = "I'm having trouble connecting. Could you check your internet for me?"
                    self.showError = true
                }
                return
            }
            
            // 增强调试：打印 snapshot 状态
            if snapshot == nil || !snapshot!.exists {
                Logger.warning("observeSongStatus: Song document does not exist yet: \(songId)", category: "HomeViewModel")
                Logger.debug("This might be normal if the document hasn't been created yet", category: "HomeViewModel")
                // ✅ 文档不存在时，如果重试次数未达上限，延迟后重试
                if retryCount < 3 {
                    Logger.debug("Will retry listener setup in 2s (retry \(retryCount + 1)/3)...", category: "HomeViewModel")
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        self.observeSongStatus(songId: songId, retryCount: retryCount + 1)
                    }
                }
                return
            }
            
            guard let data = snapshot?.data() else {
                Logger.warning("observeSongStatus: Song document exists but has no data: \(songId)", category: "HomeViewModel")
                Logger.debug("Snapshot exists: \(snapshot != nil), has metadata: \(snapshot?.metadata != nil)", category: "HomeViewModel")
                return
            }
            
            guard let status = data["status"] as? String else {
                Logger.warning("observeSongStatus: Song document exists but has no status field: \(songId)", category: "HomeViewModel")
                Logger.debug("Document data keys: \(Array(data.keys))", category: "HomeViewModel")
                Logger.debug("Full document data: \(data)", category: "HomeViewModel")
                return
            }
            
            Logger.info("observeSongStatus: Song status update received - \(songId) -> \(status)", category: "HomeViewModel")
            
            switch status {
            case "completed":
                Logger.info("Song generation completed: \(songId)", category: "HomeViewModel")
                if let filePath = data["generatedAudioUrl"] as? String {
                    Logger.debug("Generated audio path: \(filePath)", category: "HomeViewModel")
                }
                
                // ✅ 生成成功触觉反馈
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                
                // ✅ 记录生成完成事件（计算生成耗时）
                // 尝试从 data 中获取 createdAt（可能是 Timestamp 或 String）
                var generationDuration: TimeInterval = 0
                if let createdAtTimestamp = data["createdAt"] as? Timestamp {
                    let generationStartTime = createdAtTimestamp.dateValue()
                    generationDuration = Date().timeIntervalSince(generationStartTime)
                } else if let createdAtString = data["createdAt"] as? String,
                          let generationStartTime = ISO8601DateFormatter().date(from: createdAtString) {
                    generationDuration = Date().timeIntervalSince(generationStartTime)
                }
                if generationDuration > 0 {
                    AnalyticsService.shared.logSongGenerationCompleted(songId: songId, duration: generationDuration)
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
                                Logger.info("Song auto-downloaded to local storage", category: "HomeViewModel")
                            }
                            
                            // ✅ 歌曲生成完成后，刷新用户数据以更新配额状态
                            Task {
                                await self.firebaseService.refreshUserData()
                                Logger.info("User data refreshed after song completion", category: "HomeViewModel")
                            }
                        }
                    } catch {
                        Logger.warning("Failed to load song for playback: \(error.localizedDescription)", category: "HomeViewModel")
                    }
                }
                
                // 生成成功（但不立即移除 listener，等待播放完成）
                Task { @MainActor in
                    Logger.info("Song ready for playback", category: "HomeViewModel")
                    self.state = .success
                    // 不显示成功 alert，因为会显示播放界面
                }
                
            case "failed":
                Logger.error("Song generation failed: \(songId)", category: "HomeViewModel")
                // ✅ 记录生成失败事件
                let errorMsg = (data["error"] as? String) ?? "Unknown error"
                AnalyticsService.shared.logSongGenerationFailed(songId: songId, error: errorMsg)
                // 生成失败
                Task { @MainActor in
                    Logger.debug("Updating UI state to .error", category: "HomeViewModel")
                    self.state = .error("I couldn't finish your song this time. Let me try again.")
                    self.errorMessage = "I couldn't finish your song this time. Let me try again."
                    self.showError = true
                    self.songStatusListener?.remove()
                    self.songStatusListener = nil
                    Logger.info("Error state updated, listener removed", category: "HomeViewModel")
                }
                
            case "processing":
                Logger.debug("Song generation in progress: \(songId)", category: "HomeViewModel")
                // 正在生成，继续等待
                break
                
            case "pending":
                Logger.debug("Song generation pending: \(songId)", category: "HomeViewModel")
                // 等待开始处理
                break
                
            default:
                Logger.warning("Unknown song status: \(status) for songId: \(songId)", category: "HomeViewModel")
                Logger.debug("Full document data: \(data)", category: "HomeViewModel")
                break
            }
        }
        
        Logger.info("observeSongStatus: Listener setup complete for songId: \(songId)", category: "HomeViewModel")
    }
    
    // MARK: - Cancel Composing View
    
    /// 取消创作界面（仅关闭界面，不停止后台生成）
    /// 音乐生成完成后仍会保存到库中
    func cancelComposingView() {
        Logger.info("User cancelled composing view (UI only, background generation continues)", category: "HomeViewModel")
        
        // 只重置状态，不停止监听，不更新 Firestore
        // 这样后台生成完成后，歌曲仍会保存到库中
        state = .idle
        
        // 触觉反馈
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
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
                    Logger.info("Started streaming playback", category: "HomeViewModel")
                } catch {
                    Logger.error("Failed to start playback: \(error.localizedDescription)", category: "HomeViewModel")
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
        Logger.info("处理通知歌曲: \(songId)", category: "HomeViewModel")
        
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
                                    Logger.info("从通知启动播放成功", category: "HomeViewModel")
                                } catch {
                                    Logger.warning("从通知启动播放失败: \(error.localizedDescription)", category: "HomeViewModel")
                                }
                            }
                        }
                    }
                } else {
                    Logger.warning("无法解析歌曲数据: \(songId)", category: "HomeViewModel")
                    await MainActor.run {
                        self.showError = true
                        self.errorMessage = "无法加载歌曲数据，请稍后重试"
                    }
                }
            } catch {
                Logger.warning("加载通知歌曲失败: \(error.localizedDescription)", category: "HomeViewModel")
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
