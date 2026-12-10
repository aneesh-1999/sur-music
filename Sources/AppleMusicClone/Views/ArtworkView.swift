import SwiftUI
import AppKit
import ImageIO

extension Color {
    /// Sur Music signature accent color (defaults to Electric Violet #7C5CFF, customizable in Settings).
    @MainActor
    static var appleMusicRed: Color {
        AppPreferences.shared.accentTheme.color
    }
}

extension View {
    /// Uses SwiftUI's native Liquid Glass (`glassEffect`) on macOS 26+, falling back to
    /// `ultraThinMaterial` with specular rim highlights on macOS 14 and 15.
    @ViewBuilder
    func liquidGlass<S: InsettableShape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self
                .background {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    .white.opacity(interactive ? 0.16 : 0.11),
                                    .white.opacity(0.03),
                                    .clear
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                    .allowsHitTesting(false)
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(interactive ? 0.48 : 0.38),
                                .white.opacity(0.14),
                                .white.opacity(0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
                    .allowsHitTesting(false)
                }
        }
    }
}

/// High-speed in-memory + disk artwork cache with inflight request deduplication.
@MainActor
final class ArtworkImageCache {
    static let shared = ArtworkImageCache()

    private let memoryCache: NSCache<NSURL, NSImage> = {
        let c = NSCache<NSURL, NSImage>()
        c.countLimit = 450
        c.totalCostLimit = 120 * 1024 * 1024
        return c
    }()

    private let dataCache: NSCache<NSData, NSImage> = {
        let c = NSCache<NSData, NSImage>()
        c.countLimit = 150
        return c
    }()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(
            memoryCapacity: 80 * 1024 * 1024,
            diskCapacity: 400 * 1024 * 1024,
            diskPath: "SurMusicArtworkCache"
        )
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 12
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    private var inflight: [URL: Task<NSImage?, Never>] = [:]

    func cachedImage(for url: URL) -> NSImage? {
        memoryCache.object(forKey: url as NSURL)
    }

    func cachedImage(for data: Data) -> NSImage? {
        let key = data as NSData
        if let hit = dataCache.object(forKey: key) {
            return hit
        }
        guard let decoded = NSImage(data: data) else { return nil }
        dataCache.setObject(decoded, forKey: key)
        return decoded
    }

    func loadImage(for url: URL) async -> NSImage? {
        if let hit = memoryCache.object(forKey: url as NSURL) {
            return hit
        }
        if let existing = inflight[url] {
            return await existing.value
        }

        let session = self.session
        let task = Task<NSImage?, Never> {
            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad
            guard let (data, _) = try? await session.data(for: request) else {
                return nil
            }
            // Decode & downsample off the main actor for silky-smooth scrolling and lower memory use
            let decoded = await Task.detached(priority: .utility) { () -> NSImage? in
                if let src = CGImageSourceCreateWithData(data as CFData, nil) {
                    let opts: [CFString: Any] = [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceShouldCacheImmediately: true,
                        kCGImageSourceThumbnailMaxPixelSize: 640
                    ]
                    if let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                        return NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
                    }
                }
                return NSImage(data: data)
            }.value
            return decoded
        }

        inflight[url] = task
        let image = await task.value
        inflight[url] = nil

        if let image {
            let cost = Int(image.size.width * image.size.height * 4)
            memoryCache.setObject(image, forKey: url as NSURL, cost: max(cost, 1))
        }
        return image
    }

    func prefetch(urls: [URL]) {
        for url in urls.prefix(36) {
            if memoryCache.object(forKey: url as NSURL) != nil || inflight[url] != nil {
                continue
            }
            Task { _ = await loadImage(for: url) }
        }
    }
}

private struct CachedRemoteArtwork<Placeholder: View>: View {
    let url: URL
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var loadedImage: NSImage?

