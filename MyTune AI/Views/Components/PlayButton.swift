import SwiftUI

/// 播放/暂停按钮组件（根据 AudioPlayerService 状态自动切换）
struct PlayButton: View {
    let songId: String
    let isDownloaded: Bool
    let isCurrentlyPlaying: Bool
    
    var body: some View {
        Image(systemName: isCurrentlyPlaying ? "pause.fill" : "play.fill")
            .font(.largeTitle)
            .foregroundColor(.white.opacity(0.9))
            .frame(width: 60, height: 60)
            .background(
                Circle()
                    .fill(Color.white.opacity(isCurrentlyPlaying ? 0.3 : 0.2))
            )
            .opacity(isDownloaded ? 1.0 : 0.5)
    }
}
