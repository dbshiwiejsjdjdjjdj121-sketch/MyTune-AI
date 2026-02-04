import SwiftUI

struct SongCardView: View {
    let song: Song
    /// 是否已下载（由父视图从 downloadedIds Set 传入，避免卡片内磁盘 I/O）
    let isDownloaded: Bool
    let onDelete: () -> Void
    let onPlay: () -> Void
    let onDownloadComplete: (() -> Void)?  // 下载完成后父视图调用 markSongDownloaded，无需整表重载
    /// 用户选择「分享视频」时由父视图执行（父视图负责 loading 与合成）
    var onShareVideo: (() -> Void)? = nil
    
    @State private var audioPlayerService = AudioPlayerService.shared
    @State private var breathingOpacity: Double = 0.6
    @State private var isDraggingProgress: Bool = false  // ✅ 拖拽锁定状态
    @State private var draggedProgress: Double = 0.0  // ✅ 拖拽时的本地进度值（避免与计时器冲突）
    @State private var showMoreButton = false  // ✅ 三点按钮显示状态
    @State private var isDownloading = false  // ✅ 下载状态
    @State private var showShareChoice = false
    
    private var isCurrentlyPlaying: Bool {
        audioPlayerService.isPlaying && audioPlayerService.currentSongId == song.id
    }
    