    var body: some View {
        let displayImage = loadedImage ?? ArtworkImageCache.shared.cachedImage(for: url)
        Group {
            if let displayImage {
                Image(nsImage: displayImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            if let hit = ArtworkImageCache.shared.cachedImage(for: url) {
                loadedImage = hit
                return
            }
            loadedImage = await ArtworkImageCache.shared.loadImage(for: url)
        }
    }
}

/// Renders album artwork with a clean Apple Music-style placeholder when artwork is absent.
struct ArtworkView: View {
    let data: Data?
    var artworkURL: URL? = nil
    var cornerRadius: CGFloat = 8
    var shadowRadius: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.clear
            .overlay {
                Group {
                    if let data, let nsImage = ArtworkImageCache.shared.cachedImage(for: data) {
                        Image(nsImage: nsImage)
                            .resizable()
                            .scaledToFill()
                    } else if let artworkURL {
                        CachedRemoteArtwork(url: artworkURL) {
                            placeholder
                        }
                    } else {
                        placeholder
                    }
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.10), lineWidth: 0.6)
            )
            .shadow(color: .black.opacity(shadowRadius > 0 ? 0.25 : 0), radius: shadowRadius, y: shadowRadius / 2)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: artworkURL)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: data)
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(white: 0.24),
                    Color(white: 0.14)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "music.note")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
        }
    }
}

/// 2x2 collage artwork for playlists, or custom uploaded photo when set.
struct PlaylistArtworkView: View {
    let tracks: [Track]
    var customArtworkData: Data? = nil
    var cornerRadius: CGFloat = 10

    private enum ArtworkSource: Hashable {
        case data(Data)
        case url(URL)
    }

    private var sources: [ArtworkSource] {
        var seen = Set<ArtworkSource>()
        var result: [ArtworkSource] = []
        for track in tracks {
            if let data = track.artworkData {
                let src = ArtworkSource.data(data)
                if seen.insert(src).inserted {
                    result.append(src)
                }
            } else if let url = track.artworkURL {
                let src = ArtworkSource.url(url)
                if seen.insert(src).inserted {
                    result.append(src)
                }
            }
            if result.count == 4 { break }
        }
        return result
    }

    var body: some View {
        if let customArtworkData {
            ArtworkView(data: customArtworkData, cornerRadius: cornerRadius)
        } else {
            let items = sources
            if items.count >= 4 {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                    ForEach(0..<4, id: \.self) { index in
                        switch items[index] {
                        case .data(let data):
                            ArtworkView(data: data, cornerRadius: 0).aspectRatio(1, contentMode: .fill)
                        case .url(let url):
                            ArtworkView(data: nil, artworkURL: url, cornerRadius: 0).aspectRatio(1, contentMode: .fill)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.08), lineWidth: 0.5)
                )
            } else if let first = items.first {
                switch first {
                case .data(let data):
                    ArtworkView(data: data, cornerRadius: cornerRadius)
                case .url(let url):
                    ArtworkView(data: nil, artworkURL: url, cornerRadius: cornerRadius)
                }
            } else {
                ArtworkView(data: nil, cornerRadius: cornerRadius)
            }
        }
    }
}

// MARK: - Focus-Safe AppKit Search TextField & Liquid Glass Search Bar

final class FlexibleSearchNSTextField: NSTextField {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 22)
    }
}

/// AppKit-backed single-line search field immune to SwiftUI tab-remount @FocusState loss.
struct NativeSearchTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var fontSize: CGFloat = 13.5
    @Binding var focusRequestID: Int
    var onSubmit: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> FlexibleSearchNSTextField {
        let field = FlexibleSearchNSTextField()
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = true
        field.isSelectable = true
        field.font = .systemFont(ofSize: fontSize, weight: .regular)
        field.textColor = .labelColor
        field.placeholderString = placeholder
        field.lineBreakMode = .byTruncatingTail
        field.cell?.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.stringValue = text
        return field
    }

    func updateNSView(_ nsView: FlexibleSearchNSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.placeholderString != placeholder {
            nsView.placeholderString = placeholder
        }
        if nsView.stringValue != text {
            nsView.stringValue = text
            if let editor = nsView.currentEditor() {
                editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            }
        }
        if context.coordinator.lastFocusRequestID != focusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NativeSearchTextField
        var lastFocusRequestID: Int = 0

        init(_ parent: NativeSearchTextField) {
            self.parent = parent
            self.lastFocusRequestID = parent.focusRequestID
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            if parent.text != field.stringValue {
                parent.text = field.stringValue
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit?()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                control.window?.makeFirstResponder(nil)
                return true
            }
            return false
        }
    }
}

