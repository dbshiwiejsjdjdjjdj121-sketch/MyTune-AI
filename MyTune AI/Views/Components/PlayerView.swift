import SwiftUI
import AVFoundation
import Combine

/// 古典留声机风格播放界面：黑胶旋转、电影感歌词、Mesh 背景
struct PlayerView: View {
    let song: Song
    let onClose: () -> Void
    
    @State private var audioPlayerService = AudioPlayerService.shared
    @State private var currentLyricLine: Song.LyricsLine?
    @State private var currentLyricIndex: Int? = nil  // 下标驱动，避免重复句错位
    @State private var highlightedWordIndex: Int = -1
    @State private var lyricLines: [Song.LyricsLine] = []
    @State private var timerCancellable: AnyCancellable?
    @State private var dragOffset: CGFloat = 0
    @State private var isDraggingProgress: Bool = false
    @State private var draggedProgress: Double = 0.0
    
    var body: some View {
        ZStack {
            // 1. Mesh 背景（深空蓝 / 深紫 / 淡古铜金，10 秒缓慢漂移）
            playerBackground
                .ignoresSafeArea()
            
            Color.black.opacity(0.25)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            
            // 2. 全屏布局
            VStack(spacing: 0) {
                // 顶部：关闭按钮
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
                            .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 2)
                    }
                    .padding(.trailing, 20)
                    .padding(.top, 50)
                    .zIndex(1000)
                }
                .padding(.bottom, 12)
                
                // 上方约 40%：高级感留声机（沟槽/高光/唱臂软着陆/中心歌名）
                ClassicalGramophoneView(isPlaying: audioPlayerService.isPlaying, songTitle: song.title)
                    .frame(height: 280)
                
