import Foundation
import AVFoundation
import FirebaseStorage

/// 管理歌曲播放（支持本地文件和远程流式播放）
@MainActor
@Observable
final class AudioPlayerService {
    static let shared = AudioPlayerService()
    
    // MARK: - Public State
    
    /// 当前正在播放的歌曲 ID
    private(set) var currentSongId: String?
    
    /// 是否正在播放
    private(set) var isPlaying = false
    
    /// 播放进度 (0.0 - 1.0)
    private(set) var playbackProgress: Double = 0.0
    
    /// 当前播放时间（秒）
    private(set) var currentTime: TimeInterval = 0.0
    
    /// 歌曲总时长（秒）
    private(set) var duration: TimeInterval = 0.0
    
    /// 缓冲进度 (0.0 - 1.0) - 新增：用于显示加载状态
    private(set) var bufferingProgress: Double = 0.0
    
    /// 是否正在缓冲 - 新增：用于显示加载状态
    private(set) var isBuffering = false
    
    /// 是否正在下载（云端歌曲播放前）
    private(set) var isDownloading = false
    
    // MARK: - Private Components
    
    private var avPlayer: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var loadedTimeRangesObserver: NSKeyValueObservation?
    private var playbackFinishedObserver: NSObjectProtocol?  // ✅ 保存 NotificationCenter 观察者
    private let audioSession = AVAudioSession.sharedInstance()
    private let libraryService = LibraryService.shared
    private let storage = Storage.storage()
    
    private init() {
        setupAudioSessionCategory()
    }
    
    // MARK: - Audio Session Setup
    
    /// 配置 Audio Session 类别
    private func setupAudioSessionCategory() {
        do {
            // ✅ 先尝试停用（如果已经激活），避免冲突
            try? audioSession.setActive(false)
            
            // ✅ 尝试不使用任何 options（最保守的方案）
            // .playback 类别默认支持蓝牙，不需要显式指定
            try audioSession.setCategory(
                .playback,
                mode: .default,
                options: []
            )
        } catch {
            // ✅ 如果失败，尝试使用 .allowBluetoothA2DP
            Logger.warning("Failed with empty options, trying .allowBluetoothA2DP...", category: "AudioPlayerService")
            do {
                try audioSession.setCategory(
                    .playback,
                    mode: .default,
                    options: [.allowBluetoothA2DP]
                )
            } catch {
                Logger.error("Failed to setup audio session category: \(error.localizedDescription)", category: "AudioPlayerService")
                if let nsError = error as NSError? {
                    Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
                }
            }
        }
    }
    
