//
//  ShareService.swift
//  MyTune AI
//
//  Created by Cursor on 2026/1/22.
//

import SwiftUI
import UIKit
import LinkPresentation

// MARK: - Audio Activity Item Source

/// 自定义的 UIActivityItemSource，用于提供音频文件的元数据
/// 让分享卡片显示更美观的预览（标题、艺术家、图标等）
class AudioActivityItemSource: NSObject, UIActivityItemSource {
    let fileURL: URL
    let songTitle: String
    let songGenre: String?
    
    init(fileURL: URL, songTitle: String, songGenre: String?) {
        self.fileURL = fileURL
        self.songTitle = songTitle
        self.songGenre = songGenre
        super.init()
    }
    
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        return fileURL
    }
    
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        return fileURL
    }
    
    @MainActor
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        
        // 设置标题（包含艺术家信息，让标题更丰富）
        // 格式：歌曲标题 • Lyra [风格]（如果有风格）
        if let genre = songGenre, !genre.isEmpty {
            metadata.title = "\(songTitle) • Lyra (\(genre))"
        } else {
            metadata.title = "\(songTitle) • Lyra"
        }
        
        metadata.originalURL = fileURL
        
        // 设置图标（尝试使用 App Icon，如果失败则使用系统图标）
        if let appIcon = UIImage(named: "AppIcon") {
            let imageProvider = NSItemProvider(object: appIcon)
            metadata.imageProvider = imageProvider
        } else if let systemIcon = UIImage(systemName: "music.note.circle.fill") {
            // 使用系统图标作为后备
            let imageProvider = NSItemProvider(object: systemIcon)
            metadata.imageProvider = imageProvider
        }
        
        return metadata
    }
}

// MARK: - Share Service

@MainActor
class ShareService {
    static let shared = ShareService()
    
    private init() {}
    
    /// 分享歌曲文件（使用 iOS 原生 Share Sheet）
    /// - Parameters:
    ///   - song: 要分享的歌曲
    ///   - viewController: 用于展示 Share Sheet 的 ViewController
    func shareSong(_ song: Song, from viewController: UIViewController) {
        // 1. 检查文件是否已下载
        guard song.isDownloaded else {
            print("⚠️ Song \(song.id) is not downloaded locally")
            return
        }
        
        // 2. 获取本地文件 URL
        guard let fileURL = LibraryService.shared.getLocalSongURL(songId: song.id) else {
            print("❌ Failed to get local file URL for song \(song.id)")
            return
        }
        
        // 3. 构建文件名（使用歌曲标题，如果没有则使用 songId）
        let fileName = song.title ?? "Lyra's Song"
        let sanitizedFileName = fileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "*", with: "-")
            .replacingOccurrences(of: "?", with: "-")
            .replacingOccurrences(of: "\"", with: "-")
            .replacingOccurrences(of: "<", with: "-")
            .replacingOccurrences(of: ">", with: "-")
            .replacingOccurrences(of: "|", with: "-")
        
        // 4. 创建临时文件副本（使用正确的文件名）
        let tempDirectory = FileManager.default.temporaryDirectory
        let fileExtension = fileURL.pathExtension
        let tempFileURL = tempDirectory.appendingPathComponent("\(sanitizedFileName).\(fileExtension)")
        
        do {
            // 复制文件到临时目录（使用正确的文件名）
            if FileManager.default.fileExists(atPath: tempFileURL.path) {
                try FileManager.default.removeItem(at: tempFileURL)
            }
            try FileManager.default.copyItem(at: fileURL, to: tempFileURL)
            
            // 5. 创建自定义的 Activity Item Source（提供 LinkPresentation 元数据）
            let itemSource = AudioActivityItemSource(
                fileURL: tempFileURL,
                songTitle: sanitizedFileName,
                songGenre: song.genre
            )
            
            // 6. 创建 UIActivityViewController（使用自定义的 ItemSource）
            let activityVC = UIActivityViewController(
                activityItems: [itemSource],
                applicationActivities: nil
            )
            
            // 7. 配置 iPad 支持（如果适用）
            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = viewController.view
                popover.sourceRect = CGRect(x: viewController.view.bounds.midX, 
                                          y: viewController.view.bounds.midY, 
                                          width: 0, height: 0)
                popover.permittedArrowDirections = []
            }
            
            // 8. 显示 Share Sheet
            viewController.present(activityVC, animated: true)
            
            // 9. 分享完成后清理临时文件（延迟执行，确保分享完成）
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                try? FileManager.default.removeItem(at: tempFileURL)
            }
            
        } catch {
            print("❌ Failed to copy file for sharing: \(error)")
        }
    }
    
    /// 分享为视频（MP4）：海报图 + 音频合成，调起系统分享；分享结束后删除临时文件
    func shareSongAsVideo(song: Song, posterImage: UIImage, from viewController: UIViewController) async throws {
        guard song.isDownloaded else {
            print("⚠️ Song \(song.id) is not downloaded locally")
            return
        }
        guard let audioURL = LibraryService.shared.getLocalSongURL(songId: song.id) else {
            print("❌ Failed to get local audio URL for song \(song.id)")
            return
        }
        
        let mp4URL = try await ShareVideoGenerator.generate(posterImage: posterImage, audioURL: audioURL)
        
        let activityVC = UIActivityViewController(
            activityItems: [mp4URL],
            applicationActivities: nil
        )
        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = viewController.view
            popover.sourceRect = CGRect(x: viewController.view.bounds.midX, y: viewController.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        activityVC.completionWithItemsHandler = { _, _, _, _ in
            try? FileManager.default.removeItem(at: mp4URL)
        }
        viewController.present(activityVC, animated: true)
    }
}
