//
//  SharePosterCardView.swift
//  MyTune AI
//
//  高端艺术海报：弥散光影 + 艺术噪点 + Soul Orb + 衬线排版。
//  固定 1080×1920，供 ImageRenderer 渲染后与音频合成 MP4。
//

import SwiftUI

// MARK: - 情绪与配色（40+ 高端用户：深邃、呼吸感、材质感）

private enum PosterEmotion {
    case melancholy  // 深靛蓝 + 墨紫 + 炭黑
    case healing     // 森林绿 + 暖深灰 + 雾蓝
    case warm        // 古铜金 + 深巧克力 + 柔紫

    var diffuseColors: [Color] {
        switch self {
        case .melancholy:
            return [
                Color(red: 0.10, green: 0.10, blue: 0.22),  // 深靛蓝
                Color(red: 0.12, green: 0.06, blue: 0.18),  // 墨紫
                Color(red: 0.06, green: 0.06, blue: 0.08)   // 炭黑
            ]
        case .healing:
            return [
                Color(red: 0.07, green: 0.18, blue: 0.14),  // 森林绿
                Color(red: 0.14, green: 0.14, blue: 0.16),  // 暖深灰
                Color(red: 0.08, green: 0.14, blue: 0.22)   // 雾蓝
            ]
        case .warm:
            return [
                Color(red: 0.25, green: 0.18, blue: 0.06),  // 古铜金
                Color(red: 0.18, green: 0.10, blue: 0.08),  // 深巧克力
                Color(red: 0.14, green: 0.10, blue: 0.22)   // 柔紫
            ]
        }
    }

    /// Orb 与背景同色系，亮度约高 20%
    var orbGradientColors: [Color] {
        switch self {
        case .melancholy:
            return [
                Color(red: 0.35, green: 0.28, blue: 0.55),
                Color(red: 0.18, green: 0.12, blue: 0.28)
            ]
        case .healing:
            return [
                Color(red: 0.25, green: 0.45, blue: 0.38),
                Color(red: 0.12, green: 0.22, blue: 0.28)
            ]
        case .warm:
            return [
                Color(red: 0.55, green: 0.40, blue: 0.18),
                Color(red: 0.28, green: 0.18, blue: 0.22)
            ]
        }
    }

    static func from(song: Song) -> PosterEmotion {
        let raw = (song.emotion ?? "").lowercased()
        let genre = (song.genre ?? "").lowercased()
        if raw.contains("sad") || raw.contains("melancholy") || raw.contains("blue") ||
           genre.contains("classical") || genre.contains("ambient") {
            return .melancholy
        }
        if raw.contains("heal") || raw.contains("calm") || raw.contains("peace") ||
           genre.contains("acoustic") || genre.contains("meditation") {
            return .healing
        }
        return .warm
    }
}

// MARK: - 确定性布局（同一首歌每次渲染一致）

private func deterministicCirclePositions(seed: String) -> [(x: CGFloat, y: CGFloat)] {
    let w = 1080.0
    let h = 1920.0
    var positions: [(CGFloat, CGFloat)] = []
    var n = 0
    for c in seed.unicodeScalars { n = n &+ Int(c.value) }
    let s = UInt64(n < 0 ? -n : n)
    for i in 0..<3 {
        let a = (s &+ UInt64(i) &* 0x9e3779b97f4a7c15) % UInt64(w * 0.6)
        let b = (s &+ UInt64(i) &* 0x6c0789659b4c7b15) % UInt64(h * 0.7)
        let x = CGFloat(a % UInt64(w)) - 0.3 * w
        let y = CGFloat(b % UInt64(h)) - 0.2 * h
        positions.append((x, y))
    }
    return positions
}

// MARK: - 确定性哈希（同一首歌每次渲染一致）

private func deterministicHash(_ s: String) -> UInt64 {
    var h: UInt64 = 0
    for scalar in s.unicodeScalars {
        h = h &* 31 &+ UInt64(truncatingIfNeeded: scalar.value)
    }
    return h
}

// MARK: - 电影级噪点（确定性，便于 ImageRenderer 单帧一致）

private struct FilmGrainOverlay: View {
    let seedHash: UInt64
    var body: some View {
        Canvas { context, size in
            let count = 9000
            let w = UInt64(Int(size.width))
            let h = UInt64(Int(size.height))
            for i in 0..<count {
                let a = seedHash &+ UInt64(i) &* 0x9e3779b97f4a7c15
                let b = a &* 0x6c0789659b4c7b15
                let x = CGFloat(a % w)
                let y = CGFloat(b % h)
                let rect = CGRect(x: x, y: y, width: 1.5, height: 1.5)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.05)))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - SharePosterCardView

/// 高端艺术海报：弥散渐变 + 艺术噪点 + Soul Orb + 衬线排版
struct SharePosterCardView: View {
    let song: Song

