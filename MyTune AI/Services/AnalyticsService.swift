import Foundation
import FirebaseAnalytics
import FirebaseCrashlytics
import FirebasePerformance

/// 分析和监控服务
@MainActor
final class AnalyticsService {
    static let shared = AnalyticsService()
    
    private init() {
        // ✅ Crashlytics 默认已启用，无需手动设置
        // 注意：新版本的 Firebase Crashlytics 已移除 setCrashCollectionEnabled API
    }
    
    // MARK: - Event Tracking
    
    /// 记录事件
    func logEvent(_ name: String, parameters: [String: Any]? = nil) {
        Analytics.logEvent(name, parameters: parameters)
        print("📊 [Analytics] Event: \(name), Parameters: \(parameters ?? [:])")
    }
    
    // MARK: - User Properties
    
    /// 设置用户属性
    func setUserProperty(_ value: String?, forName name: String) {
        Analytics.setUserProperty(value, forName: name)
    }
    
    /// 设置用户 ID
    func setUserId(_ userId: String?) {
        Analytics.setUserID(userId)
        if let userId = userId {
            Crashlytics.crashlytics().setUserID(userId)
        }
    }
    
    // MARK: - Key Events
    
    /// 录制开始
    func logRecordingStarted() {
        logEvent("recording_started")
    }
    
    /// 录制完成
    func logRecordingCompleted(duration: TimeInterval) {
        logEvent("recording_completed", parameters: [
            "duration_seconds": duration
        ])
    }
    
    /// 歌曲生成开始
    func logSongGenerationStarted(songId: String) {
        logEvent("song_generation_started", parameters: [
            "song_id": songId
        ])
    }
    
    /// 歌曲生成完成
    func logSongGenerationCompleted(songId: String, duration: TimeInterval) {
        logEvent("song_generation_completed", parameters: [
            "song_id": songId,
            "generation_duration_seconds": duration
        ])
    }
    
    /// 歌曲生成失败
    func logSongGenerationFailed(songId: String, error: String) {
        logEvent("song_generation_failed", parameters: [
            "song_id": songId,
            "error": error
        ])
    }
    
    /// 播放开始
    func logPlaybackStarted(songId: String, isOffline: Bool) {
        logEvent("playback_started", parameters: [
            "song_id": songId,
            "is_offline": isOffline
        ])
    }
    
    /// 播放完成
    func logPlaybackCompleted(songId: String, duration: TimeInterval) {
        logEvent("playback_completed", parameters: [
            "song_id": songId,
            "playback_duration_seconds": duration
        ])
    }
    
    /// 订阅开始
    func logSubscriptionStarted(tier: String, price: Double) {
        logEvent("subscription_started", parameters: [
            "tier": tier,
            "price": price
        ])
    }
    
    /// 订阅恢复
    func logSubscriptionRestored(tier: String) {
        logEvent("subscription_restored", parameters: [
            "tier": tier
        ])
    }
    
    /// 歌曲下载
    func logSongDownloaded(songId: String, fileSize: Int64) {
        logEvent("song_downloaded", parameters: [
            "song_id": songId,
            "file_size_bytes": fileSize
        ])
    }
    
    /// 歌曲分享
    func logSongShared(songId: String) {
        logEvent("song_shared", parameters: [
            "song_id": songId
        ])
    }
    
    /// 账户删除
    func logAccountDeleted() {
        logEvent("account_deleted")
    }
    
    // MARK: - Crash Reporting
    
    /// 记录非致命错误
    func recordError(_ error: Error, userInfo: [String: Any]? = nil) {
        let nsError = error as NSError
        // ✅ 新版本 API：recordError 已重命名为 record
        Crashlytics.crashlytics().record(error: nsError, userInfo: userInfo)
        print("🚨 [Crashlytics] Error recorded: \(error.localizedDescription)")
    }
    
    /// 设置自定义日志
    func setCustomValue(_ value: Any, forKey key: String) {
        Crashlytics.crashlytics().setCustomValue(value, forKey: key)
    }
    
    // MARK: - Performance Monitoring
    
    /// 开始性能追踪
    /// 返回 Firebase Performance Trace 对象，可以直接使用
    func startTrace(_ traceName: String) -> Trace? {
        return Performance.startTrace(name: traceName)
    }
    
    /// 停止性能追踪
    func stopTrace(_ trace: Trace) {
        trace.stop()
    }
    
    /// 增加指标值
    func incrementMetric(_ trace: Trace, metricName: String, by value: Int64 = 1) {
        trace.incrementMetric(metricName, by: value)
    }
    
    /// 设置指标值
    func setMetric(_ trace: Trace, metricName: String, value: Int64) {
        trace.setValue(value, forMetric: metricName)
    }
}
