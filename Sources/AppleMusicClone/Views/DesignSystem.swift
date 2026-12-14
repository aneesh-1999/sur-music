import AppKit
import SwiftUI

// MARK: - Design Tokens (Mac-Tuned, Aligned with SurMusicIOS DesignSystem)

enum SurTokens {
    enum Spacing {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let page: CGFloat = 24
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let card: CGFloat = 18
        static let hero: CGFloat = 22
    }

    enum Motion {
        static let transition = Animation.spring(response: 0.45, dampingFraction: 0.86)
        static let press = Animation.spring(response: 0.24, dampingFraction: 0.78)
    }

    enum Colors {
        @MainActor static var accent: Color { Color.appleMusicRed }

        @MainActor static func surfaceBase(_ scheme: ColorScheme) -> Color {
            switch AppPreferences.shared.surfaceStyle {
            case .plainBlack:
                return .black
            case .midnightGlass:
                return Color(red: 0.03, green: 0.04, blue: 0.08)
            case .light:
                return Color(red: 0.96, green: 0.96, blue: 0.98)
            case .dark, .system:
                return scheme == .dark ? Color(red: 0.045, green: 0.045, blue: 0.065) : Color(red: 0.96, green: 0.96, blue: 0.98)
            }
        }

        static func surfaceElevated(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.075) : Color.black.opacity(0.045)
        }

        static func surfaceHover(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.075)
        }

        static func surfaceSubtle(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.03)
        }

        static func stroke(_ scheme: ColorScheme) -> Color {
            scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.08)
        }
    }

    enum TypeScale {
        static let pageTitle = Font.system(size: 28, weight: .bold, design: .rounded)
        static let sectionTitle = Font.system(size: 19, weight: .bold, design: .rounded)
        static let cardTitle = Font.system(size: 15, weight: .bold)
        static let rowTitle = Font.system(size: 13.5, weight: .semibold)
        static let rowSubtitle = Font.system(size: 12)
        static let badge = Font.system(size: 10.5, weight: .bold)
    }
}

// MARK: - Pointer & Press Interaction Styles

struct SurPressScaleButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .animation(reduceMotion ? nil : SurTokens.Motion.press, value: configuration.isPressed)
    }
}

struct SurGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    var interactive: Bool = false

    func body(content: Content) -> some View {
        content.liquidGlass(in: shape, interactive: interactive)
    }
}

extension View {
    func surGlass<S: InsettableShape>(in shape: S, interactive: Bool = false) -> some View {
        modifier(SurGlassSurfaceModifier(shape: shape, interactive: interactive))
    }
}

// MARK: - Artwork Palette

struct SurArtworkPalette: Equatable, Sendable {
    let primary: Color
    let secondary: Color
    let tertiary: Color

    @MainActor
    static var fallback: SurArtworkPalette {
        let accent = SurTokens.Colors.accent
        return SurArtworkPalette(
            primary: accent,
            secondary: accent.opacity(0.65),
            tertiary: Color(red: 0.16, green: 0.22, blue: 0.42)
        )
    }

    static func extract(from nsImage: NSImage) -> SurArtworkPalette? {
        guard let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        let width = 4
        let height = 4
        var rawData = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rawData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var samples: [(r: Double, g: Double, b: Double, sat: Double)] = []
        for i in 0..<(width * height) {
            let offset = i * 4
            let r = Double(rawData[offset]) / 255.0
            let g = Double(rawData[offset + 1]) / 255.0
            let b = Double(rawData[offset + 2]) / 255.0
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            if maxC > 0.12 && minC < 0.92 {
                samples.append((r, g, b, sat))
            }
        }
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted { $0.sat > $1.sat }
        let p = sorted[0]
        let s = sorted[min(1, sorted.count - 1)]
        let t = sorted[min(2, sorted.count - 1)]
        return SurArtworkPalette(
            primary: Color(red: p.r, green: p.g, blue: p.b),
            secondary: Color(red: s.r, green: s.g, blue: s.b),
            tertiary: Color(red: t.r, green: t.g, blue: t.b)
        )
    }
}

@MainActor
final class SurArtworkPaletteCache {
    static let shared = SurArtworkPaletteCache()
    private var cache: [String: SurArtworkPalette] = [:]

    func palette(for track: Track?) async -> SurArtworkPalette {
        guard let track else { return .fallback }
        let key = track.artworkURL?.absoluteString ?? track.id.uuidString
        if let cached = cache[key] { return cached }

        if let data = track.artworkData, let img = NSImage(data: data),
           let extracted = SurArtworkPalette.extract(from: img) {
            cache[key] = extracted
            return extracted
        }

        if let url = track.artworkURL {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let img = NSImage(data: data),
                   let extracted = SurArtworkPalette.extract(from: img) {
                    cache[key] = extracted
                    return extracted
                }
            } catch {
                // Fall back gracefully
            }
        }

