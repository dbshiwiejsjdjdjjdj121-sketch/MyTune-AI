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
    
    // MARK: - Private Components
    
    private var avPlayer: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var loadedTimeRangesObserver: NSKeyValueObservation?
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
            try audioSession.setCategory(.playback, mode: .default, options: [])
        } catch {
            print("⚠️ Failed to setup audio session category: \(error)")
        }
    }
    
    /// 激活/停用 Audio Session
    private func setupAudioSession(active: Bool) throws {
        if active {
            try audioSession.setActive(true)
        } else {
            try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    
    // MARK: - Playback Control
    
    /// 播放指定歌曲（支持本地文件和远程流式播放）
    /// - Parameter song: 歌曲对象
    /// - Throws: AudioPlayerError
    func play(song: Song) async throws {
        // 如果正在播放同一首歌，则暂停
        if currentSongId == song.id && isPlaying {
            pause()
            return
        }
        
        // 如果正在播放其他歌曲，先停止
        if let currentId = currentSongId, currentId != song.id {
            stop()
        }
        
        // 激活 Audio Session
        try setupAudioSession(active: true)
        
        // 1. 优先尝试本地文件
        if let localURL = libraryService.getLocalSongURL(song.id),
           FileManager.default.fileExists(atPath: localURL.path) {
            print("📁 [AudioPlayer] Using local file: \(localURL.path)")
            try await playLocalFile(url: localURL, songId: song.id)
            return
        }
        
        // 2. 如果没有本地文件，尝试流式播放远程 URL
        print("🌐 [AudioPlayer] Local file not found, attempting streaming playback...")
        try await playRemoteStream(song: song)
    }
    
    /// 播放本地文件（使用 AVPlayer 以保持一致性）
    private func playLocalFile(url: URL, songId: String) async throws {
        let playerItem = AVPlayerItem(url: url)
        setupPlayerItem(playerItem, songId: songId)
        
        let player = AVPlayer(playerItem: playerItem)
        self.avPlayer = player
        self.currentSongId = songId
        
        // 等待资源加载
        try await waitForPlayerItemReady(playerItem)
        
        // 开始播放
        player.play()
        isPlaying = true
        startProgressTimer()  // ✅ 启动进度计时器
        
        print("✅ [AudioPlayer] Started playing local file: \(songId)")
    }
    
    /// 流式播放远程 URL（支持边下载边播放）
    private func playRemoteStream(song: Song) async throws {
        // 从 Firebase Storage 获取 downloadURL
        let storageRef = storage.reference().child(song.generatedAudioUrl)
        let remoteURL: URL
        
        do {
            remoteURL = try await storageRef.downloadURL()
            print("🌐 [AudioPlayer] Remote URL: \(remoteURL.absoluteString)")
        } catch {
            print("❌ [AudioPlayer] Failed to get download URL: \(error)")
            throw AudioPlayerError.fileNotFound
        }
        
        // 创建 AVPlayerItem（支持流式播放）
        let playerItem = AVPlayerItem(url: remoteURL)
        setupPlayerItem(playerItem, songId: song.id)
        
        let player = AVPlayer(playerItem: playerItem)
        self.avPlayer = player
        self.currentSongId = song.id
        
        // 等待资源加载（至少缓冲一些数据）
        try await waitForPlayerItemReady(playerItem)
        
        // 开始播放（会自动继续缓冲）
        player.play()
        isPlaying = true
        startProgressTimer()  // ✅ 启动进度计时器
        
        print("✅ [AudioPlayer] Started streaming playback: \(song.id)")
        
        // 后台继续下载到本地（可选，不阻塞播放）
        Task {
            try? await libraryService.autoDownloadSong(song)
        }
    }
    
    /// 设置 PlayerItem 的观察者
    private func setupPlayerItem(_ item: AVPlayerItem, songId: String) {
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
        
        // 监听播放完成通知
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handlePlaybackFinished()
            }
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
            print("❌ [AudioPlayer] Player item failed: \(error)")
            throw AudioPlayerError.playbackFailed
        }
        
        if item.status != .readyToPlay {
            print("⚠️ [AudioPlayer] Player item not ready after \(Double(attempts) * 0.1) seconds")
            // 即使未完全就绪，也尝试播放（流式播放可能边播边加载）
        }
        
        updateDuration(from: item)
    }
    
    /// 处理 PlayerItem 状态变化
    private func handlePlayerItemStatusChange(_ item: AVPlayerItem) {
        switch item.status {
        case .readyToPlay:
            print("✅ [AudioPlayer] Player item ready to play")
            updateDuration(from: item)
            isBuffering = false
        case .failed:
            print("❌ [AudioPlayer] Player item failed: \(item.error?.localizedDescription ?? "Unknown error")")
            isBuffering = false
            stop()
        case .unknown:
            print("⏳ [AudioPlayer] Player item status: unknown (loading...)")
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
        
        print("⏸️ [AudioPlayer] Paused playback")
    }
    
    /// 停止播放
    func stop() {
        // 移除观察者
        statusObserver?.invalidate()
        statusObserver = nil
        loadedTimeRangesObserver?.invalidate()
        loadedTimeRangesObserver = nil
        
        // 移除通知观察者
        if let item = playerItem {
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: item)
        }
        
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
        stopProgressTimer()
        
        // 释放 Audio Session
        try? setupAudioSession(active: false)
        
        print("⏹️ [AudioPlayer] Stopped playback")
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
                    print("⏩ [AudioPlayer] Seeked to \(Int(clampedProgress * 100))%")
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
        if let observer = timeObserver {
            avPlayer?.removeTimeObserver(observer)
            timeObserver = nil
        }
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
        stop()
        print("✅ [AudioPlayer] Playback finished")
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
    
    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "Audio file not found. Please ensure the song is downloaded or check your network connection."
        case .playbackFailed:
            return "Failed to play audio. Please try again."
        }
    }
}
