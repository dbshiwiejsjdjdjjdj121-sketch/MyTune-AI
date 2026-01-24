import SwiftUI

/// Lyra 的休息室 - 当每日配额用尽时的静谧界面
struct LyraRestingView: View {
    @Binding var selectedTab: Int  // 用于跳转到 Gallery
    
    @State private var particles: [RestingParticle] = []
    @State private var hasAppeared = false
    
    var body: some View {
        ZStack {
            // ✅ 极致深色背景 + 渐变（与 ComposingView 保持一致）
            LinearGradient(
                colors: [
                    Color(red: 0.01, green: 0.01, blue: 0.06),  // 更深的蓝
                    Color(red: 0.03, green: 0.03, blue: 0.12),
                    Color(red: 0.05, green: 0.05, blue: 0.18),
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // ✅ 星尘背景层（更稀疏、更精致）
            ForEach(particles) { particle in
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                .white.opacity(particle.opacity),
                                .blue.opacity(particle.opacity * 0.3),
                                .purple.opacity(particle.opacity * 0.2),
                                .clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: particle.size
                        )
                    )
                    .frame(width: particle.size * 2, height: particle.size * 2)
                    .position(particle.position)
                    .blur(radius: 0.5)
            }
            
            // ✅ 毛玻璃效果层
            Color.black.opacity(0.15)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            
            VStack(spacing: 40) {
                Spacer()
                
                // ✅ The Resting Orb（深蓝色 + 微弱紫色，慢速呼吸）
                ZStack {
                    // 最外层：深蓝色深空感（极慢的液体变形）
                    PhaseAnimator([0.0, 0.25, 0.5, 0.75, 1.0]) { phase in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.blue.opacity(0.25),
                                        Color.purple.opacity(0.15),
                                        Color.blue.opacity(0.1),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 60,
                                    endRadius: 200
                                )
                            )
                            .frame(width: 400, height: 400)
                            .blur(radius: 50)
                            // ✅ 极慢的液体变形（呼吸感）
                            .scaleEffect(
                                x: 1.0 + sin(phase * .pi * 2) * 0.03,
                                y: 1.0 + cos(phase * .pi * 2) * 0.03
                            )
                            // ✅ 极慢的不规则位移
                            .offset(
                                x: sin(phase * .pi * 4) * 15,
                                y: cos(phase * .pi * 3) * 12
                            )
                            .opacity(0.5 + sin(phase * .pi * 2) * 0.1)
                            .rotationEffect(.degrees(phase * 360 * 0.1))
                    } animation: { _ in
                        .easeInOut(duration: 6.0).repeatForever(autoreverses: false)
                    }
                    
                    // 中间层：紫罗兰色（反向极慢变形）
                    PhaseAnimator([0.0, 0.25, 0.5, 0.75, 1.0]) { phase in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.purple.opacity(0.3),
                                        Color.blue.opacity(0.2),
                                        Color.purple.opacity(0.15),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 40,
                                    endRadius: 160
                                )
                            )
                            .frame(width: 320, height: 320)
                            .blur(radius: 30)
                            // ✅ 反向极慢变形
                            .scaleEffect(
                                x: 1.0 - sin(phase * .pi * 2) * 0.025,
                                y: 1.0 - cos(phase * .pi * 2) * 0.025
                            )
                            .offset(
                                x: -sin(phase * .pi * 4) * 10,
                                y: -cos(phase * .pi * 3) * 8
                            )
                            .opacity(0.6 + cos(phase * .pi * 2) * 0.1)
                            .rotationEffect(.degrees(-phase * 360 * 0.15))
                    } animation: { _ in
                        .easeInOut(duration: 5.0).repeatForever(autoreverses: false)
                    }
                    
                    // 内层核心：月光色（极慢呼吸）
                    PhaseAnimator([0.0, 0.25, 0.5, 0.75, 1.0]) { phase in
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.6),
                                        Color.blue.opacity(0.4),
                                        Color.purple.opacity(0.3),
                                        Color.blue.opacity(0.2)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 240, height: 240)
                            .blur(radius: 25)
                            .shadow(color: .blue.opacity(0.3), radius: 30)
                            // ✅ 极慢呼吸
                            .scaleEffect(
                                x: 0.98 + sin(phase * .pi * 2) * 0.02,
                                y: 0.98 + cos(phase * .pi * 2) * 0.02
                            )
                            .opacity(0.7 + sin(phase * .pi * 4) * 0.1)
                            .rotationEffect(.degrees(phase * 360 * 0.2))
                    } animation: { _ in
                        .easeInOut(duration: 4.0).repeatForever(autoreverses: false)
                    }
                }
                .shadow(color: .blue.opacity(0.5), radius: 100)
                .shadow(color: .purple.opacity(0.3), radius: 60)
                
                // ✅ 第一人称文案
                VStack(spacing: 16) {
                    Text("Lyra is resting.")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                    
                    Text("I've shared 5 melodies with you today. Let's let these songs sink in, and I'll be ready to hear your heart again tomorrow.")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .lineSpacing(6)
                }
                
                // ✅ Visit Gallery 按钮
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selectedTab = 1  // 切换到 Gallery
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 18, weight: .medium))
                        Text("Listen to our memories")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: 280)
                    .frame(height: 56)
                    .background(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
                    .cornerRadius(28)
                }
                .padding(.top, 8)
                
                Spacer()
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            if !hasAppeared {
                hasAppeared = true
                generateParticles()
                // ✅ 进入时轻微触觉反馈
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }
    
    // MARK: - Particles
    
    private func generateParticles() {
        let screenWidth = UIScreen.main.bounds.width
        let screenHeight = UIScreen.main.bounds.height
        
        // ✅ 更稀疏的粒子（20 个，更小）
        particles = (0..<20).map { _ in
            RestingParticle(
                position: CGPoint(
                    x: Double.random(in: 0...screenWidth),
                    y: Double.random(in: 0...screenHeight)
                ),
                size: Double.random(in: 0.8...1.5),  // 更小的粒子
                opacity: Double.random(in: 0.2...0.5)  // 更低的透明度
            )
        }
        
        // 粒子极慢移动动画
        withAnimation(.linear(duration: 30).repeatForever(autoreverses: false)) {
            for i in particles.indices {
                particles[i].position.x += Double.random(in: -30...30)
                particles[i].position.y += Double.random(in: -30...30)
            }
        }
    }
}

// MARK: - Resting Particle Model

struct RestingParticle: Identifiable {
    let id = UUID()
    var position: CGPoint
    var size: Double
    var opacity: Double
}