        return .fallback
    }
}

// MARK: - Ambient Artwork Palette Backdrop

struct SurAmbientPaletteBackground: View {
    let palette: SurArtworkPalette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var preferences = AppPreferences.shared

    var body: some View {
        let isPureBlack = preferences.surfaceStyle == .plainBlack
        let primaryOpacity: Double = isPureBlack ? 0.08 : (colorScheme == .dark ? 0.20 : 0.10)
        let secondaryOpacity: Double = isPureBlack ? 0.03 : (colorScheme == .dark ? 0.08 : 0.04)
        let tertiaryOpacity: Double = isPureBlack ? 0.04 : (colorScheme == .dark ? 0.11 : 0.05)

        ZStack {
            SurTokens.Colors.surfaceBase(colorScheme)

            if preferences.artworkThemingEnabled {
                RadialGradient(
                    colors: [
                        palette.primary.opacity(primaryOpacity),
                        palette.secondary.opacity(secondaryOpacity),
                        .clear
                    ],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 680
                )

                RadialGradient(
                    colors: [
                        palette.tertiary.opacity(tertiaryOpacity),
                        .clear
                    ],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 520
                )
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(reduceMotion ? nil : SurTokens.Motion.transition, value: palette)
    }
}

// MARK: - Page & Section Headers

struct SurPageHeader: View {
    let kicker: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(kicker.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.appleMusicRed)
                .tracking(1.0)
            Text(title)
                .font(SurTokens.TypeScale.pageTitle)
                .foregroundStyle(.primary)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(SurTokens.TypeScale.rowSubtitle)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SurSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var accent: Color? = nil
    var actionTitle: String? = "See All"
    var onAction: (() -> Void)? = nil

    @MainActor
    private var resolvedAccent: Color {
        accent ?? SurTokens.Colors.accent
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: SurTokens.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SurTokens.TypeScale.sectionTitle)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SurTokens.TypeScale.rowSubtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            if let onAction, let actionTitle {
                Button(actionTitle, action: onAction)
                    .buttonStyle(SurPressScaleButtonStyle())
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(resolvedAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(resolvedAccent.opacity(0.12), in: Capsule())
            }
        }
    }
}

// MARK: - Surface Card

struct SurSurfaceCard<Content: View>: View {
    var cornerRadius: CGFloat = SurTokens.Radius.card
    var tint: Color? = nil
    var padding: CGFloat = SurTokens.Spacing.md
    @ViewBuilder let content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content()
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(SurTokens.Colors.surfaceElevated(colorScheme))
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            tint.opacity(colorScheme == .dark ? 0.16 : 0.10),
                                            .clear
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(SurTokens.Colors.stroke(colorScheme), lineWidth: 1)
                    }
            }
    }
}

// MARK: - Cover Card & List Row

struct SurCoverCard: View {
    let title: String
    var subtitle: String? = nil
    let artworkURL: URL?
    var artworkData: Data? = nil
    var size: CGFloat = 156
    var cornerRadius: CGFloat = SurTokens.Radius.md
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtworkView(data: artworkData, artworkURL: artworkURL, cornerRadius: cornerRadius, shadowRadius: isHovered ? 14 : 7)
                .frame(width: size, height: size)
                .scaleEffect(isHovered && !reduceMotion ? 1.02 : 1.0)
                .animation(reduceMotion ? nil : SurTokens.Motion.press, value: isHovered)

            Text(title)
                .font(SurTokens.TypeScale.rowTitle)
                .foregroundStyle(.primary)
                .lineLimit(1)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(SurTokens.TypeScale.rowSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: size, alignment: .leading)
        .onHover { isHovered = $0 }
    }
}

struct SurListRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    let artworkURL: URL?
    var artworkData: Data? = nil
    var isCurrent: Bool = false
    var isPlaying: Bool = false
    @ViewBuilder var trailing: () -> Trailing

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: SurTokens.Spacing.sm) {
            ZStack {
                ArtworkView(data: artworkData, artworkURL: artworkURL, cornerRadius: SurTokens.Radius.sm)
                    .frame(width: 40, height: 40)
                if isCurrent {
                    RoundedRectangle(cornerRadius: SurTokens.Radius.sm, style: .continuous)
                        .fill(.black.opacity(0.42))
                    SurPlayingBars(isPlaying: isPlaying)
                }
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SurTokens.TypeScale.rowTitle)
                    .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(SurTokens.TypeScale.rowSubtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, SurTokens.Spacing.sm)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: SurTokens.Radius.md, style: .continuous)
                .fill(isHovered ? SurTokens.Colors.surfaceHover(colorScheme) : (isCurrent ? SurTokens.Colors.surfaceSubtle(colorScheme) : .clear))
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }
}

