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
                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            LinearGradient(
                                colors: [.purple, .pink, .blue],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(width: barWidth)
                        .frame(height: barHeight(for: index, audioLevel: audioLevel, isActive: isActive))
                        .opacity(isActive ? 1.0 : 0.3)
                }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: audioLevel)
    }
    
    private func barHeight(for index: Int, audioLevel: Float, isActive: Bool) -> CGFloat {
        guard isActive else { return 4 }
        
        // Create wave pattern based on audio level and index
        let baseLevel = CGFloat(audioLevel)
        let waveOffset = sin(CGFloat(index) * 0.5) * 0.3
        let height = max(4, min(60, (baseLevel + waveOffset) * 60))
        
        return height
    }
}
