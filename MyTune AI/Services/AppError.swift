import Foundation

/// 应用级错误枚举
enum AppError: LocalizedError {
    case networkError(String)
    case authenticationError(String)
    case quotaExceeded(String)
    case songGenerationFailed(String)
    case cancellationFailed(String)
    case unknown(String)
    
    var errorDescription: String? {
        switch self {
        case .networkError(let message):
            return "Network error: \(message)"
        case .authenticationError(let message):
            return "Authentication error: \(message)"
        case .quotaExceeded(let message):
            return "Quota exceeded: \(message)"
        case .songGenerationFailed(let message):
            return "Song generation failed: \(message)"
        case .cancellationFailed(let message):
            return "Cancellation failed: \(message)"
        case .unknown(let message):
            return "Unknown error: \(message)"
        }
    }
    
    var userFriendlyMessage: String {
        switch self {
        case .networkError:
            return "I'm having trouble connecting. Could you check your internet for me?"
        case .authenticationError:
            return "I need to know you first. Please sign in."
        case .quotaExceeded:
            return "You've reached your limit for today. I'll be ready again tomorrow."
        case .songGenerationFailed:
            return "I couldn't create your song this time. Let's try again?"
        case .cancellationFailed:
            return "I couldn't cancel the generation. It may have already started."
        case .unknown:
            return "Something unexpected happened. Please try again."
        }
    }
}
