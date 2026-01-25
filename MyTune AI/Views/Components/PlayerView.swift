import SwiftUI
import AVFoundation
import Combine

/// Lyra 的沉浸式播放界面 - 全屏流体美学 + 逐字歌词同步
struct PlayerView: View {
    let song: Song
    let onClose: () -> Void  // ✅ 关闭回调
    
    @State private var audioPlayerService = AudioPlayerService.shared
    @State private var currentLyricLine: Song.LyricsLine?
    @State private var highlightedWordIndex: Int = -1
    @State private var lyricLines: [Song.LyricsLine] = []
    @State private var timerCancellable: AnyCancellable?
    @State private var dragOffset: CGFloat = 0  // ✅ 用于下滑关闭手势
    @State private var isDraggingProgress: Bool = false  // ✅ 用于跟踪是否正在拖拽进度条
    @State private var draggedProgress: Double = 0.0  // ✅ 拖拽时的本地进度值（避免与计时器冲突）
    
    // ✅ 动态背景状态
    @State private var ambientOffset1: CGSize = CGSize(width: 0, height: 0)
    @State private var ambientOffset2: CGSize = CGSize(width: 0, height: 0)
    @State private var ambientOpacity1: Double = 0.15
    @State private var ambientOpacity2: Double = 0.12
    
    // ✅ 播放按钮呼吸效果
    @State private var playButtonScale: CGFloat = 1.0
    
