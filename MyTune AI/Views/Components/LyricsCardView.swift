import SwiftUI
import Combine

/// 底部歌词卡片（可展开/收起，不遮挡歌曲列表）
struct LyricsCardView: View {
    let song: Song
    @Binding var isExpanded: Bool
    @Binding var offset: CGFloat
    @Binding var height: CGFloat
    
    @State private var audioPlayerService = AudioPlayerService.shared
    @State private var currentLyricLine: Song.LyricsLine?
    @State private var highlightedWordIndex: Int = -1
    @State private var lyricLines: [Song.LyricsLine] = []
    @State private var timerCancellable: AnyCancellable?
    @State private var lyricScale: CGFloat = 1.0  // ✅ 呼吸效果
    @State private var previousLyricText: String = ""  // ✅ 用于淡入淡出动画
    
    private let collapsedHeight: CGFloat = 120  // 收起时的高度
    private let expandedHeight: CGFloat = 400   // 展开时的高度
    
    // ✅ 检查是否正在播放
    private var isPlaying: Bool {
        audioPlayerService.isPlaying && audioPlayerService.currentSongId == song.id
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // ✅ 极简 Drag Handle（半透明小横条）
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.white.opacity(0.4))
                .frame(width: 36, height: 4)
                .padding(.top, 8)
            
