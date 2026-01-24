import SwiftUI

struct OnboardingView: View {
    // ✅ 接收完成回调
    let onComplete: () -> Void
    
    @State private var currentPage = 0
    
    var body: some View {
        ZStack {
            // 深色渐变背景
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.05, blue: 0.15),
                    Color(red: 0.1, green: 0.05, blue: 0.2)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            TabView(selection: $currentPage) {
                // 卡片 1：遇见 Lyra
                OnboardingCard(
                    title: "Hi, I'm Lyra.",
                    subtitle: "I believe every heart has a song, and every feeling deserves a melody.",
                    orbColors: [.purple, .pink],
                    orbAnimation: .breathing
                )
                .tag(0)
                
                // 卡片 2：我是你的树洞
                OnboardingCard(
                    title: "I'm your musical confidante.",
                    subtitle: "Speak your heart—the joy, the quiet, the heavy. I'm here to listen, and I'll always sing back to you.",
                    orbColors: [.blue, .cyan],
                    orbAnimation: .gentle
                )
                .tag(1)
                
                // 卡片 3：开启旅程
                OnboardingCard(
                    title: "Let's create your soundtrack. Together.",
                    subtitle: "Tap to begin.",
                    orbColors: [.purple, .pink, .blue],
                    orbAnimation: .pulsing,
                    showButton: true,
                    onButtonTap: {
                        // ✅ 调用完成回调
                        onComplete()
                    }
                )
                .tag(2)
            }
            .tabViewStyle(.page)
            .indexViewStyle(.page(backgroundDisplayMode: .always))
        }
    }
}

struct OnboardingCard: View {
    let title: String
    let subtitle: String
    let orbColors: [Color]
    let orbAnimation: OrbAnimation
    var showButton: Bool = false
    var onButtonTap: (() -> Void)? = nil
    
    enum OrbAnimation {
        case breathing
        case gentle
        case pulsing
    }
    
    @State private var orbScale: CGFloat = 1.0
    @State private var orbRotation: Double = 0
    @State private var orbOpacity: Double = 1.0
    
    var body: some View {
        VStack(spacing: 60) {
            Spacer()
            
            // 呼吸的 Orb
            ZStack {
                // 外圈光晕
                Circle()
                    .fill(
                        RadialGradient(
                            colors: orbColors.map { $0.opacity(0.3) },
                            center: .center,
                            startRadius: 20,
                            endRadius: 120
                        )
                    )
                    .frame(width: 240, height: 240)
                    .blur(radius: 20)
                    .opacity(orbOpacity * 0.6)
                
                // 主球体
                Circle()
                    .fill(
                        RadialGradient(
                            colors: orbColors,
                            center: .center,
                            startRadius: 10,
                            endRadius: 80
                        )
                    )
                    .frame(width: 160, height: 160)
                    .scaleEffect(orbScale)
                    .rotationEffect(.degrees(orbRotation))
                    .shadow(color: orbColors.first?.opacity(0.5) ?? .purple, radius: 30, x: 0, y: 0)
            }
            
            // 文字内容
            VStack(spacing: 20) {
                Text(title)
                    .font(.system(size: 32, weight: .light))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                
                Text(subtitle)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundColor(.gray.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 40)
            }
            
            // 按钮（仅最后一张卡片显示）
            if showButton {
                Button(action: {
                    onButtonTap?()
                }) {
                    Text("Meet Lyra")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: 200)
                        .frame(height: 56)
                        .background(
                            LinearGradient(
                                colors: [.purple, .pink, .blue],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(28)
                        .shadow(color: .purple.opacity(0.5), radius: 20, x: 0, y: 10)
                }
                .padding(.top, 20)
            }
            
            Spacer()
        }
        .onAppear {
            startAnimation()
        }
    }
    
    private func startAnimation() {
        switch orbAnimation {
        case .breathing:
            withAnimation(.easeInOut(duration: 4.0).repeatForever(autoreverses: true)) {
                orbScale = 1.15
            }
            withAnimation(.linear(duration: 20).repeatForever(autoreverses: false)) {
                orbRotation = 360
            }
            
        case .gentle:
            withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                orbScale = 1.08
            }
            withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                orbOpacity = 0.8
            }
            
        case .pulsing:
            withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                orbScale = 1.2
            }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                orbOpacity = 0.9
            }
        }
    }
}

#Preview {
    OnboardingView(onComplete: {})
}
