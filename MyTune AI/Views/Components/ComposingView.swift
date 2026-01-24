import SwiftUI

/// Lyra 的创作空间 - 全屏"思考"状态（增强版：粒子效果 + 动态文案）
struct ComposingView: View {
    @State private var elapsedTime: TimeInterval = 0
    @State private var timer: Timer?
    @State private var particles: [Particle] = []
    @State private var currentMessageIndex = 0
    
    // 动态文案（根据等待时间变化）
    private let messages: [(text: String, subtitle: String, threshold: TimeInterval)] = [
        ("I'm listening to your heart...", "Understanding every word you shared.", 0),
        ("Weaving your story into melody...", "Finding the perfect rhythm for your emotions.", 10),
        ("Lyra is composing...", "Each note is carefully chosen for you.", 20),
        ("Almost there...", "Your song is taking its final shape.", 40),
        ("Just a moment more...", "I'm adding the final touches.", 50)
    ]
    
    private var currentMessage: (text: String, subtitle: String) {
        for i in (0..<messages.count).reversed() {
            if elapsedTime >= messages[i].threshold {
                return (messages[i].text, messages[i].subtitle)
            }
        }
        return (messages[0].text, messages[0].subtitle)
    }
    
    var body: some View {
        ZStack {
            // ✅ 极致深色背景 + 渐变（增强版）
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
            
            // ✅ 粒子背景层（星光效果）
            ForEach(particles) { particle in
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                .white.opacity(particle.opacity),
                                .purple.opacity(particle.opacity * 0.5),
                                .clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: particle.size
                        )
                    )
                    .frame(width: particle.size * 2, height: particle.size * 2)
                    .position(particle.position)
                    .blur(radius: 1)
            }
            
            // ✅ 毛玻璃效果层
            Color.black.opacity(0.15)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            
            VStack(spacing: 40) {
                Spacer()
                
                // ✅ The Thinking Orb（PhaseAnimator 液体变形版 - 高级视觉效果）
                ZStack {
                    // 最外层：深蓝色深空感（液体变形 + 不规则位移）
                    PhaseAnimator([0.0, 0.25, 0.5, 0.75, 1.0]) { phase in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        .blue.opacity(0.3),
                                        .purple.opacity(0.2),
                                        .pink.opacity(0.15),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 60,
                                    endRadius: 200
                                )
                            )
                            .frame(width: 400, height: 400)
                            .blur(radius: 50)
                            // ✅ 液体变形：椭圆缩放（模拟液体流动）
                            .scaleEffect(
                                x: 1.0 + sin(phase * .pi * 2) * 0.15,
                                y: 1.0 + cos(phase * .pi * 2) * 0.15
                            )
                            // ✅ 不规则位移（模拟漂浮感）
                            .offset(
                                x: sin(phase * .pi * 4) * 30,
                                y: cos(phase * .pi * 3) * 25
                            )
                            .opacity(0.6 + sin(phase * .pi * 2) * 0.2)
                            .rotationEffect(.degrees(phase * 360 * 0.3))
                    } animation: { _ in
                        .easeInOut(duration: 5.0).repeatForever(autoreverses: false)
                    }
                    
