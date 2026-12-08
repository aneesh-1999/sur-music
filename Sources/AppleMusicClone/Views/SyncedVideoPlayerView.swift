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
    private var statusObserver: NSKeyValueObservation?
    private var failedStreamIDs: Set<Int> = []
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

    func loadCustomYouTubeVideo(_ input: String, currentTime: TimeInterval, isPlaying: Bool, rate: Float) {
        guard let videoId = LastWaveOnlineService.extractVideoId(from: input) else {
            errorMessage = "Please enter a valid YouTube link or 11-character video ID."
            return
        }

        stopAndClear()
        let key = "custom|\(videoId)"
        loadedTrackKey = key
        isLoading = true
        errorMessage = nil

        loadTask = Task { [weak self] in
            do {
                let resolved = try await LastWaveOnlineService.shared.resolveDirectYouTubeVideo(videoId: videoId)
                guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
                self.bundle = resolved
                let preferred = self.preferredStream(in: resolved)
                self.startStream(preferred, at: currentTime, isPlaying: isPlaying, rate: rate)
            } catch {
                guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
                self.isLoading = false
                self.errorMessage = "Could not load video from that YouTube link."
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
        failedStreamIDs.removeAll()
        startStream(option, at: currentTime, isPlaying: isPlaying, rate: rate)
    }

    private func preferredStream(in bundle: LastWaveOnlineService.VideoStreamBundle) -> LastWaveOnlineService.VideoStreamOption {
        let pref = AppPreferences.shared.preferredVideoQuality
        // Load the 1080p H.264 variant directly; the master playlist's ABR can sit at 240p.
        if (pref.targetHeight ?? 2160) >= 1080,
           let locked = bundle.streams.first(where: { $0.isHLS && $0.isAVC && $0.height == 1080 && $0.id != bundle.masterHLSStream?.id }) {
            return locked
        }
        guard let targetHeight = pref.targetHeight else {
            return bundle.masterHLSStream ?? bundle.streams.first ?? bundle.defaultStream
        }
        if targetHeight >= 1080, let master = bundle.masterHLSStream {
            return master
        }
        return bundle.streams.first(where: { $0.height == targetHeight && $0.isHLS })
            ?? bundle.streams.first(where: { $0.height == targetHeight })
            ?? bundle.streams.first(where: { $0.height <= targetHeight && $0.isHLS })
            ?? bundle.streams.first(where: { $0.height <= targetHeight })
            ?? bundle.masterHLSStream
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
        statusObserver?.invalidate()
        statusObserver = nil
        failedStreamIDs.removeAll()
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

        print("[SurMusic Video] Starting stream: client=\(option.clientName) quality=\(option.qualityLabel) height=\(option.height) isHLS=\(option.isHLS) isAVC=\(option.isAVC) url=\(option.url.host ?? "")")

        let asset = AVURLAsset(
            url: option.url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": option.headers]
        )
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 2.0
        if option.isHLS, let targetH = AppPreferences.shared.preferredVideoQuality.targetHeight {
            let maxW = Double(targetH) * (16.0 / 9.0)
            item.preferredMaximumResolution = CGSize(width: maxW, height: Double(targetH))
        }

        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            Task { @MainActor [weak self] in
                guard let self, self.videoPlayer?.currentItem === observedItem else { return }
                if observedItem.status == .readyToPlay {
                    let size = observedItem.presentationSize
                    print("[SurMusic Video] ReadyToPlay: client=\(option.clientName) selected=\(option.qualityLabel) presentationSize=\(Int(size.width))x\(Int(size.height))")
                    for track in observedItem.tracks where track.assetTrack?.mediaType == .audio {
                        track.isEnabled = false
                    }
                    self.videoPlayer?.isMuted = true
                    self.videoPlayer?.volume = 0.0
                } else if observedItem.status == .failed {
                    let errDesc = observedItem.error?.localizedDescription ?? "unknown error"
                    let errLog = observedItem.errorLog()?.events.last?.errorComment ?? ""
                    print("[SurMusic Video] AVPlayerItem FAILED: client=\(option.clientName) quality=\(option.qualityLabel) error=\(errDesc) log=\(errLog)")
                    if let fallback = self.nextFallbackStream(after: option) {
                        print("[SurMusic Video] Falling back to: client=\(fallback.clientName) quality=\(fallback.qualityLabel)")
                        self.startStream(fallback, at: time, isPlaying: isPlaying, rate: rate)
                    } else {
                        self.isLoading = false
                        self.errorMessage = "Video stream failed to play (\(errDesc))."
                    }
                }
            }
        }

        let player = videoPlayer ?? AVPlayer()
        player.isMuted = true
        player.volume = 0.0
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

    private func nextFallbackStream(after failed: LastWaveOnlineService.VideoStreamOption) -> LastWaveOnlineService.VideoStreamOption? {
        guard let streams = bundle?.streams else { return nil }
        // Never retry a stream that already failed, otherwise two bad streams loop forever.
        failedStreamIDs.insert(failed.id)
        let candidates = streams.filter { !failedStreamIDs.contains($0.id) }
        if let master = bundle?.masterHLSStream, !failedStreamIDs.contains(master.id) {
            return master
        }
        // Prefer another HLS stream <= failed height, then non-360p AVC, then 360p as last fallback
        return candidates.first(where: { $0.isHLS && $0.height <= failed.height && $0.height > 360 })
            ?? candidates.first(where: { $0.height < failed.height && $0.height > 360 && $0.isAVC })
            ?? candidates.first(where: { $0.height == 360 })
            ?? candidates.last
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
