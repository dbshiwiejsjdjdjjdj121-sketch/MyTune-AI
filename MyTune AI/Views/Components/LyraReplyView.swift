import SwiftUI

/// Lyra 的共情回复转场视图
struct LyraReplyView: View {
    let empatheticReply: String
    @State private var showPlayer = false
    let onTransitionComplete: () -> Void
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                // Lyra 头像/图标
                Image(systemName: "heart.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.pink.opacity(0.8))
                    .symbolEffect(.pulse, options: .repeating)
                
                // 共情回复文本
                Text(empatheticReply)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineSpacing(8)
                    .padding(.horizontal, 32)
                    .opacity(showPlayer ? 0 : 1)
                    .scaleEffect(showPlayer ? 0.9 : 1.0)
            }
        }
        .onAppear {
            // 3 秒后淡入播放器
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                withAnimation(.easeInOut(duration: 0.8)) {
                    showPlayer = true
                }
                // 延迟调用完成回调，确保动画完成
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    onTransitionComplete()
                }
            }
        }
    }
}
