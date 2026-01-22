import SwiftUI

struct SongCardView: View {
    let song: Song
    let onDelete: () -> Void
    let onExport: () -> Void
    let onPlay: () -> Void
    
    @State private var audioPlayerService = AudioPlayerService.shared
    @State private var breathingOpacity: Double = 0.6
    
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
                    Text(song.title ?? "A New Soulful Melody")
                        .font(.title3)
                        .bold()
                        .foregroundColor(.white)
                    Text(song.genre ?? "—")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                }
                Spacer()
                
                // 下载成功的小标识
                if song.isDownloaded {
                    Image(systemName: "music.note")
                        .foregroundColor(.blue)
                        .font(.title3)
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
                                    isDownloaded: song.isDownloaded,
                                    isCurrentlyPlaying: true
                                )
                            }
                        } else {
                            // 未播放：显示播放按钮
                            PlayButton(
                                songId: song.id,
                                isDownloaded: song.isDownloaded,
                                isCurrentlyPlaying: false
                            )
                        }
                    }
            }
            .disabled(!song.isDownloaded && song.status == .completed)  // pending/processing 状态也可以显示（虽然不能播放）
            .buttonStyle(.plain)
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
                        Text("I'm finding the right melody for your words...")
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
}
