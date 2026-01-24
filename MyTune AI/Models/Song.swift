import Foundation
import FirebaseFirestore

struct Song: Codable, Identifiable {
    let id: String
    let userId: String
    
    // 音频文件 URL
    let originalAudioUrl: String    // 用户上传的 60 秒音频
    let generatedAudioUrl: String   // AI 生成的 30 秒歌曲（存 filePath，不是 publicUrl）
    
    // 元数据（由 Gemini 生成）
    var title: String?              // 歌曲标题
    var description: String?        // 歌曲描述
    var lyrics: String?             // 歌词（如果有）
    var genre: String?              // 音乐风格
    
    // Lyra 特定字段
    var empatheticReply: String?    // Lyra 的共情回复
    var emotion: String?             // 检测到的用户情绪
    var detectedLanguage: String?   // 检测到的语言
    var duration: Int?               // 歌曲时长（毫秒）
    var lyricsSections: [LyricsSection]?  // 歌词时间戳数据
    var intent: String?              // 意图识别："personal" 或 "gift"
    var recipientName: String?      // 收礼人名字（如果是 gift）
    
    // 状态和时间（ISO 8601 字符串格式，与 User 保持一致）
    let status: GenerationStatus
    let createdAt: String           // ISO 8601 字符串格式
    let completedAt: String?        // ISO 8601 字符串格式
    
    enum GenerationStatus: String, Codable {
        case pending    // 等待生成
        case processing // 正在生成
        case completed  // 生成完成
        case failed     // 生成失败
    }
    
    // MARK: - Lyrics Section (时间戳数据)
    struct LyricsSection: Codable {
        let sectionType: String  // "verse", "chorus", "bridge", "intro"
        let start: Int           // 开始时间（毫秒）
        let end: Int             // 结束时间（毫秒）
        let lines: [LyricsLine]? // 歌词行
        
        enum CodingKeys: String, CodingKey {
            case sectionType = "section_type"
            case start
            case end
            case lines
        }
    }
    
    struct LyricsLine: Codable {
        let start: Int           // 开始时间（毫秒）
        let end: Int             // 结束时间（毫秒）
        let text: String         // 歌词文本
        let words: [LyricsWord]? // 单词级别的时间戳
    }
    
    struct LyricsWord: Codable {
        let start: Int   // 开始时间（毫秒）
        let end: Int     // 结束时间（毫秒）
        let text: String // 单词文本
    }
    
    // 计算属性：转换为 Date（用于 UI 显示）
    var createdAtDate: Date? {
        ISO8601DateFormatter().date(from: createdAt)
    }
    
    var completedAtDate: Date? {
        guard let completedAt = completedAt else { return nil }
        return ISO8601DateFormatter().date(from: completedAt)
    }
    
    // 计算属性：判断是否已下载到本地（由 LibraryService 提供服务）
    var isDownloaded: Bool {
        return LibraryService.shared.isSongDownloaded(songId: id)
    }
    
    init(
        id: String,
        userId: String,
        originalAudioUrl: String,
        generatedAudioUrl: String = "",
        title: String? = nil,
        description: String? = nil,
        lyrics: String? = nil,
        genre: String? = nil,
        status: GenerationStatus = .pending,
        createdAt: String = ISO8601DateFormatter().string(from: Date()),
        completedAt: String? = nil,
        empatheticReply: String? = nil,
        emotion: String? = nil,
        detectedLanguage: String? = nil,
        duration: Int? = nil,
        lyricsSections: [LyricsSection]? = nil,
        intent: String? = nil,
        recipientName: String? = nil
    ) {
        self.id = id
        self.userId = userId
        self.originalAudioUrl = originalAudioUrl
        self.generatedAudioUrl = generatedAudioUrl
        self.title = title
        self.description = description
        self.lyrics = lyrics
        self.genre = genre
        self.status = status
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.empatheticReply = empatheticReply
        self.emotion = emotion
        self.detectedLanguage = detectedLanguage
        self.duration = duration
        self.lyricsSections = lyricsSections
        self.intent = intent
        self.recipientName = recipientName
    }
    
    // MARK: - CodingKeys
    enum CodingKeys: String, CodingKey {
        case id
        case userId
        case originalAudioUrl
        case generatedAudioUrl
        case title
        case description
        case lyrics
        case genre
        case status
        case createdAt
        case completedAt
        case empatheticReply
        case emotion
        case detectedLanguage
        case duration
        case lyricsSections
        case intent
        case recipientName
    }
    
    // MARK: - Custom Decodable (处理 Firestore Timestamp)
    
    /// 自定义解码：将 Firestore Timestamp 转换为 ISO 8601 字符串
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        // 普通字段
        id = try container.decode(String.self, forKey: .id)
        userId = try container.decode(String.self, forKey: .userId)
        originalAudioUrl = try container.decode(String.self, forKey: .originalAudioUrl)
        generatedAudioUrl = try container.decode(String.self, forKey: .generatedAudioUrl)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        lyrics = try container.decodeIfPresent(String.self, forKey: .lyrics)
        genre = try container.decodeIfPresent(String.self, forKey: .genre)
        status = try container.decode(GenerationStatus.self, forKey: .status)
        
        // Lyra 特定字段（可选）
        empatheticReply = try container.decodeIfPresent(String.self, forKey: .empatheticReply)
        emotion = try container.decodeIfPresent(String.self, forKey: .emotion)
        detectedLanguage = try container.decodeIfPresent(String.self, forKey: .detectedLanguage)
        duration = try container.decodeIfPresent(Int.self, forKey: .duration)
        lyricsSections = try container.decodeIfPresent([LyricsSection].self, forKey: .lyricsSections)
        intent = try container.decodeIfPresent(String.self, forKey: .intent)
        recipientName = try container.decodeIfPresent(String.self, forKey: .recipientName)
        
        // 特殊处理：createdAt（支持 Timestamp 或 String）
        if let timestamp = try? container.decode(Timestamp.self, forKey: .createdAt) {
            createdAt = formatter.string(from: timestamp.dateValue())
        } else if let string = try? container.decode(String.self, forKey: .createdAt) {
            createdAt = string
        } else {
            throw DecodingError.typeMismatch(
                String.self,
                DecodingError.Context(
                    codingPath: [CodingKeys.createdAt],
                    debugDescription: "Expected String or Timestamp for createdAt"
                )
            )
        }
        
        // 特殊处理：completedAt（可选，支持 Timestamp 或 String）
        if let timestamp = try? container.decodeIfPresent(Timestamp.self, forKey: .completedAt) {
            completedAt = formatter.string(from: timestamp.dateValue())
        } else {
            completedAt = try? container.decodeIfPresent(String.self, forKey: .completedAt)
        }
    }
}
