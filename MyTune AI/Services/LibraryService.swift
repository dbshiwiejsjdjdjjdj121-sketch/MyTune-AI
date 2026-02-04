import Foundation
import FirebaseStorage
import FirebaseFirestore
import FirebaseFunctions

/// 管理歌曲的本地存储、下载、同步和删除
@MainActor
class LibraryService {
    static let shared = LibraryService()
    
    private let storage = Storage.storage()
    private let db = Firestore.firestore()
    
    // 存储路径常量：Documents/MyTunes/
    private var myTunesDirectory: URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let myTunesPath = documentsPath.appendingPathComponent("MyTunes")
        
        // 确保目录存在
        try? FileManager.default.createDirectory(at: myTunesPath, withIntermediateDirectories: true)
        return myTunesPath
    }
    
    // 并发控制：防止重复下载同一个文件
    private var downloadingIds: Set<String> = []
    
    // ✅ 离线队列：存储需要下载但网络不可用时的歌曲
    private var offlineQueue: [Song] = []
    
    // ✅ LRU 缓存管理：最多保存 20 首最近播放的歌曲
    private let maxLocalSongs = 20
    private let songsMetadataKey = "localSongsMetadata"
    
    // MARK: - Song Metadata (用于 LRU 管理)
    private struct SongMetadata: Codable {
        let songId: String
        var lastAccessedAt: Date  // 最后访问时间（用于 LRU）
        var fileSize: Int64        // 文件大小（字节）
        
        init(songId: String, lastAccessedAt: Date = Date(), fileSize: Int64 = 0) {
            self.songId = songId
            self.lastAccessedAt = lastAccessedAt
            self.fileSize = fileSize
        }
    }
    
    private init() {
        // ✅ 监听网络恢复事件
        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("NetworkDidConnect"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.processOfflineQueue()
            }
        }
        
        // ✅ 启动时同步 metadata 与实际文件（清理不一致的记录）
        Task { @MainActor in
            await syncMetadataWithFiles()
        }
    }
    
    // MARK: - Offline Queue Management
    
    /// 处理离线队列（网络恢复后调用）
    private func processOfflineQueue() async {
        guard !offlineQueue.isEmpty else { return }
        
        Logger.info("Processing offline queue: \(offlineQueue.count) songs", category: "LibraryService")
        let queue = offlineQueue
        offlineQueue.removeAll()
        
        for song in queue {
            do {
                try await autoDownloadSong(song)
                Logger.info("Offline queue: Downloaded \(song.id)", category: "LibraryService")
            } catch {
                Logger.warning("Offline queue: Failed to download \(song.id): \(error.localizedDescription)", category: "LibraryService")
                // 如果下载失败，重新加入队列
                offlineQueue.append(song)
            }
        }
    }
    
    /// 添加歌曲到离线队列
    private func addToOfflineQueue(_ song: Song) {
        guard !offlineQueue.contains(where: { $0.id == song.id }) else { return }
        offlineQueue.append(song)
        Logger.debug("Added \(song.id) to offline queue", category: "LibraryService")
    }
    
    // MARK: - 格式检测
    
    /// 根据文件头检测音频格式
    private func detectAudioFormat(from data: Data) -> String {
        guard data.count >= 4 else { return "mp3" } // 默认
        
        let header = data.prefix(4)
        
        // RIFF = WAV (前4字节是 "RIFF")
        if header == Data([0x52, 0x49, 0x46, 0x46]) {
            return "wav"
        }
        
        // ID3 = MP3 (ID3v2 标签，前3字节是 "ID3")
        if data.count >= 3 && data.prefix(3) == Data([0x49, 0x44, 0x33]) {
            return "mp3"
        }
        
        // FF FB 或 FF F3 = MP3 (MPEG-1 Layer 3, 无 ID3 标签)
        if data.count >= 2 {
            let firstTwoBytes = data.prefix(2)
            if firstTwoBytes == Data([0xFF, 0xFB]) || firstTwoBytes == Data([0xFF, 0xF3]) {
                return "mp3"
            }
        }
        
        return "mp3" // 默认
    }
    
    // MARK: - 路径查找（供 Song 模型使用）
    
    /// 检查歌曲是否已下载到本地（支持多种格式）
    func isSongDownloaded(songId: String) -> Bool {
        return getLocalSongURL(songId: songId) != nil
    }
    
    /// 获取本地歌曲文件 URL（支持多种格式：wav, mp3, m4a）
    func getLocalSongURL(songId: String) -> URL? {
        // 按优先级查找：wav, mp3, m4a
        let extensions = ["wav", "mp3", "m4a"]
        for ext in extensions {
            let fileURL = myTunesDirectory.appendingPathComponent("\(songId).\(ext)")
            if FileManager.default.fileExists(atPath: fileURL.path) {
                return fileURL
            }
        }
        return nil
    }
    
    /// 获取本地歌曲文件路径（用于导出等功能）
    func getLocalSongPath(songId: String) -> String? {
        return getLocalSongURL(songId: songId)?.path
    }
    
    // MARK: - LRU Cache Management
    
    /// 获取所有本地歌曲的元数据
    private func getLocalSongsMetadata() -> [SongMetadata] {
        guard let data = UserDefaults.standard.data(forKey: songsMetadataKey),
              let metadata = try? JSONDecoder().decode([SongMetadata].self, from: data) else {
            return []
        }
        return metadata
    }
    
    /// 保存本地歌曲元数据
    private func saveLocalSongsMetadata(_ metadata: [SongMetadata]) {
        if let data = try? JSONEncoder().encode(metadata) {
            UserDefaults.standard.set(data, forKey: songsMetadataKey)
        }
    }
    
    /// 更新歌曲访问时间（播放时调用）
    func updateSongAccessTime(_ songId: String) {
        var metadata = getLocalSongsMetadata()
        
        // 更新或添加元数据
        if let index = metadata.firstIndex(where: { $0.songId == songId }) {
            metadata[index].lastAccessedAt = Date()
        } else {
            // 如果不存在，尝试获取文件大小
            if let fileURL = getLocalSongURL(songId: songId),
               let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
               let fileSize = attributes[.size] as? Int64 {
                metadata.append(SongMetadata(songId: songId, fileSize: fileSize))
            }
        }
        
        // 按访问时间排序（最新的在前）
        metadata.sort { $0.lastAccessedAt > $1.lastAccessedAt }
        
        saveLocalSongsMetadata(metadata)
    }
    
    /// 清理旧的歌曲（LRU 策略）- 只删除本地文件，不删除云端记录
    private func cleanupOldSongs() async {
        var metadata = getLocalSongsMetadata()
        
        // ✅ 先按访问时间排序（最新的在前，最旧的在后）
        metadata.sort { $0.lastAccessedAt > $1.lastAccessedAt }
        
        // 如果歌曲数量超过限制，删除最久未使用的
        if metadata.count > maxLocalSongs {
            let songsToDelete = metadata.suffix(metadata.count - maxLocalSongs)
            
            for songMeta in songsToDelete {
                if let fileURL = getLocalSongURL(songId: songMeta.songId) {
                    try? FileManager.default.removeItem(at: fileURL)
                    Logger.info("Removed old song from local cache: \(songMeta.songId) (last accessed: \(songMeta.lastAccessedAt))", category: "LibraryService")
                    Logger.debug("Song record remains in cloud (Firestore + Storage)", category: "LibraryService")
                }
            }
            
            // ✅ 更新元数据（移除已删除的歌曲，保留最新的 maxLocalSongs 首）
            metadata = Array(metadata.prefix(maxLocalSongs))
            saveLocalSongsMetadata(metadata)
        }
    }
    
    /// 同步 metadata 与实际文件（清理不一致的记录）
    private func syncMetadataWithFiles() async {
        var metadata = getLocalSongsMetadata()
        var hasChanges = false
        
        // 检查每个 metadata 记录对应的文件是否真实存在
        metadata = metadata.filter { songMeta in
            let fileExists = getLocalSongURL(songId: songMeta.songId) != nil
            if !fileExists {
                Logger.debug("Removing metadata for non-existent file: \(songMeta.songId)", category: "LibraryService")
                hasChanges = true
            }
            return fileExists
        }
        
        // 如果超过限制，清理最旧的
        if metadata.count > maxLocalSongs {
            // 按访问时间排序（最新的在前）
            metadata.sort { $0.lastAccessedAt > $1.lastAccessedAt }
            let songsToDelete = metadata.suffix(metadata.count - maxLocalSongs)
            
            for songMeta in songsToDelete {
                if let fileURL = getLocalSongURL(songId: songMeta.songId) {
                    try? FileManager.default.removeItem(at: fileURL)
                    Logger.info("Removed old song during sync: \(songMeta.songId)", category: "LibraryService")
                }
            }
            
            metadata = Array(metadata.prefix(maxLocalSongs))
            hasChanges = true
        }
        
        // 如果有变化，保存更新后的 metadata
        if hasChanges {
            let removedCount = getLocalSongsMetadata().count - metadata.count
            saveLocalSongsMetadata(metadata)
            Logger.info("Metadata synced with files, removed \(removedCount) invalid entries", category: "LibraryService")
        }
    }
    
    /// 检查是否应该下载歌曲（基于 LRU 策略）
    private func shouldDownloadSong(_ song: Song) -> Bool {
        // 1. 如果已下载，不需要
        if song.isDownloaded {
            return false
        }
        
        // 2. 如果正在下载，不需要
        if downloadingIds.contains(song.id) {
            return false
        }
        
        // 3. 检查本地歌曲数量
        let metadata = getLocalSongsMetadata()
        let localSongCount = metadata.count
        
        // 4. 如果未达到上限，可以下载
        if localSongCount < maxLocalSongs {
            return true
        }
        
        // 5. 如果已达到上限，仍然可以下载（会自动清理最旧的）
        // 这样用户点击播放云端歌曲时，可以立即下载
        return true
    }
    
    /// 获取本地歌曲数量（用于 Settings 显示）
    func getLocalSongCount() -> Int {
        return getLocalSongsMetadata().count
    }
    
    // MARK: - 自动下载
    
    /// 自动下载歌曲到本地（生成成功后调用，带 LRU 限制）
    func autoDownloadSong(_ song: Song) async throws {
        // 如果已存在或正在下载，跳过
        guard !song.isDownloaded, !downloadingIds.contains(song.id) else {
            if song.isDownloaded {
                print("✅ Song \(song.id) already downloaded")
            }
            return
        }
        
        // ✅ LRU 检查：是否应该下载
        guard shouldDownloadSong(song) else {
            print("⚠️ [LibraryService] Skipping auto-download for \(song.id) (storage limit reached, will download on demand)")
            return
        }
        
        // ✅ 检查网络连接
        let networkMonitor = NetworkMonitor.shared
        if !networkMonitor.isConnected {
            print("⚠️ [LibraryService] Network unavailable, adding to offline queue")
            addToOfflineQueue(song)
            return
        }
        
        downloadingIds.insert(song.id)
        defer { downloadingIds.remove(song.id) }
        
        // ✅ 兼容处理：支持 filePath 和完整 URL
        let downloadURL: URL
        if song.generatedAudioUrl.hasPrefix("http://") || song.generatedAudioUrl.hasPrefix("https://") {
            // 如果是完整 URL（旧数据兼容），直接使用
            guard let url = URL(string: song.generatedAudioUrl) else {
                throw NSError(
                    domain: "LibraryService",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Invalid URL format: \(song.generatedAudioUrl)"]
                )
            }
            downloadURL = url
            print("📥 Using full URL (legacy format): \(song.generatedAudioUrl)")
        } else {
            // 如果是 filePath（新格式），使用 Firebase Storage SDK 生成 downloadURL
            let storageRef = storage.reference().child(song.generatedAudioUrl)
            downloadURL = try await storageRef.downloadURL()
            print("📥 Generated downloadURL from filePath: \(song.generatedAudioUrl)")
        }
        
        // 使用 ephemeral 配置下载（减少缓存占用）
        let config = URLSessionConfiguration.ephemeral
        let session = URLSession(configuration: config)
        
        // ✅ 增强：检查 HTTP 响应状态码
        let (data, response) = try await session.data(from: downloadURL)
        
        // 验证 HTTP 响应
        if let httpResponse = response as? HTTPURLResponse {
            guard httpResponse.statusCode == 200 else {
                Logger.error("Download failed: HTTP \(httpResponse.statusCode)", category: "LibraryService")
                throw NSError(
                    domain: "LibraryService",
                    code: httpResponse.statusCode,
                    userInfo: [NSLocalizedDescriptionKey: "Download failed with status code \(httpResponse.statusCode)"]
                )
            }
        }
        
        // ✅ 增强：验证数据大小（30秒 MP3 通常 > 100KB）
        guard data.count > 10_000 else {
            Logger.error("Downloaded data too small (\(data.count) bytes), probably an error message", category: "LibraryService")
            
            // 检查是否是 JSON 错误信息
            if let jsonString = String(data: data, encoding: .utf8),
               jsonString.hasPrefix("{") || jsonString.hasPrefix("[") {
                Logger.error("Critical: Downloaded JSON error instead of audio file! Content: \(jsonString.prefix(200))", category: "LibraryService")
            }
            
            throw NSError(
                domain: "LibraryService",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Downloaded file is too small or invalid"]
            )
        }
        
        // ✅ 格式嗅探：根据文件头检测实际格式
        let detectedExtension = detectAudioFormat(from: data)
        let headerHex = data.prefix(10).map { String(format: "%02X", $0) }.joined(separator: " ")
        
        Logger.debug("Downloaded file header: \(headerHex), Detected audio format: \(detectedExtension)", category: "LibraryService")
        
        // ✅ 保存时使用检测到的格式（而不是固定 .mp3）
        let localURL = myTunesDirectory.appendingPathComponent("\(song.id).\(detectedExtension)")
        try data.write(to: localURL)
        
        Logger.info("Song \(song.id) downloaded to \(localURL.path) (\(data.count) bytes, format: \(detectedExtension))", category: "LibraryService")
        
        // ✅ 下载完成后，更新元数据并清理旧歌曲
        var metadata = getLocalSongsMetadata()
        // 检查是否已存在（避免重复）
        if let existingIndex = metadata.firstIndex(where: { $0.songId == song.id }) {
            // 如果已存在，更新访问时间和文件大小
            metadata[existingIndex].lastAccessedAt = Date()
            metadata[existingIndex].fileSize = Int64(data.count)
        } else {
            // 添加新歌到 metadata
            metadata.append(SongMetadata(songId: song.id, fileSize: Int64(data.count)))
        }
        
        // 按访问时间排序（最新的在前）
        metadata.sort { $0.lastAccessedAt > $1.lastAccessedAt }
        saveLocalSongsMetadata(metadata)
        
        // 清理旧歌曲（只删除本地文件，不删除云端记录）
        await cleanupOldSongs()
        
        // ✅ 记录下载事件
        AnalyticsService.shared.logSongDownloaded(songId: song.id, fileSize: Int64(data.count))
    }
    
    /// 手动下载歌曲（用户点击播放云端歌曲时调用）
    func downloadSongOnDemand(_ song: Song) async throws {
        // 如果已下载，直接返回
        if song.isDownloaded {
            return
        }
        
        // 使用相同的下载逻辑，但会触发 LRU 清理
        try await autoDownloadSong(song)
    }
    
    // MARK: - 批量同步
    
    /// 批量检查并下载缺失的歌曲（只下载最近的歌曲，基于 LRU 策略）
    func syncAllSongs(for userId: String) async {
        do {
            // ✅ 从 Firestore 获取所有已完成的歌曲，按创建时间排序（最新的在前）
            let snapshot = try await db.collection("songs")
                .whereField("userId", isEqualTo: userId)
                .whereField("status", isEqualTo: "completed")
                .order(by: "createdAt", descending: true)  // ✅ 最新的在前
                .limit(to: maxLocalSongs * 2)  // ✅ 只获取最近 40 首（给一些缓冲）
                .getDocuments()
            
            // ✅ 只下载最近的歌曲（不超过 maxLocalSongs）
            let songsToDownload = Array(snapshot.documents.prefix(maxLocalSongs))
                .compactMap { try? $0.data(as: Song.self) }
                .filter { !$0.isDownloaded && !downloadingIds.contains($0.id) }
            
            print("📥 [LibraryService] Syncing \(songsToDownload.count) recent songs (limit: \(maxLocalSongs))")
            
            for song in songsToDownload {
                Task {
                    try? await autoDownloadSong(song)
                }
            }
        } catch {
            print("❌ Error syncing songs: \(error)")
        }
    }
    
    // MARK: - 删除歌曲（三位一体）
    
    /// 删除歌曲：Firestore + Storage + 本地文件 + 元数据
    /// 注意：这是用户主动删除，会永久删除云端记录
    func deleteSong(_ song: Song, userId: String) async throws {
        // 1. 调用 Cloud Function 删除 Firestore 和 Storage（永久删除）
        let functions = Functions.functions()
        let deleteFunction = functions.httpsCallable("deleteSong")
        
        let result = try await deleteFunction.call([
            "songId": song.id,
            "userId": userId
        ])
        
        // 2. 删除本地文件
        if let localPath = getLocalSongPath(songId: song.id) {
            try? FileManager.default.removeItem(atPath: localPath)
            print("✅ Local file deleted: \(localPath)")
        }
        
        // ✅ 3. 清理元数据
        var metadata = getLocalSongsMetadata()
        metadata.removeAll { $0.songId == song.id }
        saveLocalSongsMetadata(metadata)
        
        print("✅ Song \(song.id) deleted from Firestore, Storage, local, and metadata")
    }
    
    // MARK: - 本地扫描（本地优先展示）
    
    /// 扫描本地 MyTunes 目录，返回所有已下载歌曲的 songId 列表（支持多种格式）
    func scanLocalSongs() -> [String] {
        Self.scanSongIds(in: myTunesDirectory)
    }
    
    /// 可在任意线程调用的纯函数：扫描指定目录下的 songId 列表（用于 Gallery 后台加载，避免主线程磁盘 I/O）
    nonisolated static func scanSongIds(in directoryURL: URL) -> [String] {
        let fileManager = FileManager.default
        let supportedExtensions = ["wav", "mp3", "m4a"]
        guard let files = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else {
            return []
        }
        let songIds = Set(
            files
                .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
                .map { $0.deletingPathExtension().lastPathComponent }
                .filter { !$0.isEmpty }
        )
        return Array(songIds)
    }
    
    /// 从本地文件创建占位 Song 对象（用于离线展示）
    /// 注意：这个方法创建的 Song 只有 id，其他元数据为空
    func createPlaceholderSong(from songId: String, userId: String) -> Song {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        return Song(
            id: songId,
            userId: userId,
            originalAudioUrl: "",
            generatedAudioUrl: "generated/\(userId)/\(songId).mp3", // 推断路径
            title: nil,
            description: nil,
            lyrics: nil,
            genre: nil,
            status: .completed,
            createdAt: formatter.string(from: Date()),
            completedAt: nil
        )
    }
    
    // MARK: - 文件迁移（向后兼容）
    
    /// 自动迁移现有文件：如果 .mp3 文件实际是 WAV 格式，重命名为 .wav
    func migrateFileIfNeeded(songId: String) {
        Self.migrateFileIfNeeded(songId: songId, directoryURL: myTunesDirectory)
    }
    
    /// 可在任意线程调用的纯函数：迁移单个文件（用于 Gallery 后台任务，不阻塞主线程）
    nonisolated static func migrateFileIfNeeded(songId: String, directoryURL: URL) {
        let mp3URL = directoryURL.appendingPathComponent("\(songId).mp3")
        guard FileManager.default.fileExists(atPath: mp3URL.path) else { return }
        guard let fileHandle = try? FileHandle(forReadingFrom: mp3URL) else { return }
        defer { try? fileHandle.close() }
        guard let headerData = try? fileHandle.read(upToCount: 4), headerData.count >= 4,
              headerData == Data([0x52, 0x49, 0x46, 0x46]) else { return }
        let wavURL = directoryURL.appendingPathComponent("\(songId).wav")
        do {
            try FileManager.default.moveItem(at: mp3URL, to: wavURL)
            print("✅ Migrated \(songId).mp3 → \(songId).wav (format correction)")
        } catch {
            print("⚠️ Failed to migrate file \(songId): \(error)")
        }
    }
    
    // MARK: - 导出音频（用于分享功能）
    
    /// 获取音频文件用于导出（返回文件 URL，支持所有格式）
    func getExportURL(for song: Song) -> URL? {
        return getLocalSongURL(songId: song.id)
    }
}