                    // 中间层：紫罗兰色（反向液体变形）
                    PhaseAnimator([0.0, 0.25, 0.5, 0.75, 1.0]) { phase in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        .purple.opacity(0.5),
                                        .pink.opacity(0.4),
                                        .blue.opacity(0.3),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 40,
                                    endRadius: 160
                                )
                            )
                            .frame(width: 320, height: 320)
                            .blur(radius: 30)
                            // ✅ 反向液体变形（与外层形成对比）
                            .scaleEffect(
                                x: 1.0 - sin(phase * .pi * 2) * 0.12,
                                y: 1.0 - cos(phase * .pi * 2) * 0.12
                            )
                            // ✅ 反向位移
                            .offset(
                                x: -sin(phase * .pi * 4) * 20,
                                y: -cos(phase * .pi * 3) * 18
                            )
                            .opacity(0.7 + cos(phase * .pi * 2) * 0.15)
                            .rotationEffect(.degrees(-phase * 360 * 0.5))
                    } animation: { _ in
                        .easeInOut(duration: 4.0).repeatForever(autoreverses: false)
                    }
                    
                    // 内层核心：亮银色/浅蓝色（快速液体变形）
                    PhaseAnimator([0.0, 0.25, 0.5, 0.75, 1.0]) { phase in
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        .white.opacity(0.9),
                                        .blue.opacity(0.6),
                                        .purple.opacity(0.4),
                                        .pink.opacity(0.3)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 240, height: 240)
                            .blur(radius: 25)
                            .shadow(color: .white.opacity(0.5), radius: 30)
                            // ✅ 核心快速液体变形（更明显的呼吸感）
                            .scaleEffect(
                                x: 0.9 + sin(phase * .pi * 2) * 0.1,
                                y: 0.9 + cos(phase * .pi * 2) * 0.1
                            )
                            .opacity(0.85 + sin(phase * .pi * 4) * 0.1)
                            .rotationEffect(.degrees(phase * 360 * 0.7))
                    } animation: { _ in
                        .easeInOut(duration: 3.0).repeatForever(autoreverses: false)
                    }
                    
                    // ✅ 核心脉冲点（最内层，快速闪烁）
                    PhaseAnimator([0.0, 0.5, 1.0]) { phase in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        .white.opacity(0.95),
                                        .purple.opacity(0.7),
                                        .pink.opacity(0.5),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 5,
                                    endRadius: 50
                                )
                            )
                            .frame(width: 100, height: 100)
                            .blur(radius: 20)
                            .scaleEffect(1.0 + phase * 0.4)  // 1.0 到 1.4（脉冲效果）
                            .opacity(min(1.0, 0.8 + phase * 0.4))  // 0.8 到 1.0（限制最大值）
                    } animation: { _ in
                        .easeInOut(duration: 2.0).repeatForever(autoreverses: true)
                    }
                }
                .shadow(color: .purple.opacity(0.8), radius: 100)
                .shadow(color: .blue.opacity(0.6), radius: 60)
                
                // ✅ 动态文案（根据等待时间变化）
                VStack(spacing: 16) {
                    Text(currentMessage.text)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .transition(.opacity.combined(with: .scale))
                    
                    Text(currentMessage.subtitle)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .lineSpacing(4)
                        .transition(.opacity)
                    
                    // ✅ 时间显示（更优雅的格式）
                    HStack(spacing: 4) {
                        Text("\(Int(elapsedTime))")
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.9))
                            .contentTransition(.numericText())
                        Text("s")
                            .font(.system(size: 32, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .padding(.top, 8)
                }
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: currentMessageIndex)
                
                // ✅ 进度条（增强版：发光效果）
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        // 背景轨道（发光）
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.white.opacity(0.15))
                            .frame(height: 3)
                            .shadow(color: .white.opacity(0.1), radius: 4)
                        
                        // 进度条（渐变 + 发光）
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                LinearGradient(
                                    colors: [.purple, .pink, .blue],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(
                                width: min(geometry.size.width * (elapsedTime / 60.0), geometry.size.width),
                                height: 3
                            )
                            .shadow(color: .purple.opacity(0.8), radius: 8)
                            .shadow(color: .pink.opacity(0.6), radius: 4)
                    }
                }
                .frame(height: 3)
                .padding(.horizontal, 60)
                
                Spacer()
            }
        }
        .onAppear {
            startAnimations()
            startTimer()
            generateParticles()
        }
        .onDisappear {
            stopTimer()
        }
    }
    
    // MARK: - Animations
    
    private func startAnimations() {
        // ✅ PhaseAnimator 会自动管理动画，无需手动启动
        // 保留此方法以防将来需要添加其他动画
    }
    
    // MARK: - Timer
    
    private func startTimer() {
        elapsedTime = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            elapsedTime += 1
            
            // 更新消息索引（如果时间超过阈值）
            let newIndex = messages.lastIndex { elapsedTime >= $0.threshold } ?? 0
            if newIndex != currentMessageIndex {
                currentMessageIndex = newIndex
                // ✅ 消息变化时触觉反馈
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    // MARK: - Particles
    
    private func generateParticles() {
        let screenWidth = UIScreen.main.bounds.width
        let screenHeight = UIScreen.main.bounds.height
        
        particles = (0..<30).map { _ in
            Particle(
                position: CGPoint(
                    x: Double.random(in: 0...screenWidth),
                    y: Double.random(in: 0...screenHeight)
                ),
                size: Double.random(in: 1...3),
                opacity: Double.random(in: 0.3...0.8)
            )
        }
        
        // 粒子缓慢移动动画
        withAnimation(.linear(duration: 20).repeatForever(autoreverses: false)) {
            for i in particles.indices {
                particles[i].position.x += Double.random(in: -50...50)
                particles[i].position.y += Double.random(in: -50...50)
            }
        }
    }
}

// MARK: - Particle Model

struct Particle: Identifiable {
    let id = UUID()
    var position: CGPoint
    var size: Double
    var opacity: Double
}
