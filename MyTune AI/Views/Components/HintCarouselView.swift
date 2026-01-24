import SwiftUI

struct HintCarouselView: View {
    @State private var currentHintIndex = 0
    @State private var opacity: Double = 0
    
    private let hints: [String] = [
        "Tell me about a memory you never want to forget...",
        "A one-of-a-kind melody, exclusively for you",
        "I'll compose a song that exists nowhere else in the world",
        "How are you feeling tonight, really?",
        "Want to send a song to a friend?",
        "What's making you smile today?"
    ]
    
    var body: some View {
        Text(hints[currentHintIndex])
            .font(.system(size: 15, weight: .regular))
            .foregroundColor(.white.opacity(0.7))
            .multilineTextAlignment(.center)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 40)
            .opacity(opacity)
            .onAppear {
                startCarousel()
            }
    }
    
    private func startCarousel() {
        // 初始淡入
        withAnimation(.easeIn(duration: 1.0)) {
            opacity = 1.0
        }
        
        // 定时切换提示
        Timer.scheduledTimer(withTimeInterval: 6.0, repeats: true) { _ in
            withAnimation(.easeOut(duration: 1.0)) {
                opacity = 0
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                currentHintIndex = (currentHintIndex + 1) % hints.count
                
                withAnimation(.easeIn(duration: 1.0)) {
                    opacity = 1.0
                }
            }
        }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        HintCarouselView()
    }
}
