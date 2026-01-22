import SwiftUI

struct LibraryView: View {
    @State private var viewModel = LibraryViewModel()
    @State private var showingShareSheet = false
    @State private var shareURL: URL?
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                
                if viewModel.isLoading {
                    VStack(spacing: 16) {
                        ProgressView()
                            .tint(.white)
                        Text("Remembering our shared melodies...")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                    }
                } else if viewModel.songs.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 48))
                            .foregroundColor(.gray.opacity(0.6))
                        Text("Our stage is silent.")
                            .font(.title2)
                            .foregroundColor(.white)
                        Text("Tell me what's on your heart, and I'll sing it back to you.")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        
                        // 显示错误提示（如果有）
                        if let errorMessage = viewModel.errorMessage {
                            Text(errorMessage)
                                .foregroundColor(.orange)
                                .font(.caption)
                                .padding(.top, 8)
                        }
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 20) {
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
                                        exportMP3(song)
                                    }
                                ) {
                                    SongCardView(
                                        song: song,
                                        onDelete: {},  // 不再需要，由 SwipeContainer 处理
                                        onExport: {},  // 不再需要，由 SwipeContainer 处理
                                        onPlay: {
                                            Task {
                                                await viewModel.playSong(song)
                                            }
                                        }
                                    )
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            // 显示本地兜底提示（如果使用了本地数据）
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    if viewModel.isUsingLocalFallback && !viewModel.songs.isEmpty {
                        HStack {
                            Image(systemName: "wifi.slash")
                                .foregroundColor(.orange)
                            Text("I'm a bit out of reach right now, but I've kept your favorites safe here.")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(8)
                        .padding(.top, 8)
                    }
                    
                    // 播放错误提示
                    if let errorMessage = viewModel.playbackErrorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundColor(.orange)
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    
                    Spacer()
                }
                .animation(.spring(), value: viewModel.playbackErrorMessage)
            }
            .navigationTitle("Our Gallery")
            .task {
                await viewModel.loadSongs()
            }
            .refreshable {
                await viewModel.loadSongs()
            }
            .sheet(isPresented: $showingShareSheet) {
                if let url = shareURL {
                    ShareSheet(activityItems: [url])
                }
            }
        }
    }
    
    // MARK: - Export MP3
    
    private func exportMP3(_ song: Song) {
        guard let url = LibraryService.shared.getExportURL(for: song) else {
            print("❌ Song not downloaded locally")
            return
        }
        shareURL = url
        showingShareSheet = true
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

