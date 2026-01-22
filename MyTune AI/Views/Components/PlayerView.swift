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
    
    var body: some View {
        ZStack {
            // ✅ 全屏深色流体渐变背景
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.05, blue: 0.15),  // Midnight Blue
                    Color(red: 0.1, green: 0.05, blue: 0.2),   // Deep Purple
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // ✅ 毛玻璃效果层
            Color.black.opacity(0.3)
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // ✅ 顶部关闭按钮
                HStack {
                    Button {
                        closePlayer()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    .padding(.leading, 20)
                    .padding(.top, 8)
                    
                    Spacer()
                }
                .padding(.top, 8)
                
                Spacer()
                
                // ✅ 播放控制区域
                VStack(spacing: 32) {
                    // 播放/暂停按钮（更大更精致）
                    Button {
                        Task {
                            if audioPlayerService.isPlaying {
                                audioPlayerService.pause()
                            } else {
                                try? await audioPlayerService.play(song: song)
                            }
                        }
                    } label: {
                        Image(systemName: audioPlayerService.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 80, weight: .light))
                            .foregroundColor(.white)
                            .shadow(color: .purple.opacity(0.6), radius: 30)
                    }
                    
                    // ✅ 进度条和时间显示（更精致）
                    VStack(spacing: 12) {
                        // 缓冲进度（半透明）
                        if audioPlayerService.isBuffering {
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.gray.opacity(0.2))
                                        .frame(height: 3)
                                    
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.white.opacity(0.3))
                                        .frame(width: geometry.size.width * audioPlayerService.bufferingProgress, height: 3)
                                }
                            }
                            .frame(height: 3)
                        }
                        
                        // 播放进度条（细且精致）
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // 背景轨道
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white.opacity(0.2))
                                    .frame(height: 3)
                                
                                // 播放进度（渐变）
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(
                                        LinearGradient(
                                            colors: [.purple, .pink],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: geometry.size.width * audioPlayerService.playbackProgress, height: 3)
                            }
                        }
                        .frame(height: 3)
                        
                        // 时间显示
                        HStack {
                            Text(formatTime(audioPlayerService.currentTime))
                                .font(.system(size: 14, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.7))
                            Spacer()
                            Text(formatTime(audioPlayerService.duration))
                                .font(.system(size: 14, weight: .medium, design: .monospaced))
                                .foregroundColor(.white.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 40)
                    
                    // ✅ 歌词显示区域（单行聚焦 + 逐字染色）
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 0) {
                                // 上一行（淡化）
                                if let previousLine = getPreviousLine() {
                                    lyricLineView(line: previousLine, isActive: false, isPrevious: true)
                                        .id("previous")
                                        .frame(minHeight: 80)  // ✅ 固定最小高度，防止重叠
                                        .padding(.bottom, 40)
                                }
                                
                                // 当前行（聚焦，大字体）
                                if let currentLine = currentLyricLine {
                                    lyricLineView(line: currentLine, isActive: true, isPrevious: false)
                                        .id("current")
                                        .frame(minHeight: 120)  // ✅ 固定最小高度，确保足够空间
                                        .padding(.vertical, 60)  // ✅ 足够的垂直间距，防止重叠
                                } else if !lyricLines.isEmpty {
                                    // 等待开始
                                    Text("Lyra is warming up her voice...")
                                        .font(.system(size: 24, weight: .medium))
                                        .foregroundColor(.white.opacity(0.5))
                                        .id("waiting")
                                        .frame(minHeight: 120)
                                        .padding(.vertical, 60)
                                }
                                
                                // 下一行（淡化）
                                if let nextLine = getNextLine() {
                                    lyricLineView(line: nextLine, isActive: false, isPrevious: false)
                                        .id("next")
                                        .frame(minHeight: 80)  // ✅ 固定最小高度，防止重叠
                                        .padding(.top, 40)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 32)
                        }
                        .frame(height: 350)  // ✅ 固定高度，确保不会挤压
                        .onChange(of: currentLyricLine?.text) { _, _ in
                            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                                proxy.scrollTo("current", anchor: .center)
                            }
                        }
                    }
                }
                .padding(.bottom, 100)  // ✅ 距离底部导航栏的距离
                
                Spacer()
            }
        }
        .offset(y: dragOffset)  // ✅ 下滑关闭手势
        .gesture(
            DragGesture()
                .onChanged { value in
                    // 只允许向下滑动
                    if value.translation.height > 0 {
                        dragOffset = value.translation.height
                    }
                }
                .onEnded { value in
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
    
    // MARK: - Lyric Line View (单行聚焦 + 逐字染色)
    
    /// 歌词行视图（支持逐字染色）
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
                        .fixedSize(horizontal: false, vertical: true)  // ✅ 自动换行，不挤压
                        .animation(.easeInOut(duration: 0.15), value: highlightedWordIndex)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .opacity(isActive ? 1.0 : (isPrevious ? 0.2 : 0.3))  // ✅ 淡化上下文
        } else {
            // 如果没有单词时间戳，显示整行
            Text(line.text)
                .font(.system(
                    size: isActive ? 32 : (isPrevious ? 20 : 24),
                    weight: isActive ? .bold : .medium
                ))
                .foregroundColor(isActive ? .white : .white.opacity(isPrevious ? 0.2 : 0.3))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)  // ✅ 自动换行
                .frame(maxWidth: .infinity)
                .opacity(isActive ? 1.0 : (isPrevious ? 0.2 : 0.3))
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
        let service = audioPlayerService
        let lines = lyricLines
        
        timerCancellable = Timer.publish(every: 0.05, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                Task { @MainActor in
                    let currentTimeMs = Int(service.currentTime * 1000)
                    
                    // 找到当前应该显示的歌词行
                    if let currentLine = lines.first(where: { line in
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
