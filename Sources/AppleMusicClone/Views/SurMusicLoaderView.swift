import SwiftUI

/// Sur Music squircle app icon mark.
struct SurMusicLogoMark: View {
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(Color.appleMusicRed.gradient)
                .frame(width: size, height: size)
                .shadow(color: Color.appleMusicRed.opacity(0.35), radius: size * 0.2, y: size * 0.07)

            Image(systemName: "music.note")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

/// Crisp Sur Music logo + two-tone wordmark lockup for headers and sidebars.
struct SurMusicBrandLockup: View {
    var iconSize: CGFloat = 30
    var fontSize: CGFloat = 17

    var body: some View {
        HStack(spacing: 9) {
            SurMusicLogoMark(size: iconSize)

            HStack(spacing: 3) {
                Text("Sur")
                    .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                    .foregroundStyle(.primary)
                Text("Music")
                    .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.appleMusicRed)
            }
            .lineLimit(1)
            .fixedSize()
        }
    }
}

/// Modern, music-themed Liquid Glass loading indicator with an orbital sonic ring and equalizer waveform (no logo).
struct SurMusicBrandLoader: View {
    var message: String = "Loading..."
    var lightForeground: Bool = false

    @State private var pulse = false
    @State private var spin = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                // Ambient accent glow
                Circle()
                    .fill(Color.appleMusicRed.opacity(0.24))
                    .frame(width: 76, height: 76)
                    .blur(radius: 18)
                    .scaleEffect(pulse ? 1.15 : 0.90)
                    .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)

                // Frosted Liquid Glass disc
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 66, height: 66)
                    .overlay(
                        Circle().stroke(.white.opacity(0.22), lineWidth: 0.9)
                    )

                // Rotating gradient sonic arc
                Circle()
                    .trim(from: 0.08, to: 0.72)
                    .stroke(
                        AngularGradient(
                            colors: [Color.appleMusicRed.opacity(0.05), Color.appleMusicRed, .white.opacity(0.9)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3.2, lineCap: .round)
                    )
                    .frame(width: 66, height: 66)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(.linear(duration: 1.05).repeatForever(autoreverses: false), value: spin)

                // Centered 5-bar animated equalizer
                MusicWaveformBars(
                    barCount: 5,
                    width: 3,
                    maxHeight: 22,
                    tint: lightForeground ? .white : Color.appleMusicRed
                )
            }
            .frame(width: 84, height: 84)

            if !message.isEmpty {
                Text(message)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(lightForeground ? Color.white.opacity(0.82) : Color.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .liquidGlass(in: Capsule())
            }
        }
        .onAppear {
            pulse = true
            spin = true
        }
    }
}

/// Compact animated music equalizer bars to replace generic small spinners.
struct MusicWaveformBars: View {
    var barCount: Int = 4
    var width: CGFloat = 3
    var maxHeight: CGFloat = 15
    var tint: Color = Color.appleMusicRed

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: max(2, width * 0.8)) {
                ForEach(0..<barCount, id: \.self) { idx in
                    let phase = t * 5.2 + Double(idx) * 0.85
                    let norm = (sin(phase) + 1.0) * 0.5 // 0...1
                    let h = max(width + 1, maxHeight * (0.28 + 0.72 * norm))
                    Capsule(style: .continuous)
                        .fill(tint.gradient)
                        .frame(width: width, height: h)
                }
            }
            .frame(height: maxHeight)
        }
    }
}

// MARK: - iOS 27 Liquid Glass Skeleton Loaders

struct LiquidShimmerBlock<S: InsettableShape>: View {
    let shape: S
    @State private var phase: CGFloat = -0.8

    var body: some View {
        shape
            .fill(Color.primary.opacity(0.07))
            .overlay {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.22), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: geo.size.width * 0.65)
                    .offset(x: phase * geo.size.width)
                }
                .clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.7)
            }
            .onAppear {
                withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) {
                    phase = 1.4
                }
            }
    }
}

/// Modern iOS 27 Liquid Glass skeleton placeholder for Home while catalog loads.
struct HomeSkeletonView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Stats Strip Skeleton
            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { _ in
                    LiquidShimmerBlock(shape: Capsule())
                        .frame(width: 96, height: 38)
                }
                Spacer()
            }

            // Hero Spotlight Skeleton
            LiquidShimmerBlock(shape: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .frame(height: 224)

            // Quick Picks 3-column Grid Skeleton
            VStack(alignment: .leading, spacing: 12) {
                LiquidShimmerBlock(shape: Capsule())
                    .frame(width: 150, height: 22)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3),
                    spacing: 10
                ) {
                    ForEach(0..<9, id: \.self) { _ in
                        HStack(spacing: 10) {
                            LiquidShimmerBlock(shape: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .frame(width: 48, height: 48)
                            VStack(alignment: .leading, spacing: 6) {
                                LiquidShimmerBlock(shape: Capsule())
                                    .frame(height: 12)
                                LiquidShimmerBlock(shape: Capsule())
                                    .frame(width: 80, height: 10)
                            }
                        }
                    }
                }
                .padding(14)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }

            // Editorial Cards Skeleton
            VStack(alignment: .leading, spacing: 12) {
                LiquidShimmerBlock(shape: Capsule())
                    .frame(width: 180, height: 22)

                HStack(spacing: 16) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) {
                            LiquidShimmerBlock(shape: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .frame(width: 176, height: 176)
                            LiquidShimmerBlock(shape: Capsule())
                                .frame(width: 130, height: 12)
                            LiquidShimmerBlock(shape: Capsule())
                                .frame(width: 90, height: 10)
                        }
                        .padding(10)
                        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
            }
        }
    }
}

/// Modern Liquid Glass skeleton placeholder for Artist & Search lists.
struct TrackListSkeletonView: View {
    var rowCount: Int = 6

    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<rowCount, id: \.self) { _ in
                HStack(spacing: 12) {
                    LiquidShimmerBlock(shape: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 6) {
                        LiquidShimmerBlock(shape: Capsule())
                            .frame(width: 190, height: 13)
                        LiquidShimmerBlock(shape: Capsule())
                            .frame(width: 120, height: 10)
                    }
                    Spacer()
                    LiquidShimmerBlock(shape: Capsule())
                        .frame(width: 38, height: 11)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(14)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