                // 标题与流派（优雅排版）
                VStack(spacing: 6) {
                    Text(song.title ?? L10n.Common.defaultSongTitle)
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    if let genre = song.genre {
                        Text(genre)
                            .font(.system(size: 13, weight: .regular, design: .serif))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 8)
                
                // 极简播放/暂停（轮廓，不抢黑胶视觉）
                Button {
                    Task {
                        if audioPlayerService.isPlaying {
                            audioPlayerService.pause()
                        } else {
                            try? await audioPlayerService.play(song: song)
                        }
                    }
                } label: {
                    Image(systemName: audioPlayerService.isPlaying ? "pause.circle" : "play.circle")
                        .font(.system(size: 56, weight: .light))
                        .foregroundColor(.white.opacity(0.9))
                        .symbolRenderingMode(.hierarchical)
                }
                .padding(.bottom, 16)
                
                // 进度条与时间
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
                        
                        // 播放进度条（细轨 + 渐变填充 + 可拖拽圆点 thumb）
                        GeometryReader { geometry in
                            let progress = isDraggingProgress ? draggedProgress : audioPlayerService.playbackProgress
                            let thumbRadius: CGFloat = 7
                            ZStack(alignment: .leading) {
                                // 背景轨道（半透明白）
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(Color.white.opacity(0.15))
                                    .frame(height: 2)
                                
                                // 播放进度（渐变）
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(
                                        LinearGradient(
                                            colors: [.purple, .pink],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(
                                        width: max(0, geometry.size.width * progress),
                                        height: 2
                                    )
                                
                                // 圆点 thumb：随进度移动，拖拽圆点或轨道均可 seek
                                Circle()
                                    .fill(Color.white)
                                    .overlay(Circle().stroke(Color.black.opacity(0.15), lineWidth: 1))
                                    .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
                                    .frame(width: thumbRadius * 2, height: thumbRadius * 2)
                                    .offset(x: geometry.size.width * progress - thumbRadius)
                            }
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        isDraggingProgress = true
                                        draggedProgress = max(0, min(1, value.location.x / geometry.size.width))
                                    }
                                    .onEnded { value in
                                        let newProgress = max(0, min(1, value.location.x / geometry.size.width))
                                        audioPlayerService.seek(to: newProgress)
                                        isDraggingProgress = false
                                        draggedProgress = 0.0
                                    }
                            )
                        }
                        .frame(height: 24)
                        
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
                .padding(.bottom, 8)
                
                // 歌词区域：全量显示 + 当前行居中聚焦，非当前行 0.4 / blur 1
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 40) {
                            ForEach(Array(lyricLines.enumerated()), id: \.offset) { index, line in
                                let isCurrent = currentLyricIndex == index
                                let currentIndex = currentLyricIndex ?? 0
                                let isFirstLineNotStarted = currentLyricIndex == nil && index == 0 && !audioPlayerService.isDownloading
                                lyricLineView(line: line, isActive: isCurrent, isPrevious: index < currentIndex)
                                    .id("line-\(index)")
                                    .frame(minHeight: isCurrent ? 100 : 72)
                                    .padding(.vertical, isCurrent ? 20 : 10)
                                    .opacity(isFirstLineNotStarted ? 0.8 : (isCurrent ? 1.0 : 0.4))
                                    .blur(radius: isCurrent ? 0 : 1)
                            }
                            if lyricLines.isEmpty && audioPlayerService.isDownloading {
                                VStack(spacing: 12) {
                                    ProgressView().tint(.white).scaleEffect(1.2)
                                    Text(L10n.Player.downloadingMessage)
                                        .font(.system(size: 18, weight: .medium, design: .serif))
                                        .foregroundColor(.white.opacity(0.7))
                                }
                                .id("downloading")
                                .frame(minHeight: 100)
                                .padding(.vertical, 20)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 28)
                    }
                    .frame(height: 240)
                    .onChange(of: currentLyricIndex) { _, newIndex in
                        guard let idx = newIndex else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.interactiveSpring(response: 0.3, dampingFraction: 0.8)) {
                            proxy.scrollTo("line-\(idx)", anchor: .center)
                        }
                    }
                }
                
                Spacer().frame(minHeight: 0)
                Color.clear.frame(height: 60)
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
    
    // MARK: - 背景（Mesh 渐变 + 10 秒色彩漂移）
    private var playerBackground: some View {
        TimelineView(.animation(minimumInterval: 0.5)) { context in
            let t = context.date.timeIntervalSince1970 / 10.0
            let drift = Float((sin(t) + 1) / 2) * 0.08
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
                    SIMD2<Float>(0, 0.5), SIMD2<Float>(0.5 + drift, 0.5), SIMD2<Float>(1, 0.5),
                    SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1)
                ],
                colors: [
                    Color(red: 0.05, green: 0.05, blue: 0.18),
                    Color(red: 0.08, green: 0.04, blue: 0.2),
                    Color(red: 0.04, green: 0.06, blue: 0.16),
                    Color(red: 0.1, green: 0.04, blue: 0.22),
                    Color(red: 0.12 + Double(drift), green: 0.06, blue: 0.18),
                    Color(red: 0.06, green: 0.05, blue: 0.2),
                    Color(red: 0.02, green: 0.03, blue: 0.12),
                    Color(red: 0.08, green: 0.05, blue: 0.14),
                    Color(red: 0.18, green: 0.12, blue: 0.08)
                ]
            )
        }
    }
    
    // MARK: - Lyric Line View（衬线、当前行发光、非当前行 0.4 / blur 1、逐字同步）
    
    @ViewBuilder
    private func lyricLineView(line: Song.LyricsLine, isActive: Bool, isPrevious: Bool) -> some View {
        if let words = line.words, !words.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                    let wordActive = isWordActive(word)
                    Text(word.text)
                        .font(.system(size: isActive ? 28 : (isPrevious ? 18 : 22), weight: isActive ? .semibold : .medium, design: .serif))
                        .foregroundColor(
                            isActive && wordActive
                                ? .white
                                : (isActive ? .white.opacity(0.5) : .white.opacity(0.4))
                        )
                        .shadow(color: isActive && wordActive ? .white.opacity(0.4) : .clear, radius: 8)
                        .fixedSize(horizontal: false, vertical: true)
                        .animation(.easeOut(duration: 0.2), value: highlightedWordIndex)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        } else {
            Text(line.text)
                .font(.system(size: isActive ? 28 : (isPrevious ? 18 : 22), weight: isActive ? .semibold : .medium, design: .serif))
                .foregroundColor(isActive ? .white : .white.opacity(0.4))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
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
        }
        // 兜底：sections 为空或行数很少时，用原始 lyrics 按行显示
        if lyricLines.isEmpty || lyricLines.count < 5, let lyrics = song.lyrics {
            lyricLines = lyrics.components(separatedBy: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { line in
                    Song.LyricsLine(start: 0, end: 0, text: line.trimmingCharacters(in: .whitespaces), words: nil)
                }
        }
    }
    
    private func startLyricTracking() {
        timerCancellable = Timer.publish(every: 0.02, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                Task { @MainActor in
                    let currentTimeMs = Int(audioPlayerService.currentTime * 1000)
                    guard !lyricLines.isEmpty else { return }
                    // 用下标匹配，避免重复句（如副歌）错位
                    if let idx = lyricLines.firstIndex(where: { line in
                        currentTimeMs >= line.start && currentTimeMs <= line.end
                    }) {
                        let currentLine = lyricLines[idx]
                        currentLyricIndex = idx
                        updateLyricState(currentLine: currentLine, currentTimeMs: currentTimeMs)
                    } else {
                        clearCurrentLyric()
                    }
                }
            }
    }
    
    private func updateLyricState(currentLine: Song.LyricsLine, currentTimeMs: Int) {
        currentLyricLine = currentLine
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
        currentLyricIndex = nil
        currentLyricLine = nil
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
