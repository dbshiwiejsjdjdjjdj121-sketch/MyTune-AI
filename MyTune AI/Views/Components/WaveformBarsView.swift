import SwiftUI

/// 简单的波形条动画（播放时显示）
struct WaveformBarsView: View {
    let isActive: Bool
    @State private var animationPhase: CGFloat = 0
    
    private let barCount = 5
    private let barWidth: CGFloat = 3
    private let barSpacing: CGFloat = 4
    private let maxHeight: CGFloat = 30
    
    var body: some View {
        HStack(spacing: barSpacing) {
            ForEach(0..<barCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.white.opacity(0.7))
                    .frame(width: barWidth, height: barHeight(for: index))
                    .animation(
                        .easeInOut(duration: 0.5)
                        .repeatForever(autoreverses: true)
                        .delay(Double(index) * 0.1),
                        value: animationPhase
                    )
            }
        }
        .frame(height: maxHeight)
        .onAppear {
            if isActive {
                startAnimation()
            }
        }
        .onChange(of: isActive) { _, newValue in
            if newValue {
                startAnimation()
            } else {
                stopAnimation()
            }
        }
    }
    
    private func barHeight(for index: Int) -> CGFloat {
        guard isActive else { return 4 }
        
        // 每个条的高度基于 index 和 animationPhase 计算
        let baseHeight: CGFloat = [8, 12, 20, 15, 10][index]
        let variation = sin(animationPhase + Double(index) * 0.5) * 8
        return max(4, min(maxHeight, baseHeight + variation))
    }
    
    private func startAnimation() {
        withAnimation {
            animationPhase = .pi * 2
        }
    }
    
    private func stopAnimation() {
        withAnimation {
            animationPhase = 0
        }
    }
}