    var body: some View {
        ZStack {
            // ✅ 1. 动态流体背景（最底层）
            ZStack {
                // 基础深色渐变
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.05, blue: 0.15),  // Midnight Blue
                        Color(red: 0.1, green: 0.05, blue: 0.2),   // Deep Purple
                        Color.black
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                
                // ✅ 第一团光晕（深紫）
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.purple.opacity(ambientOpacity1),
                                Color.purple.opacity(0)
                            ],
                            center: .center,
                            startRadius: 50,
                            endRadius: 200
                        )
                    )
                    .frame(width: 400, height: 400)
                    .offset(ambientOffset1)
                    .blur(radius: 60)
                
                // ✅ 第二团光晕（靛蓝）
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.blue.opacity(ambientOpacity2),
                                Color.blue.opacity(0)
                            ],
                            center: .center,
                            startRadius: 50,
                            endRadius: 200
                        )
                    )
                    .frame(width: 350, height: 350)
                    .offset(ambientOffset2)
                    .blur(radius: 50)
            }
            .ignoresSafeArea()
            .onAppear {
                startAmbientAnimation()
            }
            
            // ✅ 毛玻璃效果层
            Color.black.opacity(0.3)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            
            // ✅ 全屏容器化：确保占据全屏高度
            VStack(spacing: 0) {
                // 1. 顶部操作栏 (Cancel) - 改为图标圆扣样式，更符合 iOS 设计规范
                HStack {
                    Spacer()
                    
                    Button {
                        closePlayer()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white.opacity(0.9))
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 2)  // ✅ 增加阴影，提升浮空感
                    }
                    .padding(.trailing, 20)
                    .padding(.top, 50)  // ✅ 使用安全区高度
                    .zIndex(1000)  // ✅ 提高 z-index，确保在最上层
                    .highPriorityGesture(  // ✅ 仅在按钮上应用高优先级手势
                        TapGesture()
                            .onEnded {
                                closePlayer()
                            }
                    )
                }
                .padding(.bottom, 20)
                
                // 2. 顶部弹性空间 (权重 1) - 让内容垂直居中
                Spacer()
                
                // 3. 核心内容区 (播放器 + 歌词)
                VStack(spacing: 40) {
                    // ✅ 2. 元数据信息（歌曲标题和流派）
                    VStack(spacing: 6) {
                        Text(song.title ?? "A New Soulful Melody")
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        
                        if let genre = song.genre {
                            Text(genre)
                                .font(.system(size: 14, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.5))
                        }
                    }
                    .padding(.horizontal, 40)
                    
                    // ✅ 播放/暂停按钮（带呼吸光晕）
                    Button {
                        Task {
                            if audioPlayerService.isPlaying {
                                audioPlayerService.pause()
                            } else {
                                try? await audioPlayerService.play(song: song)
                            }
                        }
                    } label: {
                        ZStack {
                            // ✅ 呼吸光晕（多层）
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            Color.purple.opacity(0.3),
                                            Color.pink.opacity(0.2),
                                            Color.clear
                                        ],
                                        center: .center,
                                        startRadius: 30,
                                        endRadius: 80
                                    )
                                )
                                .frame(width: 160, height: 160)
                                .scaleEffect(playButtonScale)
                                .blur(radius: 20)
                            
                            Image(systemName: audioPlayerService.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 80, weight: .light))
                                .foregroundColor(.white)
                                .shadow(color: .purple.opacity(0.6), radius: 30)
                        }
                    }
                    .onAppear {
                        startPlayButtonBreathing()
                    }
                    
                    // ✅ 3. 进度条和时间显示（更精致，更细，半透明白色轨道）
                    VStack(spacing: 12) {
                        // 缓冲进度（半透明）
                        if audioPlayerService.isBuffering {
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(Color.gray.opacity(0.2))
                                        .frame(height: 2)
                                    
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(Color.white.opacity(0.3))
                                        .frame(width: geometry.size.width * audioPlayerService.bufferingProgress, height: 2)
                                }
                            }
                            .frame(height: 2)
                        }
                        
                        // 播放进度条（细且精致，支持拖拽）
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // ✅ 背景轨道（半透明白）
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(Color.white.opacity(0.15))
                                    .frame(height: 2)
                                
                                // 播放进度（渐变）
                                // ✅ 关键修复：拖拽时使用 draggedProgress，否则使用 playbackProgress
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(
                                        LinearGradient(
                                            colors: [.purple, .pink],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(
                                        width: geometry.size.width * (isDraggingProgress ? draggedProgress : audioPlayerService.playbackProgress),
                                        height: 2
                                    )
                            }
                            .contentShape(Rectangle())  // ✅ 使整个区域可交互
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        // ✅ 标记正在拖拽，并更新本地进度值（不更新服务端，避免与计时器冲突）
                                        isDraggingProgress = true
                                        draggedProgress = max(0, min(1, value.location.x / geometry.size.width))
                                    }
                                    .onEnded { value in
                                        // ✅ 拖拽结束，执行跳转并重置状态
                                        let progress = max(0, min(1, value.location.x / geometry.size.width))
                                        audioPlayerService.seek(to: progress)
                                        isDraggingProgress = false
                                        draggedProgress = 0.0
                                    }
                            )
                        }
                        .frame(height: 20)  // ✅ 增加高度以便拖拽（视觉上仍然是2，但交互区域更大）
                        
                        // 时间显示
                        HStack {
                            // ✅ 拖拽时显示拖拽位置对应的时间，否则显示当前播放时间
                            Text(formatTime(
                                isDraggingProgress
                                    ? (audioPlayerService.duration * draggedProgress)
                                    : audioPlayerService.currentTime
                            ))
                                .font(.system(size: 14, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.7))
                            Spacer()
                            Text(formatTime(audioPlayerService.duration))
                                .font(.system(size: 14, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 40)
                    
                    // ✅ 4. 歌词显示区域（沉浸式，行间距 1.5 倍，单行聚焦 + 逐字染色）
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                // 上一行（模糊 + 低透明度）
                                if let previousLine = getPreviousLine() {
                                    lyricLineView(line: previousLine, isActive: false, isPrevious: true)
                                        .id("previous")
                                        .frame(minHeight: 80)  // ✅ 固定最小高度，防止重叠
                                        .padding(.bottom, 60)  // ✅ 行间距 1.5 倍（40 * 1.5 = 60）
                                }
                                
                                // 当前行（聚焦，大字体）
                                if let currentLine = currentLyricLine {
                                    lyricLineView(line: currentLine, isActive: true, isPrevious: false)
                                        .id("current")
                                        .frame(minHeight: 120)  // ✅ 固定最小高度，确保足够空间
                                        .padding(.vertical, 60)  // ✅ 足够的垂直间距，防止重叠
                                } else if audioPlayerService.isDownloading {
                                    // ✅ 下载中状态
                                    VStack(spacing: 12) {
                                        ProgressView()
                                            .tint(.white)
                                            .scaleEffect(1.2)
                                        Text("Lyra is fetching this memory for you...")
                                            .font(.system(size: 20, weight: .medium))
                                            .foregroundColor(.white.opacity(0.7))
                                    }
                                    .id("downloading")
                                    .frame(minHeight: 120)
                                    .padding(.vertical, 60)
                                } else if !lyricLines.isEmpty {
                                    // ✅ 直接显示第一行歌词，而不是显示提示
                                    if let firstLine = lyricLines.first {
                                        lyricLineView(line: firstLine, isActive: false, isPrevious: false)
                                            .id("first")
                                            .frame(minHeight: 120)
                                            .padding(.vertical, 60)
                                            .opacity(0.5)  // 半透明，表示还未开始
                                    }
                                }
                                
                                // 下一行（模糊 + 低透明度）
                                if let nextLine = getNextLine() {
                                    lyricLineView(line: nextLine, isActive: false, isPrevious: false)
                                        .id("next")
                                        .frame(minHeight: 80)  // ✅ 固定最小高度，防止重叠
                                        .padding(.top, 60)  // ✅ 行间距 1.5 倍
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 32)
                        }
                        .frame(height: 250)  // ✅ 固定最大高度，防止无限拉长
                        .onChange(of: currentLyricLine?.text) { _, _ in
                            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                                proxy.scrollTo("current", anchor: .center)
                            }
                        }
                    }
                }
                
                // 4. 底部弹性空间 (权重 1.2 - 稍微大一点点，让内容略微偏上，视觉更平衡)
                Spacer()
                    .frame(minHeight: 0)  // ✅ 允许收缩，但优先分配空间
                
                // 5. 底部安全留白
                Color.clear
                    .frame(height: 60)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)  // ✅ 确保占据全屏
        }
        .offset(y: dragOffset)  // ✅ 下滑关闭手势
        .gesture(
            DragGesture(minimumDistance: 10)  // ✅ 保持最小距离，避免误触
                .onChanged { value in
                    // ✅ 如果正在拖拽进度条，不响应下滑手势
                    guard !isDraggingProgress else { return }
                    // ✅ 移除全局排除区域，让整个屏幕都可以下滑关闭
                    // 只允许向下滑动
                    if value.translation.height > 0 {
                        dragOffset = value.translation.height
                    }
                }
                .onEnded { value in
                    // ✅ 如果正在拖拽进度条，不响应下滑手势
                    guard !isDraggingProgress else { return }
                    // ✅ 移除全局排除区域检查，按钮的高优先级手势会处理按钮区域的点击
                    // 如果下滑超过 100 点，关闭播放器
                    if value.translation.height > 100 {
                        closePlayer()
                    } else {
                        // 否则回弹
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                    }
                }
        )
        .onAppear {
            loadLyrics()
            startLyricTracking()
            // 自动开始播放
            Task {
                try? await audioPlayerService.play(song: song)
            }
        }
        .onDisappear {
            stopLyricTracking()
        }
    }
    
    // MARK: - Lyric Line View (增强版：发光效果 + 模糊)
    
    /// 歌词行视图（支持逐字染色 + 发光效果）
    @ViewBuilder
    private func lyricLineView(line: Song.LyricsLine, isActive: Bool, isPrevious: Bool) -> some View {
        if let words = line.words, !words.isEmpty {
            // ✅ 逐字染色效果（Magic）
            FlowLayout(spacing: 8) {
                ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                    Text(word.text)
                        .font(.system(
                            size: isActive ? 32 : (isPrevious ? 20 : 24),
                            weight: isActive ? .bold : .medium,
                            design: .default
                        ))
                        .foregroundColor(
                            isActive && isWordActive(word)
                                ? .white  // ✅ 当前唱到的单词：纯白色
                                : (isActive ? .white.opacity(0.3) : .white.opacity(0.2))  // ✅ 未唱到的单词：半透明
                        )
                        // ✅ 当前单词发光效果
                        .shadow(
                            color: isActive && isWordActive(word)
                                ? .white.opacity(0.5)
                                : .clear,
                            radius: 10
                        )
                        .fixedSize(horizontal: false, vertical: true)  // ✅ 自动换行，不挤压
                        .animation(.easeInOut(duration: 0.15), value: highlightedWordIndex)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .opacity(isActive ? 1.0 : (isPrevious ? 0.2 : 0.2))  // ✅ 淡化上下文
            // ✅ 非当前行增加模糊
            .blur(radius: isActive ? 0 : 2)
        } else {
            // 如果没有单词时间戳，显示整行
            Text(line.text)
                .font(.system(
                    size: isActive ? 32 : (isPrevious ? 20 : 24),
                    weight: isActive ? .bold : .medium
                ))
                .foregroundColor(isActive ? .white : .white.opacity(isPrevious ? 0.2 : 0.2))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)  // ✅ 自动换行
                .frame(maxWidth: .infinity)
                .opacity(isActive ? 1.0 : (isPrevious ? 0.2 : 0.2))
                // ✅ 非当前行增加模糊
                .blur(radius: isActive ? 0 : 2)
        }
    }
    
    // MARK: - 动画方法
    
    // ✅ 动态背景动画
    private func startAmbientAnimation() {
        // 第一团光晕：缓慢移动
        withAnimation(
            .easeInOut(duration: 8.0)
            .repeatForever(autoreverses: true)
        ) {
            ambientOffset1 = CGSize(width: 100, height: 80)
            ambientOpacity1 = 0.25
        }
        
        // 第二团光晕：反向移动
        withAnimation(
            .easeInOut(duration: 10.0)
            .repeatForever(autoreverses: true)
        ) {
            ambientOffset2 = CGSize(width: -80, height: -100)
            ambientOpacity2 = 0.18
        }
    }
    
    // ✅ 播放按钮呼吸动画
    private func startPlayButtonBreathing() {
        withAnimation(
            .easeInOut(duration: 2.5)
            .repeatForever(autoreverses: true)
        ) {
            playButtonScale = 1.15
        }
    }
    
    // MARK: - Helper Methods
    
    private func closePlayer() {
        audioPlayerService.stop()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            dragOffset = 0
        }
        onClose()
    }
    
    private func loadLyrics() {
        if let sections = song.lyricsSections {
            lyricLines = sections.flatMap { $0.lines ?? [] }
        } else if let lyrics = song.lyrics {
            // 如果没有时间戳，按行分割
            lyricLines = lyrics.components(separatedBy: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { line in
                    Song.LyricsLine(start: 0, end: 0, text: line.trimmingCharacters(in: .whitespaces), words: nil)
                }
        }
    }
    
    private func startLyricTracking() {
        // ✅ SwiftUI struct 是值类型，不存在循环引用问题
        // 但我们需要确保在 View 消失时取消订阅（通过 onDisappear）
        timerCancellable = Timer.publish(every: 0.05, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                Task { @MainActor in
                    let currentTimeMs = Int(audioPlayerService.currentTime * 1000)
                    
                    // 找到当前应该显示的歌词行
                    if let currentLine = lyricLines.first(where: { line in
                        currentTimeMs >= line.start && currentTimeMs <= line.end
                    }) {
                        updateLyricState(
                            currentLine: currentLine,
                            currentTimeMs: currentTimeMs
                        )
                    } else {
                        clearCurrentLyric()
                    }
                }
            }
    }
    
    private func updateLyricState(currentLine: Song.LyricsLine, currentTimeMs: Int) {
        if currentLyricLine?.text != currentLine.text {
            currentLyricLine = currentLine
        }
        
        // 更新高亮的单词索引
        if let words = currentLine.words {
            for (index, word) in words.enumerated() {
                if currentTimeMs >= word.start && currentTimeMs <= word.end {
                    highlightedWordIndex = index
                    break
                }
            }
        }
    }
    
    private func clearCurrentLyric() {
        if currentLyricLine != nil {
            currentLyricLine = nil
        }
    }
    
    private func stopLyricTracking() {
        timerCancellable?.cancel()
        timerCancellable = nil
    }
    
    private func isWordActive(_ word: Song.LyricsWord) -> Bool {
        let currentTimeMs = Int(audioPlayerService.currentTime * 1000)
        return currentTimeMs >= word.start && currentTimeMs <= word.end
    }
    
    private func getPreviousLine() -> Song.LyricsLine? {
        guard let current = currentLyricLine,
              let currentIndex = lyricLines.firstIndex(where: { $0.text == current.text }) else {
            return nil
        }
        
        let previousIndex = currentIndex - 1
        return previousIndex >= 0 ? lyricLines[previousIndex] : nil
    }
    
    private func getNextLine() -> Song.LyricsLine? {
        guard let current = currentLyricLine,
              let currentIndex = lyricLines.firstIndex(where: { $0.text == current.text }) else {
            return lyricLines.first
        }
        
        let nextIndex = currentIndex + 1
        return nextIndex < lyricLines.count ? lyricLines[nextIndex] : nil
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite && time >= 0 else { return "0:00" }
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

// ✅ FlowLayout：用于单词自动换行（类似 HStack 但支持换行）
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(
            in: proposal.replacingUnspecifiedDimensions().width,
            subviews: subviews,
            spacing: spacing
        )
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(
            in: bounds.width,
            subviews: subviews,
            spacing: spacing
        )
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + result.frames[index].minX,
                                     y: bounds.minY + result.frames[index].minY),
                         proposal: .unspecified)
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var frames: [CGRect] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var currentX: CGFloat = 0
            var currentY: CGFloat = 0
            var lineHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                
                if currentX + size.width > maxWidth && currentX > 0 {
                    // 换行
                    currentX = 0
                    currentY += lineHeight + spacing
                    lineHeight = 0
                }
                
                frames.append(CGRect(x: currentX, y: currentY, width: size.width, height: size.height))
                lineHeight = max(lineHeight, size.height)
                currentX += size.width + spacing
            }
            
            self.size = CGSize(
                width: maxWidth,
                height: currentY + lineHeight
            )
        }
    }
}
