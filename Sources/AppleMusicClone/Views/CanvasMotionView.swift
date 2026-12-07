import SwiftUI
import AppKit
import AVFoundation

/// Seamless, muted, looping Motion Artwork / Canvas player using AVPlayer + AVPlayerLayer
/// with NotificationCenter end-of-item looping (supports both HLS .m3u8 and progressive .mp4).
struct CanvasMotionView: View {
    let url: URL
    var isPlaying: Bool = true
    var cornerRadius: CGFloat = 24

    @State private var isReady = false

    var body: some View {
        CanvasPlayerRepresentable(
            url: url,
            isPlaying: isPlaying,
            onReady: {
                withAnimation(.easeInOut(duration: 0.45)) {
                    isReady = true
                }
            }
        )
        .opacity(isReady ? 1.0 : 0.0)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
        .onChange(of: url) { _, _ in
            isReady = false
        }
    }
}

private struct CanvasPlayerRepresentable: NSViewRepresentable {
    let url: URL
    let isPlaying: Bool
    let onReady: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onReady: onReady)
    }

    func makeNSView(context: Context) -> CanvasNSView {
        let view = CanvasNSView()
        context.coordinator.attach(to: view, url: url, isPlaying: isPlaying)
        return view
    }

    func updateNSView(_ nsView: CanvasNSView, context: Context) {
        context.coordinator.update(url: url, isPlaying: isPlaying)
    }

    static func dismantleNSView(_ nsView: CanvasNSView, coordinator: Coordinator) {
        coordinator.teardown()
    }

    final class CanvasNSView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer = playerLayer
            playerLayer.videoGravity = .resizeAspectFill
            playerLayer.backgroundColor = NSColor.clear.cgColor
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layout() {
            super.layout()
            playerLayer.frame = bounds
        }
    }

    @MainActor
    final class Coordinator {
        private var player: AVPlayer?
        private var itemStatusObserver: NSKeyValueObservation?
        private var endObserver: NSObjectProtocol?
        private var loadedURL: URL?
        private weak var hostedView: CanvasNSView?
        private let onReady: () -> Void

        init(onReady: @escaping () -> Void) {
            self.onReady = onReady
        }

        func attach(to view: CanvasNSView, url: URL, isPlaying: Bool) {
            self.hostedView = view
            load(url: url, isPlaying: isPlaying)
        }

        func update(url: URL, isPlaying: Bool) {
            if loadedURL != url {
                load(url: url, isPlaying: isPlaying)
                return
            }
            if isPlaying {
                player?.play()
            } else {
                player?.pause()
            }
        }

        private func load(url: URL, isPlaying: Bool) {
            teardown()
            loadedURL = url

            let item = AVPlayerItem(url: url)
            item.preferredForwardBufferDuration = 2.0

            let avPlayer = AVPlayer(playerItem: item)
            avPlayer.isMuted = true
            avPlayer.automaticallyWaitsToMinimizeStalling = false
            avPlayer.actionAtItemEnd = .none

            self.player = avPlayer
            hostedView?.playerLayer.player = avPlayer

            itemStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
                if observedItem.status == .readyToPlay {
                    Task { @MainActor [weak self] in
                        self?.onReady()
                    }
                }
            }

            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak avPlayer] _ in
                Task { @MainActor in
                    avPlayer?.seek(to: .zero)
                    avPlayer?.play()
                }
            }

            if isPlaying {
                avPlayer.play()
            }
        }

        func teardown() {
            itemStatusObserver?.invalidate()
            itemStatusObserver = nil
            if let endObserver {
                NotificationCenter.default.removeObserver(endObserver)
                self.endObserver = nil
            }
            player?.pause()
            player?.replaceCurrentItem(with: nil)
            player = nil
            hostedView?.playerLayer.player = nil
            loadedURL = nil
        }
    }
}