            // ✅ 歌曲信息（收起时显示，字体缩小，透明度降低）
            if !isExpanded {
                HStack(spacing: 12) {
                    // ✅ 左侧：微小的波形动效（3-4根线条）
                    if isPlaying {
                        MiniWaveformView(isActive: isPlaying)
                            .frame(width: 24, height: 16)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title ?? L10n.Common.defaultSongTitle)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.5))
                        Text(L10n.Common.nowPlaying)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    
                    Spacer()
                    
                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            isExpanded = true
                            height = expandedHeight
                        }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
            }
            
            // ✅ 当前歌词行（收起时显示单行，带呼吸效果）
            if !isExpanded {
                if let currentLine = currentLyricLine {
                    lyricContentView(line: currentLine)
                        .scaleEffect(lyricScale)  // ✅ 呼吸效果
                        .animation(.easeInOut(duration: 0.3), value: currentLine.text)
                } else if !lyricLines.isEmpty, let firstLine = lyricLines.first {
                    Text(firstLine.text)
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                }
            }
            
            // ✅ 展开时的歌词列表（保持原有逻辑）
            if isExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 16) {
                            // 歌曲标题
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.title ?? L10n.Common.defaultSongTitle)
                                        .font(.system(size: 20, weight: .bold))
                                        .foregroundColor(.white)
                                    Text(L10n.Common.nowPlaying)
                                        .font(.system(size: 14, weight: .regular))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                Spacer()
                                Button {
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                        isExpanded = false
                                        height = collapsedHeight
                                    }
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(.white.opacity(0.7))
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                            
                            // 歌词列表
                            ForEach(Array(lyricLines.enumerated()), id: \.element.text) { index, line in
                                lyricLineView(
                                    line: line,
                                    isActive: currentLyricLine?.text == line.text,
                                    isPrevious: false
                                )
                                .id("line-\(index)")
                            }
                        }
                        .padding(.bottom, 20)
                    }
                    .onChange(of: currentLyricLine?.text) { _, _ in
                        if let current = currentLyricLine,
                           let index = lyricLines.firstIndex(where: { $0.text == current.text }) {
                            withAnimation {
                                proxy.scrollTo("line-\(index)", anchor: .center)
                            }
                        }
                    }
                }
            }
            
            Spacer()
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background(
            // ✅ 流体毛玻璃材质：ultraThinMaterial + 半透明黑色
            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(.ultraThinMaterial)
                
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color.black.opacity(0.6))
                
                // ✅ 极细边框
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
            }
        )
        .overlay(alignment: .bottom) {
            // ✅ 播放时的淡紫色/粉色发光阴影
            if isPlaying {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.purple.opacity(0.2), .pink.opacity(0.15)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .blur(radius: 8)
                    .offset(y: 4)
                    .frame(height: height)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)  // ✅ 增加与 Tab Bar 的间距
        .gesture(
            DragGesture(minimumDistance: 20)  // 短按不当作拖拽，让箭头按钮能收到点击
                .onChanged { value in
                    if value.translation.height < 0 {
                        offset = value.translation.height
                    } else if value.translation.height > 0 && isExpanded {
                        offset = value.translation.height
                    }
                }
                .onEnded { value in
                    if value.translation.height < -50 {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            isExpanded = true
                            height = expandedHeight
                            offset = 0
                        }
                    } else if value.translation.height > 50 && isExpanded {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                            isExpanded = false
                            height = collapsedHeight
                            offset = 0
                        }
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            offset = 0
                        }
                    }
                }
        )
        .onAppear {
            loadLyrics()
            startLyricTracking()
            startBreathingAnimation()
        }
        .onDisappear {
            stopLyricTracking()
        }
    }
    
    // ✅ 歌词内容视图（支持单词高亮和淡入淡出）
    @ViewBuilder
    private func lyricContentView(line: Song.LyricsLine) -> some View {
        Group {
            if let words = line.words, !words.isEmpty {
                // 有单词时间戳：显示单词高亮
                HStack(spacing: 4) {
                    ForEach(Array(words.enumerated()), id: \.offset) { wordIndex, word in
                        Text(word.text)
                            .font(.system(size: 17, weight: wordIndex == highlightedWordIndex ? .semibold : .medium, design: .rounded))
                            .foregroundColor(
                                wordIndex == highlightedWordIndex
                                    ? .white
                                    : .white.opacity(0.7)
                            )
                    }
                }
                .lineLimit(1)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .scale(scale: 0.95)))  // ✅ 淡入淡出
            } else {
                // 无单词时间戳：显示整行
                Text(line.text)
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))  // ✅ 淡入淡出
            }
        }
    }
    
    // ✅ 微小的波形动效组件（3-4根线条）
    private struct MiniWaveformView: View {
        let isActive: Bool
        @State private var animationPhase: CGFloat = 0
        
        private let barCount = 4
        private let barWidth: CGFloat = 2
        private let barSpacing: CGFloat = 3
        private let maxHeight: CGFloat = 12
        
        var body: some View {
            HStack(spacing: barSpacing) {
                ForEach(0..<barCount, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.white.opacity(0.7))
                        .frame(width: barWidth, height: barHeight(for: index))
                        .animation(
                            .easeInOut(duration: 0.4)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.08),
                            value: animationPhase
                        )
                }
            }
            .frame(height: maxHeight)
            .onAppear {
                if isActive {
                    withAnimation {
                        animationPhase = .pi * 2
                    }
                }
            }
            .onChange(of: isActive) { _, newValue in
                if newValue {
                    withAnimation {
                        animationPhase = .pi * 2
                    }
                } else {
                    withAnimation {
                        animationPhase = 0
                    }
                }
            }
        }
        
        private func barHeight(for index: Int) -> CGFloat {
            guard isActive else { return 3 }
            let baseHeight: CGFloat = [6, 10, 8, 5][index]
            let variation = sin(animationPhase + Double(index) * 0.5) * 4
            return max(3, min(maxHeight, baseHeight + variation))
        }
    }
    
    // MARK: - Helper Methods
    
    private func loadLyrics() {
        if let sections = song.lyricsSections {
            lyricLines = sections.flatMap { $0.lines ?? [] }
        } else if let lyrics = song.lyrics {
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
                    
                    if let currentLine = lines.first(where: { line in
                        currentTimeMs >= line.start && currentTimeMs <= line.end
                    }) {
                        // ✅ 检测歌词变化，触发淡入淡出动画
                        if currentLine.text != previousLyricText {
                            previousLyricText = currentLine.text
                        }
                        
                        currentLyricLine = currentLine
                        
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
                }
            }
    }
    
    // ✅ 呼吸动画：轻微缩放效果
    private func startBreathingAnimation() {
        withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
            lyricScale = 1.02
        }
    }
    
    private func stopLyricTracking() {
        timerCancellable?.cancel()
        timerCancellable = nil
    }
    
    @ViewBuilder
    private func lyricLineView(line: Song.LyricsLine, isActive: Bool, isPrevious: Bool) -> some View {
        if let words = line.words, !words.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(Array(words.enumerated()), id: \.offset) { wordIndex, word in
                    Text(word.text)
                        .font(.system(size: isActive ? 18 : 16, weight: isActive ? .semibold : .regular))
                        .foregroundColor(
                            isActive && wordIndex == highlightedWordIndex
                                ? .white
                                : (isActive ? .white.opacity(0.5) : .white.opacity(0.3))
                        )
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isActive ? Color.white.opacity(0.1) : Color.clear)
            )
        } else {
            Text(line.text)
                .font(.system(size: isActive ? 18 : 16, weight: isActive ? .semibold : .regular))
                .foregroundColor(isActive ? .white : .white.opacity(0.3))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(isActive ? Color.white.opacity(0.1) : Color.clear)
                )
        }
    }
}
