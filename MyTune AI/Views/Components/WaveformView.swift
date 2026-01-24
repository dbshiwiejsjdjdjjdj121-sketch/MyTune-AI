import SwiftUI

struct WaveformView: View {
    let audioLevel: Float
    let isActive: Bool
    
    var body: some View {
        GeometryReader { geometry in
            let barCount = 20
            let barWidth = geometry.size.width / CGFloat(barCount * 2 - 1)
            let maxHeight = geometry.size.height
            
            HStack(spacing: barWidth) {
                ForEach(0..<barCount, id: \.self) { index in
                    // ✅ 使用 PhaseAnimator 实现脉冲动画
                    PhaseAnimator([0.0, 1.0, 0.0]) { phase in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                LinearGradient(
                                    colors: [.purple, .pink, .blue],
                                    startPoint: .bottom,
                                    endPoint: .top
                                )
                            )
                            .frame(width: barWidth)
                            .frame(height: barHeight(
                                for: index,
                                audioLevel: audioLevel,
                                isActive: isActive,
                                phase: phase
                            ))
                            .opacity(isActive ? 1.0 : 0.3)
                    } animation: { _ in
                        .spring(response: 0.3, dampingFraction: 0.6)
                    }
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: audioLevel)
    }
    
    private func barHeight(
        for index: Int,
        audioLevel: Float,
        isActive: Bool,
        phase: Double
    ) -> CGFloat {
        guard isActive else { return 4 }
        
        // Create wave pattern based on audio level, index, and phase
        let baseLevel = CGFloat(audioLevel)
        let waveOffset = sin(CGFloat(index) * 0.5) * 0.3
        let pulseEffect = phase * 0.2  // 脉冲效果
        let height = max(4, min(60, (baseLevel + waveOffset + pulseEffect) * 60))
        
        return height
    }
}
