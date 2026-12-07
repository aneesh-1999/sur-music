import SwiftUI
import AppKit
import AVFoundation
import Observation

/// Muted, clock-synchronized Music Video player modeled after LastWave-native's SyncedVideoViewModel.
/// Audio stays on AudioPlayerEngine uninterrupted; this controller drives a lightweight AVPlayerLayer.
@MainActor
@Observable
final class SyncedVideoController {
    private(set) var videoPlayer: AVPlayer?
    private(set) var bundle: LastWaveOnlineService.VideoStreamBundle?
    private(set) var selectedStream: LastWaveOnlineService.VideoStreamOption?
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?

    private var loadedTrackKey: String?
    private var loadTask: Task<Void, Never>?
    private var isInitialSeekPending: Bool = false
    private var lastAutoSeekDate: Date = .distantPast

    func loadIfNeeded(for track: Track?, currentTime: TimeInterval, isPlaying: Bool, rate: Float) {
        guard let track, let videoId = track.videoId else {
            stopAndClear()
            errorMessage = "Music Video is only available for online tracks."
            return
        }

        let key = "\(videoId)|\(track.title)"
        if loadedTrackKey == key && (videoPlayer != nil || isLoading) {
            return
        }

        stopAndClear()
        loadedTrackKey = key
        isLoading = true
        errorMessage = nil

        loadTask = Task { [weak self] in
            do {
                let resolved = try await LastWaveOnlineService.shared.resolveVideoStreams(
                    videoId: videoId,
                    title: track.title,
                    artist: track.artist
                )
                guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
                self.bundle = resolved
                let preferred = self.preferredStream(in: resolved)
                self.startStream(preferred, at: currentTime, isPlaying: isPlaying, rate: rate)
            } catch {
                guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
                self.isLoading = false
                self.errorMessage = "No music video stream was found for \"\(track.title)\"."
            }
        }
    }

    func selectQuality(_ option: LastWaveOnlineService.VideoStreamOption, at currentTime: TimeInterval, isPlaying: Bool, rate: Float) {
        if let pref = VideoQualityPreference.allCases.first(where: { $0.targetHeight == option.height }) {
            AppPreferences.shared.preferredVideoQuality = pref
        } else if option.height >= 1440 {
            AppPreferences.shared.preferredVideoQuality = .highest
        }
        guard selectedStream?.id != option.id else { return }
        startStream(option, at: currentTime, isPlaying: isPlaying, rate: rate)
    }

    private func preferredStream(in bundle: LastWaveOnlineService.VideoStreamBundle) -> LastWaveOnlineService.VideoStreamOption {
        let pref = AppPreferences.shared.preferredVideoQuality
        guard let targetHeight = pref.targetHeight else {
            return bundle.streams.first ?? bundle.defaultStream
        }
        return bundle.streams.first(where: { $0.height == targetHeight })
            ?? bundle.streams.first(where: { $0.height <= targetHeight })
            ?? bundle.streams.last
            ?? bundle.defaultStream
    }

    func sync(to time: TimeInterval, isPlaying: Bool, rate: Float, forceSeek: Bool = false) {
        guard let videoPlayer else { return }
        let targetTime = time + (bundle?.introOffsetSeconds ?? 0)

        if isPlaying {
            if abs(videoPlayer.rate - rate) > 0.05 || videoPlayer.timeControlStatus == .paused {
                videoPlayer.playImmediately(atRate: rate)
            }
        } else if videoPlayer.timeControlStatus != .paused {
            videoPlayer.pause()
        }

        let videoTime = CMTimeGetSeconds(videoPlayer.currentTime())
        if forceSeek {
            lastAutoSeekDate = Date()
            let target = CMTime(seconds: max(0, targetTime), preferredTimescale: 600)
            videoPlayer.seek(
                to: target,
                toleranceBefore: .init(seconds: 0.2, preferredTimescale: 600),
                toleranceAfter: .init(seconds: 0.2, preferredTimescale: 600)
            )
            return
        }

        // Avoid seek thrashing while initial seek or buffering is in progress
        guard !isInitialSeekPending,
              videoPlayer.timeControlStatus != .waitingToPlayAtSpecifiedRate,
              Date().timeIntervalSince(lastAutoSeekDate) > 1.8,
              !videoTime.isFinite || abs(videoTime - targetTime) > 1.1 else {
            return
        }

        lastAutoSeekDate = Date()
        let target = CMTime(seconds: max(0, targetTime), preferredTimescale: 600)
        videoPlayer.seek(
            to: target,
            toleranceBefore: .init(seconds: 0.25, preferredTimescale: 600),
            toleranceAfter: .init(seconds: 0.25, preferredTimescale: 600)
        )
    }

    func stopAndClear() {
        loadTask?.cancel()
        loadTask = nil
        videoPlayer?.pause()
        videoPlayer?.replaceCurrentItem(with: nil)
        videoPlayer = nil
        bundle = nil
        selectedStream = nil
        loadedTrackKey = nil
        isLoading = false
        errorMessage = nil
    }

    private func startStream(_ option: LastWaveOnlineService.VideoStreamOption, at time: TimeInterval, isPlaying: Bool, rate: Float) {
        selectedStream = option
        isLoading = true

        let asset = AVURLAsset(
            url: option.url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": option.headers]
        )
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 6.0

        let player = videoPlayer ?? AVPlayer()
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = false
        player.replaceCurrentItem(with: item)
        videoPlayer = player

        isInitialSeekPending = true
        lastAutoSeekDate = Date()
        let targetTime = time + (bundle?.introOffsetSeconds ?? 0)
        let target = CMTime(seconds: max(0, targetTime), preferredTimescale: 600)
        player.seek(
            to: target,
            toleranceBefore: .init(seconds: 0.25, preferredTimescale: 600),
            toleranceAfter: .init(seconds: 0.25, preferredTimescale: 600)
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isInitialSeekPending = false
                self.isLoading = false
                if isPlaying {
                    player.playImmediately(atRate: rate)
                }
            }
        }
    }
}

/// Pure AppKit AVPlayerLayer wrapper (avoids AVKit AVPlayerView crashes/overhead in SwiftUI).
struct NativeVideoLayerView: NSViewRepresentable {
    let player: AVPlayer?

    func makeNSView(context: Context) -> PlayerLayerNSView {
        let view = PlayerLayerNSView()
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        return view
    }

    func updateNSView(_ nsView: PlayerLayerNSView, context: Context) {
        if nsView.playerLayer.player !== player {
            nsView.playerLayer.player = player
        }
    }

    final class PlayerLayerNSView: NSView {
        let playerLayer = AVPlayerLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer = playerLayer
            playerLayer.backgroundColor = NSColor.black.cgColor
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layout() {
            super.layout()
            playerLayer.frame = bounds
        }
    }
}