    /// 激活/停用 Audio Session
    private func setupAudioSession(active: Bool) throws {
        if active {
            do {
                // ✅ 先尝试停用（如果已经激活），避免冲突
                try? audioSession.setActive(false)
                
                // ✅ 尝试不使用任何 options（最保守的方案）
                // .playback 类别默认支持蓝牙，不需要显式指定
                try audioSession.setCategory(
                    .playback,
                    mode: .default,
                    options: []
                )
                
                // ✅ 激活 Audio Session
                try audioSession.setActive(true)
            } catch {
                // ✅ 如果失败，尝试使用 .allowBluetoothA2DP
                Logger.warning("Failed with empty options, trying .allowBluetoothA2DP...", category: "AudioPlayerService")
                do {
                    try? audioSession.setActive(false)
                    try audioSession.setCategory(
                        .playback,
                        mode: .default,
                        options: [.allowBluetoothA2DP]
                    )
                    try audioSession.setActive(true)
                } catch {
                    Logger.error("Failed to setup audio session: \(error.localizedDescription)", category: "AudioPlayerService")
                    if let nsError = error as NSError? {
                        Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
                    }
                    throw error
                }
            }
        } else {
            try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    
    // MARK: - Playback Control
    
    /// 播放指定歌曲（支持本地文件和远程流式播放）
    /// - Parameter song: 歌曲对象
    /// - Throws: AudioPlayerError
    func play(song: Song) async throws {
        // ✅ 第一步：打印歌曲信息用于调试
        Logger.debug("Attempting to play song: ID=\(song.id), URL=\(song.generatedAudioUrl), Status=\(song.status)", category: "AudioPlayerService")
        
        // 如果正在播放同一首歌，则暂停
        if currentSongId == song.id && isPlaying {
            pause()
            return
        }
        
        // ✅ 如果当前歌曲ID相同但不在播放状态（暂停状态），直接继续播放
        if currentSongId == song.id && !isPlaying, let player = avPlayer {
            player.play()
            isPlaying = true
            startProgressTimer()
            Logger.info("Resumed playback", category: "AudioPlayerService")
            return
        }
        
        // 如果正在播放其他歌曲，先停止
        if let currentId = currentSongId, currentId != song.id {
            stop()
        }
        
        // 激活 Audio Session
        do {
            try setupAudioSession(active: true)
        } catch {
            Logger.error("Failed to activate audio session: \(error.localizedDescription)", category: "AudioPlayerService")
            if let nsError = error as NSError? {
                Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
            }
            throw error
        }
        
        // 1. 优先尝试本地文件（离线播放）
        if let localURL = libraryService.getLocalSongURL(songId: song.id),
           FileManager.default.fileExists(atPath: localURL.path) {
            Logger.info("Using local file (offline): \(localURL.path)", category: "AudioPlayerService")
            // ✅ 更新访问时间（LRU）
            libraryService.updateSongAccessTime(song.id)
            // ✅ 记录离线播放事件
            AnalyticsService.shared.logPlaybackStarted(songId: song.id, isOffline: true)
            do {
                try await playLocalFile(url: localURL, songId: song.id)
            } catch {
                Logger.error("Failed to play local file: \(localURL.path), Error: \(error.localizedDescription)", category: "AudioPlayerService")
                throw error
            }
            return
        }
        
        // 2. 检查网络连接
        let networkMonitor = NetworkMonitor.shared
        if !networkMonitor.isConnected {
            Logger.warning("Network unavailable", category: "AudioPlayerService")
            throw AudioPlayerError.networkUnavailable
        }
        
        // ✅ 3. 如果没有本地文件，先尝试下载（智能播放）
        Logger.debug("Song is in cloud, downloading for playback...", category: "AudioPlayerService")
        isDownloading = true
        defer { isDownloading = false }
        
        do {
            // 尝试下载到本地
            try await libraryService.downloadSongOnDemand(song)
            
            // 下载成功后，使用本地文件播放
            if let localURL = libraryService.getLocalSongURL(songId: song.id),
               FileManager.default.fileExists(atPath: localURL.path) {
                Logger.info("Downloaded and playing from local: \(localURL.path)", category: "AudioPlayerService")
                // ✅ 更新访问时间（LRU）
                libraryService.updateSongAccessTime(song.id)
                // ✅ 记录在线播放事件（但已下载到本地）
                AnalyticsService.shared.logPlaybackStarted(songId: song.id, isOffline: false)
                do {
                    try await playLocalFile(url: localURL, songId: song.id)
                } catch {
                    Logger.error("Failed to play downloaded file: \(localURL.path), Error: \(error.localizedDescription)", category: "AudioPlayerService")
                    throw error
                }
                return
            } else {
                // 下载成功但文件不存在（异常情况）
                Logger.warning("Download reported success but file not found, falling back to streaming", category: "AudioPlayerService")
            }
        } catch {
            Logger.warning("Download failed, falling back to streaming: \(error.localizedDescription)", category: "AudioPlayerService")
            if let nsError = error as NSError? {
                Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
            }
            // ✅ 下载失败，继续使用流式播放（不抛出错误，让流式播放尝试）
            // 如果流式播放也失败，会抛出错误
        }
        
        // 4. 如果下载失败或超时，使用流式播放
        Logger.info("Streaming from cloud...", category: "AudioPlayerService")
        // ✅ 记录在线播放事件
        AnalyticsService.shared.logPlaybackStarted(songId: song.id, isOffline: false)
        do {
            try await playRemoteStream(song: song)
        } catch {
            Logger.error("Failed to stream from cloud: Song ID=\(song.id), URL=\(song.generatedAudioUrl), Error=\(error.localizedDescription)", category: "AudioPlayerService")
            throw error
        }
        
        // ✅ 5. 流式播放成功后，后台下载到本地（供下次离线使用）
        Task {
            try? await libraryService.downloadSongOnDemand(song)
        }
    }
    
    /// 播放本地文件（使用 AVPlayer 以保持一致性）
    private func playLocalFile(url: URL, songId: String) async throws {
        // ✅ 第一步：验证文件是否存在
        guard FileManager.default.fileExists(atPath: url.path) else {
            Logger.error("Local file not found: \(url.path)", category: "AudioPlayerService")
            // ✅ 清理损坏的文件记录（如果存在）
            if let localURL = libraryService.getLocalSongURL(songId: songId) {
                try? FileManager.default.removeItem(at: localURL)
                Logger.info("Removed corrupted local file: \(localURL.path)", category: "AudioPlayerService")
            }
            throw AudioPlayerError.fileNotFound
        }
        
        // ✅ 第二步：验证文件大小（防止损坏的文件）
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let fileSize = attributes[.size] as? Int64 {
            if fileSize < 10_000 {
                Logger.warning("Local file too small (possibly corrupted): \(url.path) (\(fileSize) bytes)", category: "AudioPlayerService")
                // ✅ 清理损坏的文件
                try? FileManager.default.removeItem(at: url)
                Logger.info("Removed corrupted local file: \(url.path)", category: "AudioPlayerService")
                throw AudioPlayerError.fileNotFound
            }
            Logger.debug("Local file size: \(fileSize) bytes", category: "AudioPlayerService")
        }
        
        Logger.info("Playing local file: \(url.path)", category: "AudioPlayerService")
        
        let playerItem = AVPlayerItem(url: url)
        setupPlayerItem(playerItem, songId: songId)
        
        let player = AVPlayer(playerItem: playerItem)
        self.avPlayer = player
        self.currentSongId = songId
        
        // ✅ 明确设置音量为最大
        player.volume = 1.0
        
        // 等待资源加载
        do {
            try await waitForPlayerItemReady(playerItem)
        } catch {
            Logger.error("Failed to wait for player item ready (local file): \(url.path), Error: \(error.localizedDescription)", category: "AudioPlayerService")
            if let nsError = error as NSError? {
                Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
            }
            // ✅ 如果播放失败，可能是文件损坏，尝试清理
            try? FileManager.default.removeItem(at: url)
            Logger.info("Removed corrupted local file after playback failure: \(url.path)", category: "AudioPlayerService")
            throw error
        }
        
        // 开始播放
        player.play()
        isPlaying = true
        startProgressTimer()  // ✅ 启动进度计时器
        
        Logger.info("Started playing local file: \(songId)", category: "AudioPlayerService")
    }
    
    /// 流式播放远程 URL（支持边下载边播放）
    private func playRemoteStream(song: Song) async throws {
        // ✅ 第一步：打印原始 URL 用于调试
        Logger.debug("Original generatedAudioUrl: \(song.generatedAudioUrl)", category: "AudioPlayerService")
        
        // 从 Firebase Storage 获取 downloadURL
        let storageRef = storage.reference().child(song.generatedAudioUrl)
        var remoteURL: URL
        
        do {
            remoteURL = try await storageRef.downloadURL()
            Logger.debug("Remote URL: \(remoteURL.absoluteString)", category: "AudioPlayerService")
            
            // ✅ 第二步：验证 URL 格式（检查是否有 "https:/" 少斜杠的情况）
            let urlString = remoteURL.absoluteString
            if urlString.contains("https:/") && !urlString.contains("https://") {
                Logger.error("CRITICAL: Malformed URL detected (missing slash): \(urlString)", category: "AudioPlayerService")
                // 尝试修复
                let fixedURLString = urlString.replacingOccurrences(of: "https:/", with: "https://")
                if let fixedURL = URL(string: fixedURLString) {
                    Logger.info("Fixed URL: \(fixedURLString)", category: "AudioPlayerService")
                    remoteURL = fixedURL
                } else {
                    throw AudioPlayerError.fileNotFound
                }
            }
        } catch {
            Logger.error("Failed to get download URL: \(error.localizedDescription)", category: "AudioPlayerService")
            if let nsError = error as NSError? {
                Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
            }
            throw AudioPlayerError.fileNotFound
        }
        
        // ✅ 第三步：创建 PlayerItem 前再次验证 URL
        guard remoteURL.scheme == "http" || remoteURL.scheme == "https" else {
            Logger.error("Invalid URL scheme: \(remoteURL.scheme ?? "nil")", category: "AudioPlayerService")
            throw AudioPlayerError.fileNotFound
        }
        
        // 创建 AVPlayerItem（支持流式播放）
        let playerItem = AVPlayerItem(url: remoteURL)
        setupPlayerItem(playerItem, songId: song.id)
        
        let player = AVPlayer(playerItem: playerItem)
        self.avPlayer = player
        self.currentSongId = song.id
        
        // ✅ 明确设置音量为最大
        player.volume = 1.0
        
        // 等待资源加载（至少缓冲一些数据）
        do {
            try await waitForPlayerItemReady(playerItem)
        } catch {
            Logger.error("Failed to wait for player item ready: \(error.localizedDescription)", category: "AudioPlayerService")
            if let nsError = error as NSError? {
                Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
            }
            throw error
        }
        
        // 开始播放（会自动继续缓冲）
        player.play()
        isPlaying = true
        startProgressTimer()
        
        Logger.info("Started streaming playback: \(song.id)", category: "AudioPlayerService")
        
        // 后台继续下载到本地（可选，不阻塞播放）
        Task {
            try? await libraryService.autoDownloadSong(song)
        }
    }
    
    /// 设置 PlayerItem 的观察者
    private func setupPlayerItem(_ item: AVPlayerItem, songId: String) {
        // ✅ 先清理之前的观察者（防止累积）
        cleanupObservers()
        
        self.playerItem = item
        
        // 观察播放状态
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                self?.handlePlayerItemStatusChange(item)
            }
        }
        
        // 观察缓冲进度
        loadedTimeRangesObserver = item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                self?.updateBufferingProgress(item)
            }
        }
        
        // 监听播放完成通知（保存观察者对象以便后续移除）
        playbackFinishedObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePlaybackFinished()
            }
        }
    }
    
    /// 清理所有观察者（内部方法）
    private func cleanupObservers() {
        // ✅ 先清理时间观察者（必须在 avPlayer 有效时）
        stopProgressTimer()
        
        // 清理 KVO 观察者
        statusObserver?.invalidate()
        statusObserver = nil
        loadedTimeRangesObserver?.invalidate()
        loadedTimeRangesObserver = nil
        
        // 清理 NotificationCenter 观察者
        if let observer = playbackFinishedObserver {
            NotificationCenter.default.removeObserver(observer)
            playbackFinishedObserver = nil
        }
    }
    
    /// 等待 PlayerItem 准备就绪
    private func waitForPlayerItemReady(_ item: AVPlayerItem) async throws {
        // 如果已经就绪，直接返回
        if item.status == .readyToPlay {
            updateDuration(from: item)
            return
        }
        
        // 等待状态变为 readyToPlay 或 failed
        var attempts = 0
        let maxAttempts = 100 // 最多等待 10 秒
        
        while item.status != .readyToPlay && item.status != .failed && attempts < maxAttempts {
            try await Task.sleep(nanoseconds: 100_000_000) // 0.1 秒
            attempts += 1
        }
        
        if item.status == .failed {
            let error = item.error ?? NSError(domain: "AudioPlayer", code: -1, userInfo: [NSLocalizedDescriptionKey: "Player item failed to load"])
            Logger.error("Player item failed: \(error.localizedDescription)", category: "AudioPlayerService")
            if let nsError = error as NSError? {
                Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
            }
            throw AudioPlayerError.playbackFailed
        }
        
        if item.status != .readyToPlay {
            Logger.warning("Player item not ready after \(Double(attempts) * 0.1) seconds, Status: \(item.status.rawValue)", category: "AudioPlayerService")
            // 即使未完全就绪，也尝试播放（流式播放可能边播边加载）
        }
        
        updateDuration(from: item)
    }
    
    /// 处理 PlayerItem 状态变化
    private func handlePlayerItemStatusChange(_ item: AVPlayerItem) {
        switch item.status {
        case .readyToPlay:
            Logger.info("Player item ready to play", category: "AudioPlayerService")
            updateDuration(from: item)
            isBuffering = false
        case .failed:
            if let error = item.error {
                Logger.error("Player item failed: \(error.localizedDescription)", category: "AudioPlayerService")
                if let nsError = error as NSError? {
                    Logger.debug("Domain: \(nsError.domain), Code: \(nsError.code)", category: "AudioPlayerService")
                }
            } else {
                Logger.debug("No error object available", category: "AudioPlayerService")
            }
            isBuffering = false
            stop()
        case .unknown:
            Logger.debug("Player item status: unknown (loading...)", category: "AudioPlayerService")
            isBuffering = true
        @unknown default:
            break
        }
    }
    
    /// 更新缓冲进度
    private func updateBufferingProgress(_ item: AVPlayerItem) {
        guard let duration = item.duration.seconds.isFinite ? item.duration.seconds : nil,
              duration > 0 else {
            bufferingProgress = 0.0
            return
        }
        
        // 计算已缓冲的时间范围
        let loadedTimeRanges = item.loadedTimeRanges
        guard let timeRange = loadedTimeRanges.first?.timeRangeValue else {
            bufferingProgress = 0.0
            return
        }
        
        let loadedDuration = timeRange.start.seconds + timeRange.duration.seconds
        bufferingProgress = min(1.0, loadedDuration / duration)
        
        // 如果缓冲进度接近 100%，停止显示缓冲状态
        if bufferingProgress >= 0.95 {
            isBuffering = false
        } else if item.status == .readyToPlay {
            isBuffering = true
        }
    }
    
    /// 更新总时长
    private func updateDuration(from item: AVPlayerItem) {
        if item.duration.seconds.isFinite && item.duration.seconds > 0 {
            duration = item.duration.seconds
        }
    }
    
    /// 暂停播放
    func pause() {
        guard let player = avPlayer, isPlaying else { return }
        
        player.pause()
        isPlaying = false
        stopProgressTimer()
        
        Logger.info("Paused playback", category: "AudioPlayerService")
    }
    
    /// 停止播放
    func stop() {
        // ✅ 先停止计时器（必须在清理 avPlayer 之前）
        stopProgressTimer()
        
        // ✅ 使用统一的清理方法
        cleanupObservers()
        
        // 停止播放器
        avPlayer?.pause()
        avPlayer = nil
        playerItem = nil
        
        // 重置状态
        currentSongId = nil
        isPlaying = false
        playbackProgress = 0.0
        currentTime = 0.0
        duration = 0.0
        bufferingProgress = 0.0
        isBuffering = false
        
        // 释放 Audio Session
        try? setupAudioSession(active: false)
        
        Logger.info("Stopped playback", category: "AudioPlayerService")
    }
    
    /// 跳转到指定进度
    /// - Parameter progress: 进度值 (0.0 - 1.0)
    func seek(to progress: Double) {
        guard let player = avPlayer, let item = playerItem else { return }
        
        let clampedProgress = max(0.0, min(1.0, progress))
        
        // 计算目标时间
        let targetTime: CMTime
        if item.duration.seconds.isFinite && item.duration.seconds > 0 {
            targetTime = CMTime(seconds: item.duration.seconds * clampedProgress, preferredTimescale: 600)
        } else {
            return // 如果时长未知，无法跳转
        }
        
        player.seek(to: targetTime) { [weak self] completed in
            Task { @MainActor [weak self] in
                if completed {
                    self?.currentTime = targetTime.seconds
                    self?.playbackProgress = clampedProgress
                    Logger.debug("Seeked to \(Int(clampedProgress * 100))%", category: "AudioPlayerService")
                }
            }
        }
    }
    
    // MARK: - Progress Tracking
    
    private func startProgressTimer(interval: TimeInterval = 0.05) {
        stopProgressTimer()
        
        guard let player = avPlayer else { return }
        
        // 使用 AVPlayer 的时间观察者
        let intervalCM = CMTime(seconds: interval, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: intervalCM, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                self?.updateProgress(currentTime: time)
            }
        }
    }
    
    private func stopProgressTimer() {
        // ✅ 确保 timeObserver 存在
        guard let observer = timeObserver else { return }
        
        // ✅ 确保 avPlayer 有效（如果已释放，只清理引用）
        guard let player = avPlayer else {
            // ✅ 如果 player 已释放，只清理 observer 引用
            timeObserver = nil
            return
        }
        
        // ✅ 安全地移除观察者
        // 注意：removeTimeObserver 必须在添加观察者的同一个 player 实例上调用
        // 如果 player 已经被替换或释放，这里可能会崩溃
        // 所以我们先检查 player 是否有效
        player.removeTimeObserver(observer)
        timeObserver = nil
        
        Logger.debug("Time observer removed", category: "AudioPlayerService")
    }
    
    private func updateProgress(currentTime: CMTime) {
        guard let item = playerItem, isPlaying else { return }
        
        self.currentTime = currentTime.seconds
        
        if item.duration.seconds.isFinite && item.duration.seconds > 0 {
            playbackProgress = currentTime.seconds / item.duration.seconds
        }
    }
    
    // MARK: - Playback Completion
    
    private func handlePlaybackFinished() {
        // ✅ 记录播放完成事件
        if let songId = currentSongId {
            AnalyticsService.shared.logPlaybackCompleted(songId: songId, duration: duration)
        }
        stop()
        Logger.info("Playback finished", category: "AudioPlayerService")
    }
    
    // MARK: - Cleanup
    
    /// 清理资源（在必要时调用）
    func cleanup() {
        stop()
    }
}

// MARK: - AudioPlayerError

enum AudioPlayerError: LocalizedError {
    case fileNotFound
    case playbackFailed
    case networkUnavailable  // ✅ 新增：网络不可用错误
    case downloadFailed(String)  // ✅ 新增：下载失败错误（带详细原因）
    
    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "Audio file not found. Please ensure the song is downloaded or check your network connection."
        case .playbackFailed:
            return "Failed to play audio. Please try again."
        case .networkUnavailable:
            return "Network unavailable. Please download the song first or check your internet connection."
        case .downloadFailed(let reason):
            return "Failed to download song: \(reason). Please check your network connection and try again."
        }
    }
}
