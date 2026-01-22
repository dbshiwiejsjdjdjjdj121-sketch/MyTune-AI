import SwiftUI

/// Lyra 的创作空间 - 全屏"思考"状态（增强版：粒子效果 + 动态文案）
struct ComposingView: View {
    @State private var orbScale: CGFloat = 1.0
    @State private var orbRotation: Double = 0
    @State private var orbOpacity: Double = 0.8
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
                // ✅ 取消按钮（顶部左侧）
                HStack {
                    Button {
                        // TODO: 实现取消逻辑
                        print("取消生成")
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark.circle.fill")
                            Text("Cancel")
                        }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.3))
                        .cornerRadius(20)
                    }
                    .padding(.leading, 24)
                    .padding(.top, 16)
                    
                    Spacer()
                }
                
                Spacer()
                
                // ✅ The Thinking Orb（增强版：多层 + 更流畅动画）
                ZStack {
                    // 外层光晕（最大，慢速旋转）
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    .purple.opacity(0.6),
                                    .pink.opacity(0.4),
                                    .blue.opacity(0.3),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 60,
                                endRadius: 200
                            )
                        )
                        .frame(width: 400, height: 400)
                        .blur(radius: 50)
                        .scaleEffect(orbScale)
                        .opacity(orbOpacity)
                        .rotationEffect(.degrees(orbRotation * 0.3))
                    
                    // 中层流体（中等，中速旋转）
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    .purple.opacity(0.8),
                                    .pink.opacity(0.6),
                                    .blue.opacity(0.4),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 40,
                                endRadius: 160
                            )
                        )
                        .frame(width: 320, height: 320)
                        .blur(radius: 30)
                        .scaleEffect(orbScale * 0.95)
                        .rotationEffect(.degrees(orbRotation))
                        .opacity(orbOpacity * 0.95)
                    
                    // 内层核心（最小，快速旋转）
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    .white.opacity(1.0),
                                    .purple.opacity(0.9),
                                    .pink.opacity(0.7),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 30,
                                endRadius: 120
                            )
                        )
                        .frame(width: 240, height: 240)
                        .blur(radius: 25)
                        .scaleEffect(orbScale * 0.85)
                        .rotationEffect(.degrees(-orbRotation * 0.7))
                        .opacity(orbOpacity)
                    
                    // ✅ 核心脉冲点（新增）
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    .white.opacity(0.9),
                                    .purple.opacity(0.6),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 5,
                                endRadius: 40
                            )
                        )
                        .frame(width: 80, height: 80)
                        .blur(radius: 15)
                        .scaleEffect(orbScale * 1.3)
                        .opacity(orbOpacity * 1.2)
                }
                .shadow(color: .purple.opacity(0.7), radius: 80)
                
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
        // ✅ Orb 呼吸动画（更自然的节奏：2.8 秒周期）
        withAnimation(
            .easeInOut(duration: 2.8)
            .repeatForever(autoreverses: true)
        ) {
            orbScale = 1.25
        }
        
        // ✅ Orb 旋转动画（多层不同速度）
        withAnimation(
            .linear(duration: 20.0)
            .repeatForever(autoreverses: false)
        ) {
            orbRotation = 360
        }
        
        // ✅ Orb 透明度闪烁（更柔和的星云效果：2.2 秒周期）
        withAnimation(
            .easeInOut(duration: 2.2)
            .repeatForever(autoreverses: true)
        ) {
            orbOpacity = 0.5
        }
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
