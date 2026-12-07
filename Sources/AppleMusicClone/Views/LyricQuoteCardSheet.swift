import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum LyricCardTheme: String, CaseIterable, Identifiable {
    case artworkBlur = "Artwork"
    case midnight = "Midnight"
    case crimson = "Crimson"
    case frostedLight = "Light"

    var id: String { rawValue }
}

/// Renders a high-resolution, shareable Apple Music-style lyric quote card PNG.
struct LyricQuoteCardCanvas: View {
    let track: Track
    let lines: [String]
    let artworkImage: NSImage?
    let theme: LyricCardTheme

    private var isLightTheme: Bool {
        theme == .frostedLight
    }

    var body: some View {
        ZStack {
            cardBackground

            VStack(alignment: .leading, spacing: 22) {
                // Header: Artwork + Song Info
                HStack(spacing: 14) {
                    Group {
                        if let artworkImage {
                            Image(nsImage: artworkImage)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            ZStack {
                                LinearGradient(
                                    colors: [Color.appleMusicRed.opacity(0.85), Color.purple.opacity(0.75)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                Image(systemName: "music.note")
                                    .font(.title2)
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                        }
                    }
                    .frame(width: 58, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 4)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(isLightTheme ? Color.black.opacity(0.92) : .white)
                            .lineLimit(2)

                        Text(track.artist)
                            .font(.system(size: 13.5, weight: .medium, design: .rounded))
                            .foregroundStyle(isLightTheme ? Color.black.opacity(0.62) : .white.opacity(0.74))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }

                Spacer(minLength: 8)

                // Quoted Lyric Lines
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: lines.count <= 2 ? 25 : 21, weight: .bold, design: .rounded))
                            .foregroundStyle(isLightTheme ? Color.black.opacity(0.94) : .white)
                            .fixedSize(horizontal: false, vertical: true)
                            .shadow(color: isLightTheme ? .clear : .black.opacity(0.22), radius: 6, y: 2)
                    }
                }

                Spacer(minLength: 8)

                // Footer Badge
                HStack(spacing: 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isLightTheme ? Color.appleMusicRed : .white.opacity(0.85))
                    Text("Sur Music")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(isLightTheme ? Color.black.opacity(0.68) : .white.opacity(0.82))
                    Spacer()
                    Image(systemName: "quote.closing")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isLightTheme ? Color.black.opacity(0.25) : .white.opacity(0.32))
                }
            }
            .padding(28)
        }
        .frame(width: 420, height: 500)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    @ViewBuilder
    private var cardBackground: some View {
        switch theme {
        case .artworkBlur:
            ZStack {
                if let artworkImage {
                    Image(nsImage: artworkImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 420, height: 500)
                        .blur(radius: 42)
                        .saturation(1.45)
                        .scaleEffect(1.2)
                    LinearGradient(
                        colors: [.black.opacity(0.42), .black.opacity(0.68)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else {
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.10, blue: 0.22), Color(red: 0.06, green: 0.06, blue: 0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        case .midnight:
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.12, blue: 0.16), Color(red: 0.04, green: 0.04, blue: 0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .crimson:
            LinearGradient(
                colors: [Color.appleMusicRed.opacity(0.95), Color(red: 0.36, green: 0.04, blue: 0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .frostedLight:
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.96, blue: 0.98), Color(red: 0.89, green: 0.90, blue: 0.94)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if let artworkImage {
                    Image(nsImage: artworkImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 420, height: 500)
                        .blur(radius: 64)
                        .opacity(0.16)
                }
            }
        }
    }
}

/// Interactive sheet for customizing and exporting a lyric quote card as PNG or copying to clipboard.
@MainActor
final class LyricQuoteWindowController: NSObject, NSWindowDelegate {
    static let shared = LyricQuoteWindowController()
    private var window: NSWindow?

    func show(track: Track, lines: [String]) {
        close()

        let contentView = LyricQuoteCardSheet(
            track: track,
            lines: lines,
            onClose: { [weak self] in
                self?.close()
            }
        )
        let hostingController = NSHostingController(rootView: contentView)
        let win = NSWindow(contentViewController: hostingController)
        win.title = "Share Lyric Card"
        win.styleMask = [.titled, .closable]
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }

    func close() {
        window?.close()
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

struct LyricQuoteCardSheet: View {
    let track: Track
    let lines: [String]
    var onClose: () -> Void = {}

    @State private var selectedTheme: LyricCardTheme = .artworkBlur
    @State private var artworkImage: NSImage?
    @State private var copiedFeedback = false
    @State private var savedFeedback = false

    private func closeSheet() {
        onClose()
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 10) {
                Text("Share Lyric Card")
                    .font(.title3.weight(.bold))
                Spacer()
                SurMusicBrandLockup(iconSize: 24, fontSize: 14)
            }
            .background {
                Button("") { closeSheet() }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
            }

            LyricQuoteCardCanvas(
                track: track,
                lines: lines,
                artworkImage: artworkImage,
                theme: selectedTheme
            )
            .shadow(color: .black.opacity(0.35), radius: 22, y: 10)

            // Theme Picker
            HStack(spacing: 8) {
                ForEach(LyricCardTheme.allCases) { theme in
                    let isSelected = selectedTheme == theme
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedTheme = theme
                        }
                    } label: {
                        Text(theme.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isSelected ? .white : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(isSelected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Export Actions
            HStack(spacing: 12) {
                Button {
                    copyCardToClipboard()
                } label: {
                    Label(copiedFeedback ? "Copied!" : "Copy Image", systemImage: copiedFeedback ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.bordered)

                Button {
                    saveCardAsPNG()
                } label: {
                    Label(savedFeedback ? "Saved!" : "Save PNG…", systemImage: savedFeedback ? "checkmark" : "square.and.arrow.down")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.appleMusicRed)
            }
        }
        .padding(22)
        .frame(width: 470)
        .task(id: track.id) {
            await loadArtworkImage()
        }
    }

    private func loadArtworkImage() async {
        if let data = track.artworkData, let img = NSImage(data: data) {
            artworkImage = img
            return
        }
        if let url = track.artworkURL,
           let (data, _) = try? await URLSession.shared.data(from: url),
           let img = NSImage(data: data) {
            artworkImage = img
        }
    }

    @MainActor
    private func renderCardPNGData() -> (image: NSImage, pngData: Data)? {
        let canvas = LyricQuoteCardCanvas(
            track: track,
            lines: lines,
            artworkImage: artworkImage,
            theme: selectedTheme
        )
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 3.0
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        return (nsImage, png)
    }

    @MainActor
    private func copyCardToClipboard() {
        guard let rendered = renderCardPNGData() else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(rendered.pngData, forType: .png)
        pb.writeObjects([rendered.image])
        copiedFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            copiedFeedback = false
        }
    }

    @MainActor
    private func saveCardAsPNG() {
        guard let rendered = renderCardPNGData() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        let safeTitle = track.title.replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "\(safeTitle) - Lyrics.png"
        panel.begin { response in
            guard response == .OK, let dest = panel.url else { return }
            Task { @MainActor in
                try? rendered.pngData.write(to: dest)
                savedFeedback = true
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                savedFeedback = false
            }
        }
    }
}
