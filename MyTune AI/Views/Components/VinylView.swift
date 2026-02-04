//
//  VinylView.swift
//  MyTune AI
//
//  Classical gramophone vinyl: 33 RPM when playing, tonearm, inner glow.
//  Rotation driven by TimelineView; angle preserved when paused.
//

import SwiftUI

/// Vinyl disc + tonearm. Rotates at 33 RPM when `isPlaying`; respects reduce motion.
struct VinylView: View {
    let isPlaying: Bool
    
    /// One full rotation at 33 RPM (seconds)
    private static let rotationPeriod: Double = 60.0 / 33.0
    
    @State private var accumulatedAngle: Double = 0
    @State private var rotationStartTime: Date?
    
    private var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
    }
    
    var body: some View {
        ZStack {
            // Soft glow under disc (stage light)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.07),
                            Color.white.opacity(0.02),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 50,
                        endRadius: 150
                    )
                )
                .frame(width: 300, height: 300)
                .blur(radius: 24)
                .offset(y: 16)
            
            // Vinyl disc: TimelineView drives rotation every frame when playing
            if isPlaying && !reduceMotion {
                TimelineView(.animation) { context in
                    vinylDisc
                        .rotationEffect(.degrees(angleAt(context.date)))
                }
            } else {
                vinylDisc
                    .rotationEffect(.degrees(accumulatedAngle))
            }
            
            // Tonearm (static, top-right)
            TonearmShape()
                .stroke(Color.white.opacity(0.45), lineWidth: 2.5)
                .frame(width: 100, height: 64)
                .offset(x: 52, y: -58)
        }
        .frame(width: 260, height: 260)
        .onChange(of: isPlaying) { _, newValue in
            if newValue {
                rotationStartTime = Date()
            } else {
                if let start = rotationStartTime {
                    accumulatedAngle = angleAt(Date())
                    rotationStartTime = nil
                }
            }
        }
        .onAppear {
            if isPlaying {
                rotationStartTime = Date()
            }
        }
    }
    
    private var vinylDisc: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color.black,
                            Color(white: 0.18),
                            Color.black,
                            Color(white: 0.08),
                            Color.black
                        ],
                        center: .center
                    )
                )
                .frame(width: 240, height: 240)
                .overlay(Circle().stroke(Color.white.opacity(0.06), lineWidth: 1))
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.18, green: 0.12, blue: 0.25),
                            Color(red: 0.1, green: 0.06, blue: 0.14)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 48
                    )
                )
                .frame(width: 96, height: 96)
            Circle()
                .fill(Color.black)
                .frame(width: 12, height: 12)
        }
        .frame(width: 240, height: 240)
    }
    
    private func angleAt(_ date: Date) -> Double {
        guard let start = rotationStartTime else { return accumulatedAngle }
        return accumulatedAngle + (date.timeIntervalSince(start) / Self.rotationPeriod) * 360
    }
}

private struct TonearmShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        p.move(to: CGPoint(x: 0, y: h * 0.45))
        p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.22))
        p.addLine(to: CGPoint(x: w, y: h * 0.38))
        p.move(to: CGPoint(x: w * 0.72, y: h * 0.22))
        p.addLine(to: CGPoint(x: w * 0.82, y: h * 0.55))
        return p
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        VinylView(isPlaying: true)
    }
    .preferredColorScheme(.dark)
}