// MARK: - Pill Chip

struct SurPillChip: View {
    let title: String
    var systemImage: String? = nil
    var isSelected: Bool = false
    var accent: Color? = nil
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @MainActor
    private var resolvedAccent: Color {
        accent ?? SurTokens.Colors.accent
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.caption.weight(.semibold))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    Capsule().fill(resolvedAccent)
                } else {
                    Capsule()
                        .fill(isHovered ? SurTokens.Colors.surfaceHover(colorScheme) : SurTokens.Colors.surfaceElevated(colorScheme))
                        .overlay(
                            Capsule().strokeBorder(SurTokens.Colors.stroke(colorScheme), lineWidth: 1)
                        )
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(SurPressScaleButtonStyle())
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : SurTokens.Motion.press, value: isSelected)
    }
}

// MARK: - Round Icon Button

struct SurRoundIconButton: View {
    let systemImage: String
    var size: CGFloat = 32
    var iconSize: CGFloat = 13
    var isActive: Bool = false
    var accent: Color? = nil
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    @MainActor
    private var resolvedAccent: Color {
        accent ?? SurTokens.Colors.accent
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isActive ? .white : .primary)
                .frame(width: size, height: size)
                .background {
                    if isActive {
                        Circle().fill(resolvedAccent)
                    } else {
                        Circle()
                            .fill(isHovered ? SurTokens.Colors.surfaceHover(colorScheme) : SurTokens.Colors.surfaceElevated(colorScheme))
                            .overlay(
                                Circle().strokeBorder(SurTokens.Colors.stroke(colorScheme), lineWidth: 1)
                            )
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.90))
        .onHover { isHovered = $0 }
    }
}

// MARK: - Animated Playing Bars

struct SurPlayingBars: View {
    var isPlaying: Bool = true
    var color: Color? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: Bool = false

    var body: some View {
        let resolvedColor = color ?? Color.appleMusicRed
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(0..<3, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(resolvedColor)
                    .frame(
                        width: 3,
                        height: isPlaying && !reduceMotion
                            ? (phase ? [13, 7, 11][idx] : [5, 14, 8][idx])
                            : [9, 13, 7][idx]
                    )
            }
        }
        .frame(width: 14, height: 15, alignment: .bottom)
        .onAppear {
            guard isPlaying, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) {
                phase.toggle()
            }
        }
    }
}

// MARK: - Horizontal Shelf with Hover Scroll Arrows

struct SurHorizontalShelf<Content: View>: View {
    let itemCount: Int
    var spacing: CGFloat = 16
    @ViewBuilder let content: () -> Content

    @State private var isHovered = false
    @State private var scrollOffsetIndex: Int = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ZStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: spacing) {
                        content()
                    }
                    .padding(.vertical, 2)
                }

                if isHovered && itemCount > 3 {
                    HStack {
                        SurRoundIconButton(systemImage: "chevron.left", size: 30, iconSize: 12) {
                            let target = max(0, scrollOffsetIndex - 3)
                            scrollOffsetIndex = target
                            withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                                proxy.scrollTo(target, anchor: .leading)
                            }
                        }
                        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                        .opacity(scrollOffsetIndex > 0 ? 1 : 0.4)

                        Spacer()

                        SurRoundIconButton(systemImage: "chevron.right", size: 30, iconSize: 12) {
                            let target = min(max(0, itemCount - 1), scrollOffsetIndex + 3)
                            scrollOffsetIndex = target
                            withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                                proxy.scrollTo(target, anchor: .trailing)
                            }
                        }
                        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                    }
                    .padding(.horizontal, 6)
                    .transition(.opacity)
                }
            }
            .onHover { hovering in
                withAnimation(reduceMotion ? nil : SurTokens.Motion.press) {
                    isHovered = hovering
                }
            }
        }
    }
}

// MARK: - Empty State & Skeleton

struct SurSkeletonBox: View {
    var cornerRadius: CGFloat = SurTokens.Radius.md
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(SurTokens.Colors.surfaceElevated(colorScheme))
    }
}

struct SurEmptyState: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        SurSurfaceCard(padding: SurTokens.Spacing.lg) {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Color.appleMusicRed)
                Text(title)
                    .font(SurTokens.TypeScale.cardTitle)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(.borderedProminent)
                        .tint(Color.appleMusicRed)
                        .controlSize(.regular)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
    }
}
