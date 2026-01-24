import Foundation
import os.log

/// 统一的日志工具类
/// 在 Debug 模式下输出日志，在 Release 模式下自动禁用
struct Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.ben.MyTune-AI"
    
    // MARK: - 日志级别
    
    enum Level {
        case debug
        case info
        case warning
        case error
        
        var osLogType: OSLogType {
            switch self {
            case .debug: return .debug
            case .info: return .info
            case .warning: return .default
            case .error: return .error
            }
        }
        
        var emoji: String {
            switch self {
            case .debug: return "🔍"
            case .info: return "✅"
            case .warning: return "⚠️"
            case .error: return "❌"
            }
        }
    }
    
    // MARK: - 日志方法
    
    /// Debug 日志（仅在 Debug 模式下输出）
    static func debug(_ message: String, category: String = "App") {
        #if DEBUG
        let log = OSLog(subsystem: subsystem, category: category)
        os_log("%{public}@", log: log, type: .debug, "\(Level.debug.emoji) \(message)")
        #endif
    }
    
    /// Info 日志（仅在 Debug 模式下输出）
    static func info(_ message: String, category: String = "App") {
        #if DEBUG
        let log = OSLog(subsystem: subsystem, category: category)
        os_log("%{public}@", log: log, type: .info, "\(Level.info.emoji) \(message)")
        #endif
    }
    
    /// Warning 日志（仅在 Debug 模式下输出）
    static func warning(_ message: String, category: String = "App") {
        #if DEBUG
        let log = OSLog(subsystem: subsystem, category: category)
        os_log("%{public}@", log: log, type: .default, "\(Level.warning.emoji) \(message)")
        #endif
    }
    
    /// Error 日志（始终输出，但使用 OSLog）
    static func error(_ message: String, category: String = "App") {
        let log = OSLog(subsystem: subsystem, category: category)
        os_log("%{public}@", log: log, type: .error, "\(Level.error.emoji) \(message)")
    }
    
    /// 错误日志（带 Error 对象）
    static func error(_ error: Error, category: String = "App") {
        let message = error.localizedDescription
        let log = OSLog(subsystem: subsystem, category: category)
        os_log("%{public}@", log: log, type: .error, "\(Level.error.emoji) \(message)")
    }
}
