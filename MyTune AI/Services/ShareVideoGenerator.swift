//
//  ShareVideoGenerator.swift
//  MyTune AI
//
//  将静态海报图 + 音频合成为 MP4（1 FPS 视频轨，AAC ≥256kbps）。
//  用于分享到 TikTok/微信/相册等。
//

import AVFoundation
import UIKit

enum ShareVideoGeneratorError: Error {
    case audioAssetLoadFailed
    case audioTrackNotFound
    case writerStartFailed
    case videoWriteFailed
    case exportFailed
}

/// 跨多次 requestMediaDataWhenReady 回调追踪写帧进度，写满后才 markAsFinished
private final class VideoWriteState {
    var currentTime: CMTime
    let durationCM: CMTime
    let frameDuration: CMTime
    let pixelBuffer: CVPixelBuffer
    let adaptor: AVAssetWriterInputPixelBufferAdaptor
    weak var videoInput: AVAssetWriterInput?
    var continuation: CheckedContinuation<Void, Never>?
    
    init(durationCM: CMTime, frameDuration: CMTime, pixelBuffer: CVPixelBuffer, adaptor: AVAssetWriterInputPixelBufferAdaptor, videoInput: AVAssetWriterInput) {
        self.currentTime = CMTime.zero
        self.durationCM = durationCM
        self.frameDuration = frameDuration
        self.pixelBuffer = pixelBuffer
        self.adaptor = adaptor
        self.videoInput = videoInput
    }
}

/// 生成分享用 MP4：海报图按 1 FPS 写满整段时长，音频 AAC 256kbps+
struct ShareVideoGenerator {
    
    private static let videoWidth = 1080
    private static let videoHeight = 1920
    private static let framesPerSecond = 1
    
    /// 合成 MP4，返回临时文件 URL。调用方负责在分享完成后删除。
    static func generate(posterImage: UIImage, audioURL: URL) async throws -> URL {
        let audioAsset = AVURLAsset(url: audioURL)
        let durationSeconds = try await loadDuration(of: audioAsset)
        guard durationSeconds > 0 else { throw ShareVideoGeneratorError.audioAssetLoadFailed }
        
        let tmpDir = FileManager.default.temporaryDirectory
        let videoOnlyURL = tmpDir.appendingPathComponent("lyra_video_\(UUID().uuidString).mov")
        let outputURL = tmpDir.appendingPathComponent("lyra_share_\(UUID().uuidString).mp4")
        
        defer { try? FileManager.default.removeItem(at: videoOnlyURL) }
        
        // 1) 只写视频轨（1 FPS 循环）
        try await writeVideoOnly(posterImage: posterImage, durationSeconds: durationSeconds, outputURL: videoOnlyURL)
        
        // 2) 用 Composition 合并视频 + 音频，导出为 MP4（AAC 256kbps）
        try await mergeVideoAndAudio(videoURL: videoOnlyURL, audioURL: audioURL, outputURL: outputURL)
        
        return outputURL
    }
    
    private static func loadDuration(of asset: AVURLAsset) async throws -> Double {
        let duration = try await asset.load(.duration)
        return CMTimeGetSeconds(duration)
    }
    
    private static func writeVideoOnly(posterImage: UIImage, durationSeconds: Double, outputURL: URL) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        
        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: .mov) else {
            throw ShareVideoGeneratorError.writerStartFailed
        }
        
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Self.videoWidth,
            AVVideoHeightKey: Self.videoHeight,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 200_000]
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = false
        videoInput.mediaTimeScale = 90000
        writer.add(videoInput)
        
        let pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB]
        )
        
        guard let cgImage = posterImage.cgImage,
              let pixelBuffer = cgImage.pixelBuffer(width: Self.videoWidth, height: Self.videoHeight) else {
            throw ShareVideoGeneratorError.videoWriteFailed
        }
        
        writer.startWriting()
        writer.startSession(atSourceTime: CMTime.zero)
        
        let durationCM = CMTime(seconds: durationSeconds, preferredTimescale: 90000)
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(Self.framesPerSecond))
        
        // 状态跨多次 requestMediaDataWhenReady 回调：每次只写「当前可写」的帧，写满再 markAsFinished
        let state = VideoWriteState(
            durationCM: durationCM,
            frameDuration: frameDuration,
            pixelBuffer: pixelBuffer,
            adaptor: pixelBufferAdaptor,
            videoInput: videoInput
        )
        
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            state.continuation = cont
            videoInput.requestMediaDataWhenReady(on: DispatchQueue(label: "video.write")) {
                // 每次回调至多写一帧，避免 encoder 只处理前几帧导致视频过短
                if state.currentTime < state.durationCM && videoInput.isReadyForMoreMediaData {
                    state.adaptor.append(state.pixelBuffer, withPresentationTime: state.currentTime)
                    state.currentTime = CMTimeAdd(state.currentTime, state.frameDuration)
                }
                if state.currentTime >= state.durationCM {
                    state.videoInput?.markAsFinished()
                    state.continuation?.resume()
                    state.continuation = nil
                }
            }
        }
        
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                cont.resume()
            }
        }
        if writer.status == AVAssetWriter.Status.failed {
            throw writer.error ?? ShareVideoGeneratorError.videoWriteFailed
        }
    }
    
    private static func mergeVideoAndAudio(videoURL: URL, audioURL: URL, outputURL: URL) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        
        let composition = AVMutableComposition()
        let videoDuration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        let duration = CMTimeMinimum(videoDuration, audioDuration)
        
        guard let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
              let audioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else {
            throw ShareVideoGeneratorError.audioTrackNotFound
        }
        
        guard let compVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ShareVideoGeneratorError.exportFailed
        }
        
        try compVideoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: videoTrack, at: .zero)
        try compAudioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: audioTrack, at: .zero)
        
        guard let exportSession = AVAssetExportSession(
            asset: composition,
            presetName: AVAssetExportPresetHighestQuality
        ) else { throw ShareVideoGeneratorError.exportFailed }
        
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.audioTimePitchAlgorithm = .lowQualityZeroLatency
        
        await exportSession.export()
        
        if exportSession.status != .completed {
            throw exportSession.error ?? ShareVideoGeneratorError.exportFailed
        }
    }
}

// MARK: - CGImage to CVPixelBuffer

extension CGImage {
    fileprivate func pixelBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32ARGB,
            attrs as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess, let pb = buffer else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(pb),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        )
        ctx?.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pb
    }
}