    private static let posterWidth: CGFloat = 1080
    private static let posterHeight: CGFloat = 1920
    private static let orbDiameter: CGFloat = 500
    private static let orbYRatio: CGFloat = 0.35
    private static let titleYRatio: CGFloat = 0.60
    private static let brandYRatio: CGFloat = 0.85
    private static let bottomBufferRatio: CGFloat = 0.10

    private var palette: PosterEmotion { PosterEmotion.from(song: song) }
    private var circlePositions: [(x: CGFloat, y: CGFloat)] {
        deterministicCirclePositions(seed: song.id)
    }

    var body: some View {
        ZStack {
            // 1. 底色：近乎黑
            Color(red: 0.02, green: 0.02, blue: 0.04)
                .ignoresSafeArea()

            // 2. 弥散光球（3 团高模糊彩色光）
            ForEach(Array(palette.diffuseColors.enumerated()), id: \.offset) { index, color in
                let pos = circlePositions[index]
                Circle()
                    .fill(color)
                    .frame(width: 700, height: 700)
                    .blur(radius: 100)
                    .position(x: Self.posterWidth / 2 + pos.x, y: Self.posterHeight / 2 + pos.y - 200)
            }

            // 3. 电影级噪点（消除色带、增加纸质感）
            FilmGrainOverlay(seedHash: deterministicHash(song.id))
                .frame(width: Self.posterWidth, height: Self.posterHeight)

            // 4. 核心：Soul Orb（上方 35%，视觉重心，比背景亮约 20%）
            SoulOrbView(colors: palette.orbGradientColors)
                .frame(width: Self.orbDiameter, height: Self.orbDiameter)
                .position(x: Self.posterWidth / 2, y: Self.posterHeight * Self.orbYRatio)

            // 5. 排版与品牌
            VStack(spacing: 0) {
                Spacer()
                    .frame(height: Self.posterHeight * Self.titleYRatio - 60)

                // 歌曲标题：衬线大号、字间距 2、纯白
                Text(song.title ?? "Lyra's Song")
                    .font(.system(size: 80, weight: .bold, design: .serif))
                    .tracking(2.0)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 48)

                // 署名小字：流派 · Hello Lyra，20pt，透明度 0.6
                Text(subtitleText)
                    .font(.system(size: 20, weight: .regular, design: .serif))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.top, 10)

                Spacer()

                // 品牌胶囊：85% 高度，pill、0.5pt 白边、图标 88×88 + Hello Lyra
                HStack(spacing: 16) {
                    Image(uiImage: appIconImage())
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                    Text("Hello Lyra")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 18)
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(0.5), lineWidth: 0.5)
                )
                .frame(height: 96)
                .padding(.bottom, Self.posterHeight * Self.bottomBufferRatio + 20)
            }
            .frame(width: Self.posterWidth, height: Self.posterHeight)
        }
        .frame(width: Self.posterWidth, height: Self.posterHeight)
    }

    private var subtitleText: String {
        let g = song.genre ?? "Music"
        return "\(g) · Hello Lyra"
    }

    private func appIconImage() -> UIImage {
        if let icon = UIImage(named: "AppIcon") { return icon }
        if let bundleIcon = Bundle.main.iconImage { return bundleIcon }
        return UIImage(systemName: "music.note.circle.fill") ?? UIImage()
    }
}

// MARK: - Soul Orb（多层渐变 + 柔和光晕）

private struct SoulOrbView: View {
    let colors: [Color]

    var body: some View {
        ZStack {
            // 外光晕（大一圈、强模糊）
            Circle()
                .fill(
                    RadialGradient(
                        colors: [colors[0].opacity(0.4), colors[1].opacity(0)],
                        center: .center,
                        startRadius: 0,
                        endRadius: 280
                    )
                )
                .frame(width: 560, height: 560)
                .blur(radius: 60)

            // 主 Orb
            Circle()
                .fill(
                    RadialGradient(
                        colors: colors,
                        center: .center,
                        startRadius: 0,
                        endRadius: 250
                    )
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        }
    }
}

// MARK: - Bundle 扩展（保留原有取图标逻辑）

extension Bundle {
    var iconImage: UIImage? {
        guard let icons = infoDictionary?["CFBundleIcons"] as? [String: Any],
              let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
              let files = primary["CFBundleIconFiles"] as? [String],
              let name = files.last else { return nil }
        return UIImage(named: name)
    }
}

// MARK: - Preview

#Preview {
    SharePosterCardView(song: Song(
        id: "preview",
        userId: "preview",
        originalAudioUrl: "",
        generatedAudioUrl: "",
        title: "A Gentle Wind",
        genre: "Acoustic",
        status: .completed,
        createdAt: ISO8601DateFormatter().string(from: Date()),
        emotion: "healing"
    ))
    .preferredColorScheme(.dark)
}
