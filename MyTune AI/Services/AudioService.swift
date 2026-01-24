import Foundation
import AVFoundation

// MARK: - Audio Recording Error

enum AudioRecordingError: LocalizedError {
    case permissionDenied
    case recordingFailed
    case fileNotFound
    case invalidFormat
    case sessionInterrupted
    
    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Microphone permission is required to record audio."
        case .recordingFailed:
            return "Recording failed. Please try again."
        case .fileNotFound:
            return "Recorded file not found."
        case .invalidFormat:
            return "Invalid audio format."
        case .sessionInterrupted:
            return "Recording was interrupted."
        }
    }
}

// MARK: - Audio Service

@MainActor
@Observable
final class AudioService {
    static let shared = AudioService()
    
    // Recording state
    private(set) var isRecording = false
    private(set) var recordingDuration: TimeInterval = 0
    private(set) var audioLevel: Float = 0.0
    
    // ✅ 录音开始时间戳（用于计算实际录音时长，避免切换页面后重置）
    private var recordingStartTime: Date?
    
    // Constants
    private let maxRecordingDuration: TimeInterval = 60.0
    private let audioFormat = "wav"  // ✅ 使用 WAV 格式（musicgen-melody 要求）
    
    // Audio components
    private var audioRecorder: AVAudioRecorder?
    private var audioSession: AVAudioSession = AVAudioSession.sharedInstance()
    private var monitorTask: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?
    
    // File management
    private var currentRecordingURL: URL?
    
    private init() {
        setupInterruptionObserver()
    }
    
    // MARK: - Permission
    
    func requestPermission() async -> Bool {
        switch audioSession.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                audioSession.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }
    
    var hasPermission: Bool {
        audioSession.recordPermission == .granted
    }
    
    // MARK: - Recording
    
    func startRecording() async throws {
        // Check permission
        guard await requestPermission() else {
            throw AudioRecordingError.permissionDenied
        }
        
        // Configure audio session
        try audioSession.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
        )
        try audioSession.setActive(true)
        
        // Create recording URL
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileName = "recording_\(UUID().uuidString).\(audioFormat)"
        let recordingURL = documentsPath.appendingPathComponent(fileName)
        currentRecordingURL = recordingURL
        
        // ✅ Audio settings for .wav format (Linear PCM)
        // ✅ 符合 musicgen-melody 模型要求：WAV/FLAC，单声道，32000 Hz
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),  // ✅ PCM 格式 = WAV
            AVSampleRateKey: 32000.0,                    // ✅ musicgen-melody 推荐采样率
            AVNumberOfChannelsKey: 1,                    // ✅ 单声道（musicgen 要求）
            AVLinearPCMBitDepthKey: 16,                  // ✅ 16-bit
            AVLinearPCMIsFloatKey: false,                // ✅ 整数编码
            AVLinearPCMIsBigEndianKey: false,            // ✅ 小端序
            AVLinearPCMIsNonInterleaved: false
        ]
        
        // Create recorder
        audioRecorder = try AVAudioRecorder(url: recordingURL, settings: settings)
        audioRecorder?.isMeteringEnabled = true
        audioRecorder?.prepareToRecord()
        
        // Start recording
        guard audioRecorder?.record() == true else {
            throw AudioRecordingError.recordingFailed
        }
        
        isRecording = true
        recordingStartTime = Date()  // ✅ 记录录音开始时间戳
        recordingDuration = 0
        
        // Start monitoring task (only for meters and duration updates)
        startMonitoringTask()
    }
    
    func stopRecording() async throws -> URL {
        guard isRecording, let recorder = audioRecorder else {
            throw AudioRecordingError.recordingFailed
        }
        
        // ✅ 在停止前，最后一次更新时长（确保最终时长准确）
        if let startTime = recordingStartTime {
            recordingDuration = Date().timeIntervalSince(startTime)
        }
        
        // Cancel monitoring task
        monitorTask?.cancel()
        monitorTask = nil
        
        // Stop recording
        recorder.stop()
        
        // Deactivate audio session (with proper error handling)
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        
        isRecording = false
        audioLevel = 0.0
        recordingStartTime = nil  // ✅ 清除开始时间
        
        // Verify file exists
        guard let url = currentRecordingURL,
              FileManager.default.fileExists(atPath: url.path) else {
            throw AudioRecordingError.fileNotFound
        }
        
        let finalURL = url
        currentRecordingURL = nil
        
        return finalURL
    }
    
    // MARK: - Monitoring Task (Only for meters and duration updates)
    
    private func startMonitoringTask() {
        monitorTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            
            while !Task.isCancelled && self.isRecording {
                // Update meters and level
                if let recorder = self.audioRecorder {
                    recorder.updateMeters()
                    let level = pow(10, recorder.averagePower(forChannel: 0) / 20)
                    self.audioLevel = max(0.0, min(1.0, level))
                }
                
                // ✅ 使用时间差计算录音时长（而不是累加），确保切换页面后仍能正确显示
                if let startTime = self.recordingStartTime {
                    self.recordingDuration = Date().timeIntervalSince(startTime)
                }
                
                // Sleep for 0.05 seconds
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }
    
    // MARK: - Interruption Handling
    
    private func setupInterruptionObserver() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self,
                  let userInfo = notification.userInfo,
                  let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
                return
            }
            
            if type == .began && self.isRecording {
                // Interruption began - stop recording silently
                // The ViewModel will handle the state change
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    try? await self.stopRecording()
                }
            }
        }
    }
    
    // MARK: - Cleanup
    
    /// Cleanup resources. This method is called explicitly when needed (e.g., in stopRecording).
    /// Note: AudioService is a singleton and typically won't be deallocated, so we don't need cleanup in deinit.
    func cleanup() {
        monitorTask?.cancel()
        monitorTask = nil
        
        if isRecording {
            audioRecorder?.stop()
            try? audioSession.setActive(false)
        }
        
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }
        
        audioRecorder = nil
        currentRecordingURL = nil
        isRecording = false
        recordingDuration = 0
        recordingStartTime = nil  // ✅ 清除开始时间
        audioLevel = 0.0
    }
}
