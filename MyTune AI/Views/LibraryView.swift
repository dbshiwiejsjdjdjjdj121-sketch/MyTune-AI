import SwiftUI

struct LibraryView: View {
    @State private var viewModel = LibraryViewModel()
    @State private var showingShareSheet = false
    @State private var shareURL: URL?
    @State private var shareChoiceSong: Song? = nil
    @State private var shareVideoLoading = false
    @State private var errorBannerVisible = true
    @State private var audioPlayerService = AudioPlayerService.shared
    @State private var showLyricsCard: Bool = false
    @State private var lyricsCardOffset: CGFloat = 0
    @State private var lyricsCardHeight: CGFloat = 120
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if viewModel.isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .tint(.white)
                        Text(L10n.Library.loadingMessage)
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                } else if viewModel.songs.isEmpty {
                    VStack(spacing: 24) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 48))
                            .foregroundColor(.gray.opacity(0.6))
                        
                        Text(L10n.Library.emptyTitle)
                            .font(.title2)
                            .foregroundColor(.white)
                        
                        Text(L10n.Library.emptySubtitle)
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        
                        // ✅ 空状态下的错误提示（优雅的卡片样式）
                        if let errorMessage = viewModel.errorMessage {
                            HStack(spacing: 12) {
                                Image(systemName: "wifi.slash")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.white.opacity(0.7))
                                    .frame(width: 28, height: 28)
                                    .background(
                                        Circle()
                                            .fill(Color.orange.opacity(0.2))
                                    )
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.Library.connectionIssue)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                    
                                    Text(errorMessage)
                                        .font(.system(size: 12, weight: .regular))
                                        .foregroundColor(.white.opacity(0.7))
                                        .lineLimit(2)
                                }
                                
                                Spacer()
                                
                                Button {
                                    Task {
                                        await viewModel.loadSongs()
                                    }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 28, height: 28)
                                        .background(
                                            Circle()
                                                .fill(Color.white.opacity(0.15))
                                        )
                                }
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(.ultraThinMaterial)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                    )
                            )
                            .padding(.horizontal, 32)
                            .padding(.top, 8)
                        }
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 20) {
                            // ✅ 网络错误卡片（内联样式，符合 iOS 设计规范）
                            if let errorMessage = viewModel.errorMessage, errorBannerVisible {
                                HStack(spacing: 12) {
                                    Image(systemName: "wifi.slash")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundColor(.white.opacity(0.7))
                                        .frame(width: 32, height: 32)
                                        .background(
                                            Circle()
                                                .fill(Color.orange.opacity(0.2))
                                        )
                                    
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(L10n.Library.unableToConnect)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(.white)
                                        
                                        Text(errorMessage)
                                            .font(.system(size: 13, weight: .regular))
                                            .foregroundColor(.white.opacity(0.7))
                                            .lineLimit(2)
                                    }
                                    
                                    Spacer()
                                    
                                    Button {
                                        Task {
                                            await viewModel.loadSongs()
                                        }
                                    } label: {
                                        Image(systemName: "arrow.clockwise")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.white)
                                            .frame(width: 32, height: 32)
                                            .background(
                                                Circle()
                                                    .fill(Color.white.opacity(0.15))
                                            )
                                    }
                                    
                                    Button {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            errorBannerVisible = false
                                        }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.white.opacity(0.5))
                                    }
                                }
                                .padding(16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(.ultraThinMaterial)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16)
                                                .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                        )
                                )
                                .padding(.horizontal, 16)
                                .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            
                            // 歌曲列表
                            ForEach(viewModel.songs) { song in
                                SwipeContainer(
                                    itemId: song.id,
                                    activeSwipeId: $viewModel.activeSwipeId,
                                    onDelete: {
                                        Task {
                                            await viewModel.deleteSong(song)
                                        }
                                    },
                                    onShare: {
                                        shareChoiceSong = song
                                    }
                                ) {
                                    SongCardView(
                                        song: song,
                                        isDownloaded: viewModel.downloadedIds.contains(song.id),
                                        onDelete: {
                                            Task {
                                                await viewModel.deleteSong(song)
                                            }
                                        },
                                        onPlay: {
                                            Task {
                                                await viewModel.playSong(song)
                                            }
                                        },
                                        onDownloadComplete: {
                                            viewModel.markSongDownloaded(song.id)
                                        },
                                        onShareVideo: {
                                            startShareVideo(song)
                                        }
                                    )
                                }
                            }
                        }
                        .padding(.vertical)
                    }
                }
            }
            // ✅ 底部歌词卡片（仅在播放时显示，不遮挡歌曲列表）
            .overlay(alignment: .bottom) {
                if let currentSong = viewModel.songs.first(where: { 
                    audioPlayerService.isPlaying && audioPlayerService.currentSongId == $0.id 
                }), currentSong.status == .completed {
                    LyricsCardView(
                        song: currentSong,
                        isExpanded: $showLyricsCard,
                        offset: $lyricsCardOffset,
                        height: $lyricsCardHeight
                    )
                    .offset(y: lyricsCardOffset)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: showLyricsCard)
                    .onAppear {
                        // ✅ 当开始播放时，自动显示歌词卡片（收起状态）
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            showLyricsCard = false
                            lyricsCardHeight = 120
                        }
                    }
                }
            }
            // ✅ 显示本地兜底提示和播放错误提示（优雅的 Banner 样式）
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    // 本地兜底提示（如果使用了本地数据）
                    if viewModel.isUsingLocalFallback && !viewModel.songs.isEmpty {
                        HStack(spacing: 10) {
                            Image(systemName: "wifi.slash")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white.opacity(0.8))
                            
                            Text(L10n.Library.localFallbackMessage)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(2)
                            
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    
                    // 播放错误提示
                    if let errorMessage = viewModel.playbackErrorMessage {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.orange.opacity(0.9))
                            
                            Text(errorMessage)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundColor(.white.opacity(0.9))
                                .lineLimit(2)
                            
                            Spacer()
                            
                            Button {
                                viewModel.playbackErrorMessage = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.white.opacity(0.6))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                                )
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    
                    Spacer()
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: viewModel.playbackErrorMessage)
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: viewModel.isUsingLocalFallback)
            }
            .confirmationDialog(L10n.Common.shareSong, isPresented: Binding(
                get: { shareChoiceSong != nil },
                set: { if !$0 { shareChoiceSong = nil } }
            ), titleVisibility: .visible) {
                if let song = shareChoiceSong {
                    Button(L10n.Common.shareOptionAudio) {
                        shareChoiceSong = nil
                        exportMP3(song)
                    }
                    Button(L10n.Common.shareOptionVideo) {
                        let s = song
                        shareChoiceSong = nil
                        startShareVideo(s)
                    }
                }
                Button(L10n.Common.cancel, role: .cancel) {
                    shareChoiceSong = nil
                }
            }
            .overlay {
                if shareVideoLoading {
                    ZStack {
                        Color.black.opacity(0.7)
                            .ignoresSafeArea()
                        VStack(spacing: 20) {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(1.2)
                            Text(L10n.Common.shareVideoPreparing)
                                .font(.system(size: 17, weight: .medium, design: .serif))
                                .foregroundColor(.white.opacity(0.95))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 40)
                        }
                    }
                }
            }
            .navigationTitle(L10n.Library.ourGallery)
            .task {
                await viewModel.loadSongs()
            }
            .refreshable {
                // ✅ 刷新时重置错误横幅可见性
                errorBannerVisible = true
                await viewModel.loadSongs()
            }
            .onChange(of: viewModel.errorMessage) { oldValue, newValue in
                // ✅ 当错误消息变化时，重置横幅可见性
                if newValue != nil {
                    errorBannerVisible = true
                    // ✅ 5 秒后自动隐藏（可选）
                    Task {
                        try? await Task.sleep(nanoseconds: 5_000_000_000) // 5 秒
                        if viewModel.errorMessage == newValue { // 确保错误消息没有变化
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                errorBannerVisible = false
                            }
                        }
                    }
                } else {
                    errorBannerVisible = false
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                if let url = shareURL {
                    ShareSheet(activityItems: [url])
                }
            }
        }
    }
    
    // MARK: - Share options (Audio / Video)
    
    private func startShareVideo(_ song: Song) {
        shareVideoLoading = true
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootViewController = windowScene.windows.first?.rootViewController else {
            shareVideoLoading = false
            return
        }
        var topViewController = rootViewController
        while let presented = topViewController.presentedViewController {
            topViewController = presented
        }
        let posterImage: UIImage? = {
            let view = SharePosterCardView(song: song)
            let renderer = ImageRenderer(content: view)
            renderer.proposedSize = .init(width: 1080, height: 1920)
            return renderer.uiImage
        }()
        guard let image = posterImage else {
            shareVideoLoading = false
            return
        }
        Task {
            do {
                try await ShareService.shared.shareSongAsVideo(song: song, posterImage: image, from: topViewController)
            } catch {
                print("❌ Share video failed: \(error)")
            }
            await MainActor.run {
                shareVideoLoading = false
            }
        }
    }
    
    // MARK: - Export MP3 (使用新的 ShareService)
    
    private func exportMP3(_ song: Song) {
        // ✅ 使用新的 ShareService，支持文件名优化
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootViewController = windowScene.windows.first?.rootViewController else {
            print("❌ Failed to get root view controller for sharing")
            return
        }
        
        // 找到最顶层的 ViewController
        var topViewController = rootViewController
        while let presented = topViewController.presentedViewController {
            topViewController = presented
        }
        
        // ✅ 记录分享事件
        AnalyticsService.shared.logSongShared(songId: song.id)
        
        // 调用 ShareService
        ShareService.shared.shareSong(song, from: topViewController)
    }
}

// MARK: - Share Sheet Wrapper

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
        return controller
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