    private var isPending: Bool {
        song.status == .pending || song.status == .processing
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 标题和元数据区域
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(song.title ?? L10n.Common.defaultSongTitle)
                        .font(.title3)
                        .bold()
                        .foregroundColor(.white)
                    Text(song.genre ?? "—")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
                Spacer()
                
                // ✅ 本地/云端状态标识（使用传入的 isDownloaded，不读 song.isDownloaded）
                if song.status == .completed {
                    if isDownloaded {
                        // 本地文件：显示对勾图标
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.title3)
                    } else {
                        // 云端文件：显示云朵图标（可点击下载）
                        Button {
                            // 触觉反馈
                            let impact = UIImpactFeedbackGenerator(style: .light)
                            impact.impactOccurred()
                            
                            // 触发下载
                            Task {
                                isDownloading = true
                                defer { isDownloading = false }
                                
                                do {
                                    try await LibraryService.shared.downloadSongOnDemand(song)
                                    Logger.info("Song downloaded successfully: \(song.id)", category: "SongCardView")
                                    // 通知父视图刷新（更新 isDownloaded 状态）
                                    onDownloadComplete?()
                                } catch {
                                    Logger.error("Failed to download song: \(error.localizedDescription)", category: "SongCardView")
                                }
                            }
                        } label: {
                            Group {
                                if isDownloading {
                                    ProgressView()
                                        .tint(.blue)
                                        .scaleEffect(0.8)
                                } else {
                                    Image(systemName: "icloud")
                                        .foregroundColor(.blue.opacity(0.7))
                                }
                            }
                            .font(.title3)
                        }
                        .buttonStyle(.plain)
                        .disabled(isDownloading)
                    }
                }
            }
            .padding()
            
            // 播放区域（渐变背景，点击可播放）
            Button(action: onPlay) {
                RoundedRectangle(cornerRadius: 15)
                    .fill(
                        LinearGradient(
                            colors: isCurrentlyPlaying
                                ? [.purple.opacity(0.5), .pink.opacity(0.5)]
                                : [.blue.opacity(0.3), .purple.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 120)
                    .overlay {
                        if isCurrentlyPlaying {
                            // 播放中：显示波形动画
                            VStack(spacing: 12) {
                                WaveformBarsView(isActive: true)
                                PlayButton(
                                    songId: song.id,
                                    isDownloaded: isDownloaded,
                                    isCurrentlyPlaying: true
                                )
                            }
                        } else {
                            // 未播放：显示播放按钮
                            PlayButton(
                                songId: song.id,
                                isDownloaded: isDownloaded,
                                isCurrentlyPlaying: false
                            )
                        }
                    }
            }
            // ✅ 移除禁用：允许点击播放来触发自动下载（AudioPlayerService 会自动处理）
            .buttonStyle(.plain)
            
            // ✅ 播放进度条（仅在播放时显示，移出 Button 避免手势冲突）
            if isCurrentlyPlaying {
                VStack(spacing: 4) {
                    // 播放进度条（可拖拽，带滑块指示器）
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            // 背景轨道
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.white.opacity(0.2))
                                .frame(height: 2)
                            
                            // 播放进度（渐变）
                            RoundedRectangle(cornerRadius: 2)
                                .fill(
                                    LinearGradient(
                                        colors: [.purple, .pink],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(
                                    width: geometry.size.width * (isDraggingProgress ? draggedProgress : audioPlayerService.playbackProgress),
                                    height: 2
                                )
                            
                            // ✅ 滑块指示器（圆形小点）
                            Circle()
                                .fill(Color.white)
                                .frame(width: 12, height: 12)
                                .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                                .offset(
                                    x: geometry.size.width * (isDraggingProgress ? draggedProgress : audioPlayerService.playbackProgress) - 6,  // ✅ 居中：滑块宽度的一半
                                    y: 0
                                )
                        }
                        .contentShape(Rectangle())  // ✅ 使整个区域可交互
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    // ✅ 标记正在拖拽，并更新本地进度值（不更新服务端，避免与计时器冲突）
                                    isDraggingProgress = true
                                    draggedProgress = max(0, min(1, value.location.x / geometry.size.width))
                                }
                                .onEnded { value in
                                    // ✅ 拖拽结束，执行跳转并重置状态
                                    let progress = max(0, min(1, value.location.x / geometry.size.width))
                                    audioPlayerService.seek(to: progress)
                                    isDraggingProgress = false
                                    draggedProgress = 0.0
                                }
                        )
                    }
                    .frame(height: 16)  // ✅ 增加高度以便拖拽
                    
                    // 时间显示
                    HStack {
                        // ✅ 拖拽时显示拖拽位置对应的时间，否则显示当前播放时间
                        Text(formatTime(
                            isDraggingProgress
                                ? (audioPlayerService.duration * draggedProgress)
                                : audioPlayerService.currentTime
                        ))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                        Spacer()
                        Text(formatTime(audioPlayerService.duration))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .padding(.horizontal, 12)
                }
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.2))
            }
        }
        .background(Color.white.opacity(0.05))
        .cornerRadius(20)
        .opacity(isPending ? breathingOpacity : 1.0)  // 呼吸效果（仅 pending 状态）
        .overlay {
            // 播放中的边框高亮
            if isCurrentlyPlaying {
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.purple.opacity(0.5), lineWidth: 2)
            }
            
            // Pending 状态的提示
            if isPending {
                VStack {
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: "music.note")
                            .foregroundColor(.purple.opacity(0.7))
                            .font(.caption)
                        Text(L10n.SongCard.pendingMessage)
                            .font(.caption)
                            .foregroundColor(.purple.opacity(0.7))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.5))
                    .cornerRadius(8)
                    .padding(.bottom, 8)
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // ✅ 智能显示的三点按钮（仅在已完成且已下载时显示）
            if song.status == .completed && isDownloaded {
                Button {
                    // 触觉反馈
                    let impact = UIImpactFeedbackGenerator(style: .light)
                    impact.impactOccurred()
                    
                    // 显示分享菜单
                    showShareChoice = true
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(showMoreButton ? 0.8 : 0.35))
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(.ultraThinMaterial)
                                .opacity(showMoreButton ? 0.9 : 0.5)
                        )
                }
                .padding(10)
                .opacity(showMoreButton ? 1.0 : 0.6)
                .animation(.easeInOut(duration: 0.2), value: showMoreButton)
            }
        }
        .onTapGesture {
            // 点击卡片其他区域时，如果三点按钮可见，让它更明显
            if song.status == .completed && isDownloaded {
                withAnimation {
                    showMoreButton = true
                }
                // 1 秒后恢复半透明
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    withAnimation {
                        showMoreButton = false
                    }
                }
            }
        }
        .confirmationDialog(L10n.Common.shareSong, isPresented: $showShareChoice, titleVisibility: .visible) {
            Button(L10n.Common.shareOptionAudio) {
                shareSong()
            }
            Button(L10n.Common.shareOptionVideo) {
                onShareVideo?()
            }
            Button(L10n.Common.cancel, role: .cancel) {}
        }
        .contextMenu {
            contextMenuItems()
        }
        .onAppear {
            // 呼吸动画（仅 pending 状态）
            if isPending {
                withAnimation(
                    Animation.easeInOut(duration: 2.0)
                        .repeatForever(autoreverses: true)
                ) {
                    breathingOpacity = 0.3
                }
            }
        }
    }
    
    // ✅ 格式化时间辅助方法
    private func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite && time >= 0 else { return "0:00" }
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    // ✅ 统一的上下文菜单项
    @ViewBuilder
    private func contextMenuItems() -> some View {
        if song.status == .completed {
            if isDownloaded {
                Button {
                    let impact = UIImpactFeedbackGenerator(style: .light)
                    impact.impactOccurred()
                    showShareChoice = true
                } label: {
                    Label(L10n.Common.shareSong, systemImage: "square.and.arrow.up")
                }
            }
            
            Button(role: .destructive) {
                // 触觉反馈
                let impact = UIImpactFeedbackGenerator(style: .medium)
                impact.impactOccurred()
                
                onDelete()
            } label: {
                Label(L10n.Common.delete, systemImage: "trash")
            }
        }
    }
    
    private func shareSong() {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootViewController = windowScene.windows.first?.rootViewController else { return }
        var topViewController = rootViewController
        while let presented = topViewController.presentedViewController {
            topViewController = presented
        }
        ShareService.shared.shareSong(song, from: topViewController)
    }
    
}