/// Reusable Liquid Glass search bar with reliable click-to-focus, Clear button, and Voice Search microphone.
struct LiquidSearchBar: View {
    @Binding var text: String
    var placeholder: String = "Search songs, artists, or speak..."
    var fontSize: CGFloat = 13.5
    var voiceRecognizer: VoiceSearchRecognizer? = nil
    var showSearchButton: Bool = false
    var isSearching: Bool = false
    @Binding var focusRequestID: Int
    var onSubmit: (() -> Void)? = nil
    var onClear: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Button {
                focusRequestID &+= 1
            } label: {
                Group {
                    if isSearching {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.75)
                    } else {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 20, height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            NativeSearchTextField(
                text: $text,
                placeholder: placeholder,
                fontSize: fontSize,
                focusRequestID: $focusRequestID,
                onSubmit: onSubmit
            )
            .frame(maxWidth: .infinity, minHeight: 24)

            if !text.isEmpty {
                Button {
                    if let onClear {
                        onClear()
                    } else {
                        text = ""
                    }
                    focusRequestID &+= 1
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Clear Search")
            }

            if let voiceRecognizer {
                Button {
                    voiceRecognizer.toggleListening(
                        onTranscript: { transcript in
                            text = transcript
                        },
                        onCommit: {
                            onSubmit?()
                        }
                    )
                } label: {
                    ZStack {
                        if voiceRecognizer.isListening {
                            Circle()
                                .fill(Color.appleMusicRed.opacity(0.28))
                                .frame(width: 30, height: 30)
                                .scaleEffect(1.0 + CGFloat(voiceRecognizer.audioLevel) * 0.45)
                                .animation(.easeOut(duration: 0.08), value: voiceRecognizer.audioLevel)
                        }
                        Circle()
                            .fill(voiceRecognizer.isListening ? Color.appleMusicRed : Color.appleMusicRed.opacity(0.14))
                            .frame(width: 28, height: 28)

                        Image(systemName: voiceRecognizer.isListening ? "waveform" : "mic.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(voiceRecognizer.isListening ? .white : Color.appleMusicRed)
                    }
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(voiceRecognizer.isListening ? "Stop Voice Search" : "Search by Voice")
            }

            if showSearchButton {
                Button {
                    onSubmit?()
                } label: {
                    Text("Search")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                      ? Color.gray.opacity(0.35)
                                      : Color.appleMusicRed)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .liquidGlass(in: Capsule(), interactive: true)
    }
}

/// Live feedback pill for Voice Search (listening indicator, live transcript, permission & Dictation fallback).
struct VoiceSearchStatusBanner: View {
    var voiceRecognizer: VoiceSearchRecognizer
    var onUseSystemDictation: (() -> Void)? = nil

    var body: some View {
        if voiceRecognizer.isListening {
            HStack(spacing: 10) {
                Circle()
                    .fill(Color.appleMusicRed)
                    .frame(width: 8, height: 8)
                    .scaleEffect(0.9 + CGFloat(voiceRecognizer.audioLevel) * 0.6)
                    .animation(.easeOut(duration: 0.08), value: voiceRecognizer.audioLevel)

                Text(voiceRecognizer.liveTranscript.isEmpty
                     ? "Listening… Speak a song or artist name"
                     : "“\(voiceRecognizer.liveTranscript)”")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer()

                Button {
                    voiceRecognizer.stopListening()
                } label: {
                    Text("Done")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.appleMusicRed, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .liquidGlass(in: Capsule())
        } else if let error = voiceRecognizer.errorMessage {
            HStack(spacing: 10) {
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.appleMusicRed)

                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Spacer()

                if voiceRecognizer.needsMicrophoneSettings || voiceRecognizer.needsSpeechSettings {
                    Button {
                        voiceRecognizer.openPrivacySettings()
                    } label: {
                        Text("Open Settings")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.appleMusicRed, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let onUseSystemDictation {
                    Button {
                        voiceRecognizer.dismissError()
                        onUseSystemDictation()
                    } label: {
                        Text("Mac Dictation")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .liquidGlass(in: Capsule(), interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    voiceRecognizer.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
