//
//  ClassicalGramophoneView.swift
//  MyTune AI
//
//  高级感留声机：同心圆沟槽、动态高光、金属唱臂软着陆、中心圆标歌名。
//  旋转采用 TimelineView + 33 RPM，暂停时保留角度；尊重 reduce motion。
//

import SwiftUI

/// 留声机主视图：转盘 + 唱臂，支持可选歌名显示在中心圆标
struct ClassicalGramophoneView: View {
    let isPlaying: Bool
    var songTitle: String? = nil
    
    /// 33 RPM 转一圈所需秒数
    private static let rotationPeriod: Double = 60.0 / 33.0
    
    @State private var accumulatedAngle: Double = 0
    @State private var rotationStartTime: Date?
    @State private var tonearmAngle: Double = -28
    
    private var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
    }
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            // 1. 底盘阴影（景深）
            Circle()
                .fill(Color.black.opacity(0.35))
                .frame(width: 280, height: 280)
                .blur(radius: 20)
                .offset(y: 14)
            
            // 2. 黑胶转盘（沟槽 + 高光 + 中心标，旋转由 TimelineView 或 accumulatedAngle 驱动）
            VinylDiscView(
                isPlaying: isPlaying,
                reduceMotion: reduceMotion,
                accumulatedAngle: accumulatedAngle,
                rotationStartTime: rotationStartTime,
                rotationPeriod: Self.rotationPeriod,
                songTitle: songTitle
            )
            
            // 3. 唱臂（金属质感 + 软着陆动画）
            TonearmView(angle: tonearmAngle)
                .offset(x: 44, y: -52)
        }
        .frame(width: 260, height: 260)
        .onChange(of: isPlaying) { _, newValue in
            if reduceMotion {
                tonearmAngle = newValue ? 12 : -28
            } else {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    tonearmAngle = newValue ? 12 : -28
                }
            }
            if newValue {
                rotationStartTime = Date()
            } else {
                if let start = rotationStartTime {
                    let elapsed = Date().timeIntervalSince(start)
                    accumulatedAngle += (elapsed / Self.rotationPeriod) * 360
                    rotationStartTime = nil
                }
            }
        }
        .onAppear {
            tonearmAngle = isPlaying ? 12 : -28
            if isPlaying {
                rotationStartTime = Date()
            }
        }
    }
}

// MARK: - 黑胶圆盘（沟槽、高光、中心标、中心孔）
private struct VinylDiscView: View {
    let isPlaying: Bool
    let reduceMotion: Bool
    let accumulatedAngle: Double
    let rotationStartTime: Date?
    let rotationPeriod: Double
    var songTitle: String?
    
    private func currentAngle(at date: Date) -> Double {
        guard let start = rotationStartTime else { return accumulatedAngle }
        return accumulatedAngle + (date.timeIntervalSince(start) / rotationPeriod) * 360
    }
    
    var body: some View {
        Group {
            if isPlaying && !reduceMotion {
                TimelineView(.animation) { context in
                    discContent(angle: currentAngle(at: context.date))
                }
            } else {
                discContent(angle: accumulatedAngle)
            }
        }
        .frame(width: 240, height: 240)
    }
    
    private func discContent(angle: Double) -> some View {
        ZStack {
            // 黑胶主体
            Circle()
                .fill(Color(white: 0.08))
                .frame(width: 240, height: 240)
                .overlay(Circle().stroke(Color.white.opacity(0.06), lineWidth: 1))
            
            // 同心圆沟槽（约 40 环，从内到外避开中心标）
            ForEach(0..<40, id: \.self) { i in
                let r = CGFloat(52 + (i * 4))
                Circle()
                    .stroke(Color.white.opacity(0.05), lineWidth: 0.6)
                    .frame(width: r * 2, height: r * 2)
            }
            
            // 11 点钟方向高光（随盘旋转）
            AngularGradient(
                colors: [
                    .clear,
                    .white.opacity(0.1),
                    .clear,
                    .white.opacity(0.06),
                    .clear
                ],
                center: .center
            )
            .clipShape(Circle())
            .frame(width: 240, height: 240)
            .rotationEffect(.degrees(-20))
            
            // 中心圆标（反向旋转保持水平）
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.28), Color(white: 0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 88, height: 88)
                
                if let title = songTitle, !title.isEmpty {
                    Text(title)
                        .font(.system(size: 11, weight: .medium, design: .serif))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(width: 70)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(.white.opacity(0.75))
                }
                
                Circle()
                    .stroke(Color.black.opacity(0.5), lineWidth: 3)
                    .frame(width: 88, height: 88)
            }
            .rotationEffect(.degrees(-angle))
            
            // 中心圆孔
            Circle()
                .fill(Color.black)
                .frame(width: 10, height: 10)
        }
        .rotationEffect(.degrees(angle))
        .frame(width: 240, height: 240)
    }
}

// MARK: - 唱臂（底座 + 金属臂管 + 唱头，以顶部为支点旋转）
private struct TonearmView: View {
    let angle: Double
    
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // 底座
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.5), Color(white: 0.2)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 42, height: 42)
                    .shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 2)
                
                // 臂管 + 唱头
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(white: 0.85),
                                    Color(white: 0.6),
                                    Color(white: 0.45)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 6, height: 120)
                    
                    // 唱头
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(white: 0.22))
                        .frame(width: 16, height: 24)
                        .overlay(
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color(white: 0.5))
                                .frame(width: 1.5, height: 8)
                                .offset(y: 6),
                            alignment: .top
                        )
                        .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 1)
                }
                .rotationEffect(.degrees(angle), anchor: .top)
                .offset(y: 8)
            }
        }
        .frame(width: 120, height: 180)
    }
}

#Preview {
    ZStack {
        Color(white: 0.12).ignoresSafeArea()
        ClassicalGramophoneView(isPlaying: true, songTitle: "Hello Lyra")
    }
    .preferredColorScheme(.dark)
}
