import Foundation
import FirebaseFirestore

@MainActor
@Observable
class LibraryViewModel {
    private let libraryService = LibraryService.shared
    private let firebaseService = FirebaseService.shared
    private let audioPlayerService = AudioPlayerService.shared
    
    var songs: [Song] = []
    var isLoading = false
    var errorMessage: String?
    var isUsingLocalFallback = false // 标记是否使用了本地兜底数据
    
    // 播放相关的错误提示
    var playbackErrorMessage: String?
    
    // 侧滑状态：当前打开的卡片 ID（确保同一时间只有一个卡片被滑开）
    var activeSwipeId: String? = nil
    
    /// 加载歌曲列表并同步下载缺失的歌曲
    /// 本地优先策略：如果 Firestore 查询失败，扫描本地文件夹展示已下载的歌曲
    func loadSongs() async {
        guard let uid = firebaseService.currentUID else { return }
        
        isLoading = true
        errorMessage = nil
        isUsingLocalFallback = false
        defer { isLoading = false }
        
        do {
            // ✅ 优化：限制查询数量，只加载最近的 50 首歌曲，提升加载速度
            let snapshot = try await firebaseService.db.collection("songs")
                .whereField("userId", isEqualTo: uid)
                .whereField("status", in: ["pending", "processing", "completed"])  // 显示所有状态的歌曲
                .order(by: "createdAt", descending: true)  // 按创建时间排序（最新的在前）
                .limit(to: 50)  // ✅ 新增：限制数量，提升加载速度
                .getDocuments()
            
            songs = try snapshot.documents.compactMap { try $0.data(as: Song.self) }
            
            // ✅ 优化：文件迁移移到后台，不阻塞 UI
            Task { @MainActor in
                let localSongIds = LibraryService.shared.scanLocalSongs()
                for songId in localSongIds {
                    LibraryService.shared.migrateFileIfNeeded(songId: songId)
                }
            }
            
            // ✅ 优化：延迟同步下载，不阻塞 UI
            Task.detached(priority: .background) {
                await LibraryService.shared.syncAllSongs(for: uid)
            }
            
        } catch {
            // Firestore 查询失败（索引缺失、网络问题等）
            print("❌ Error loading songs from Firestore: \(error)")
            errorMessage = "I'm having trouble connecting to the stars... Could you check your internet for me?"
            
            // ✅ 优化：只在 Firestore 查询失败时才扫描本地文件
            let localSongIds = libraryService.scanLocalSongs()
            
            if !localSongIds.isEmpty {
                // 从本地文件创建占位 Song 对象
                songs = localSongIds.map { songId in
                    libraryService.createPlaceholderSong(from: songId, userId: uid)
                }
                isUsingLocalFallback = true
                print("✅ Loaded \(songs.count) songs from local storage (fallback mode)")
                
                // 尝试从 Firestore 获取缺失的元数据（后台进行，不阻塞）
                Task { @MainActor in
                    await enrichLocalSongsWithMetadata(userId: uid)
                }
            } else {
                // 本地也没有文件
                songs = []
                print("⚠️ No songs found in local storage")
            }
        }
    }
    
    /// 从 Firestore 获取元数据，补充本地占位 Song 对象
    private func enrichLocalSongsWithMetadata(userId: String) async {
        for (index, song) in songs.enumerated() {
            do {
                let snapshot = try await firebaseService.db.collection("songs")
                    .document(song.id)
                    .getDocument()
                
                if snapshot.exists, let enrichedSong = try? snapshot.data(as: Song.self) {
                    // 更新歌曲元数据
                    songs[index] = enrichedSong
                }
            } catch {
                // 静默失败，保持占位数据
                continue
            }
        }
    }
    
    /// 删除歌曲（同步更新 UI）
    func deleteSong(_ song: Song) async {
        guard let uid = firebaseService.currentUID else { return }
        
        // 如果正在播放，先停止
        if audioPlayerService.currentSongId == song.id {
            audioPlayerService.stop()
        }
        
        // 立即从列表中移除（乐观更新）
        let songId = song.id
        songs.removeAll { $0.id == songId }
        
        do {
            try await libraryService.deleteSong(song, userId: uid)
        } catch {
            // 如果删除失败，重新加载列表
            errorMessage = "I couldn't remove that song right now. Let me try again in a moment."
            print("❌ Error deleting song: \(error)")
            // 重新加载以恢复状态
            await loadSongs()
        }
    }
    
    // MARK: - Playback Control
    
    /// 播放指定歌曲（智能播放：自动下载云端歌曲）
    func playSong(_ song: Song) async {
        do {
            // ✅ AudioPlayerService 会自动处理：
            // 1. 优先使用本地文件（如果已下载）
            // 2. 如果没有本地文件，自动下载到本地（显示 "Lyra is fetching this memory for you..."）
            // 3. 下载完成后自动播放，并更新 LRU 缓存
            // 4. 如果下载失败，回退到流式播放
            try await audioPlayerService.play(song: song)
            playbackErrorMessage = nil
        } catch AudioPlayerError.fileNotFound {
            // 远程 URL 获取失败（可能是网络问题或权限问题）
            playbackErrorMessage = "I'm having trouble connecting to the stars... Could you check your internet for me?"
            Logger.error("Failed to get remote URL: \(AudioPlayerError.fileNotFound)", category: "LibraryViewModel")
            AnalyticsService.shared.recordError(AudioPlayerError.fileNotFound)
        } catch AudioPlayerError.playbackFailed {
            // 播放失败（可能是文件格式问题或网络问题）
            playbackErrorMessage = "I can't reach the melody right now. Let me try again in a moment."
            Logger.error("Playback error: \(AudioPlayerError.playbackFailed)", category: "LibraryViewModel")
            AnalyticsService.shared.recordError(AudioPlayerError.playbackFailed)
        } catch AudioPlayerError.networkUnavailable {
            // 网络不可用
            playbackErrorMessage = "Network unavailable. Please download the song first or check your internet connection."
            Logger.error("Network unavailable: \(AudioPlayerError.networkUnavailable)", category: "LibraryViewModel")
            AnalyticsService.shared.recordError(AudioPlayerError.networkUnavailable)
        } catch AudioPlayerError.downloadFailed(let reason) {
            // ✅ 下载失败（带详细原因）
            playbackErrorMessage = "Failed to download song: \(reason). Please check your network connection and try again."
            Logger.error("Download failed: \(reason)", category: "LibraryViewModel")
            AnalyticsService.shared.recordError(AudioPlayerError.downloadFailed(reason))
        } catch let err {
            playbackErrorMessage = "I can't reach the melody right now. Let me try again in a moment."
            Logger.error("Unexpected playback error: \(err)", category: "LibraryViewModel")
            AnalyticsService.shared.recordError(err)
        }
    }
}
