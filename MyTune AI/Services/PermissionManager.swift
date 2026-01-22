import Foundation
import AVFoundation
import UIKit

// MARK: - Permission Manager

/// 專門管理應用權限的服務類
/// 遵循 Apple HIG 最佳實踐，提供清晰的權限狀態管理
@MainActor
final class PermissionManager {
    static let shared = PermissionManager()
    
    private init() {}
    
    // MARK: - Microphone Permission Status
    
    enum MicrophoneStatus {
        case notDetermined  // 尚未請求
        case granted        // 已授權
        case denied         // 被拒絕
    }
    
    /// 獲取當前麥克風權限狀態
    func microphoneStatus() -> MicrophoneStatus {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .undetermined:
            return .notDetermined
        case .granted:
            return .granted
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }
    
    /// 請求麥克風權限
    /// - Returns: 是否授權
    func requestMicrophone() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
    
    /// 打開系統設置頁面
    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
