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
    
    private init() {}
    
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
    func isSongDownloaded(_ songId: String) -> Bool {
        return getLocalSongURL(songId) != nil
    }
    
    /// 获取本地歌曲文件 URL（支持多种格式：wav, mp3, m4a）
    func getLocalSongURL(_ songId: String) -> URL? {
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
    func getLocalSongPath(_ songId: String) -> String? {
        return getLocalSongURL(songId)?.path
    }
    
    // MARK: - 自动下载
    
    /// 自动下载歌曲到本地（生成成功后调用）
    func autoDownloadSong(_ song: Song) async throws {
        // 如果已存在或正在下载，跳过
        guard !song.isDownloaded, !downloadingIds.contains(song.id) else {
            if song.isDownloaded {
                print("✅ Song \(song.id) already downloaded")
            }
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
                print("❌ Download failed: HTTP \(httpResponse.statusCode)")
                throw NSError(
                    domain: "LibraryService",
                    code: httpResponse.statusCode,
                    userInfo: [NSLocalizedDescriptionKey: "Download failed with status code \(httpResponse.statusCode)"]
                )
            }
        }
        
        // ✅ 增强：验证数据大小（30秒 MP3 通常 > 100KB）
        guard data.count > 10_000 else {
            print("❌ Downloaded data too small (\(data.count) bytes), probably an error message")
            
            // 检查是否是 JSON 错误信息
            if let jsonString = String(data: data, encoding: .utf8),
               jsonString.hasPrefix("{") || jsonString.hasPrefix("[") {
                print("❌ Critical: Downloaded JSON error instead of audio file!")
                print("📄 Content: \(jsonString.prefix(200))")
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
        
        print("🔍 Downloaded file header: \(headerHex)")
        print("📦 Detected audio format: \(detectedExtension)")
        
        // ✅ 保存时使用检测到的格式（而不是固定 .mp3）
        let localURL = myTunesDirectory.appendingPathComponent("\(song.id).\(detectedExtension)")
        try data.write(to: localURL)
        
        print("✅ Song \(song.id) downloaded to \(localURL.path) (\(data.count) bytes, format: \(detectedExtension))")
    }
    
    // MARK: - 批量同步
    
    /// 批量检查并下载缺失的歌曲（LibraryView 加载时调用）
    func syncAllSongs(for userId: String) async {
        do {
            // 从 Firestore 获取所有已完成的歌曲
            let snapshot = try await db.collection("songs")
                .whereField("userId", isEqualTo: userId)
                .whereField("status", isEqualTo: "completed")
                .getDocuments()
            
            for document in snapshot.documents {
                guard let song = try? document.data(as: Song.self) else { continue }
                
                // 如果本地不存在，自动下载（使用 Task 并发但不等待）
                if !song.isDownloaded && !downloadingIds.contains(song.id) {
                    Task {
                        try? await autoDownloadSong(song)
                    }
                }
            }
        } catch {
            print("❌ Error syncing songs: \(error)")
        }
    }
    
    // MARK: - 删除歌曲（三位一体）
    
    /// 删除歌曲：Firestore + Storage + 本地文件
    func deleteSong(_ song: Song, userId: String) async throws {
        // 1. 调用 Cloud Function 删除 Firestore 和 Storage
        let functions = Functions.functions()
        let deleteFunction = functions.httpsCallable("deleteSong")
        
        let result = try await deleteFunction.call([
            "songId": song.id,
            "userId": userId
        ])
        
        // 2. 删除本地文件
        if let localPath = getLocalSongPath(song.id) {
            try? FileManager.default.removeItem(atPath: localPath)
            print("✅ Local file deleted: \(localPath)")
        }
        
        print("✅ Song \(song.id) deleted from Firestore, Storage, and local")
    }
    
    // MARK: - 本地扫描（本地优先展示）
    
    /// 扫描本地 MyTunes 目录，返回所有已下载歌曲的 songId 列表（支持多种格式）
    func scanLocalSongs() -> [String] {
        let fileManager = FileManager.default
        let supportedExtensions = ["wav", "mp3", "m4a"]
        
        guard let files = try? fileManager.contentsOfDirectory(at: myTunesDirectory, includingPropertiesForKeys: nil) else {
            return []
        }
        
        // 提取所有支持的音频文件的 songId，去重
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
    /// 这确保向后兼容，修复之前保存错误扩展名的文件
    func migrateFileIfNeeded(songId: String) {
        let mp3URL = myTunesDirectory.appendingPathComponent("\(songId).mp3")
        guard FileManager.default.fileExists(atPath: mp3URL.path) else { return }
        
        // 检查文件实际格式
        guard let data = try? Data(contentsOf: mp3URL, options: .mappedIfSafe),
              detectAudioFormat(from: data) == "wav" else {
            return
        }
        
        // 如果检测到是 WAV，重命名为 .wav
        let wavURL = myTunesDirectory.appendingPathComponent("\(songId).wav")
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
        return getLocalSongURL(song.id)
    }
}
