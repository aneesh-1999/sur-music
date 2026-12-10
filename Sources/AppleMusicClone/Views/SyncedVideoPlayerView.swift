import SwiftUI
import AppKit
import AVFoundation
import IOKit.pwr_mgt
import Observation
import WebKit

/// Option 3 Hybrid Music Video Controller:
/// 1. Native H.264 HLS in AVPlayer when available (>= 720p/1080p).
/// 2. Official YouTube IFrame Player API in a non-persistent WKWebView (valid HTTPS baseURL/referrer, no overlays, no cookies).
/// 3. 360p progressive MP4 in AVPlayer as final fallback if the IFrame embed errors.
@MainActor
@Observable
final class SyncedVideoController {
    enum ActiveBackend: Equatable {
        case none
        case avPlayer
        case youtubeIFrame(videoId: String)
    }

    private(set) var backend: ActiveBackend = .none
    private(set) var videoPlayer: AVPlayer?
    private(set) var bundle: LastWaveOnlineService.VideoStreamBundle?
    private(set) var selectedStream: LastWaveOnlineService.VideoStreamOption?
    fileprivate(set) var iframeQualityLabel: String = "HD"
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?
    private(set) var noSmoothStreamAvailable: Bool = false

    private var currentTrackRef: Track?
    private var transitionStartTime: CFAbsoluteTime = 0
    private var loggedFirstFrameForTransition: Bool = false
    private var resolvedVideoId: String?
    private var introOffsetSeconds: TimeInterval = 0
    private var expectedDuration: TimeInterval = 0
    fileprivate(set) var loadedTrackKey: String?
    private var loadTask: Task<Void, Never>?
    private var statusObserver: NSKeyValueObservation?
    private var failedStreamIDs: Set<Int> = []
    private var didTryIFrameForCurrentTrack: Bool = false
    private var isInitialSeekPending: Bool = false
    private var lastAutoSeekDate: Date = .distantPast
    private var displaySleepAssertionID: IOPMAssertionID = 0
    private var isPreventingDisplaySleep: Bool = false

    // YouTube IFrame state & bridge reference
    fileprivate weak var activeWebView: NonInteractiveIFrameWebView?
    fileprivate var iframeIsReady: Bool = false
    fileprivate var iframePlayerState: Int = -1 // -1 unstarted, 0 ended, 1 playing, 2 paused, 3 buffering, 5 cued
    fileprivate var iframeCurrentTime: TimeInterval = 0
    fileprivate var iframeDuration: TimeInterval = 0
    fileprivate var iframeAdPlaying: Bool = false
    fileprivate var iframeHasErrorOrSignInPrompt: Bool = false
    fileprivate var desiredTime: TimeInterval = 0
    fileprivate var desiredIsPlaying: Bool = false
    fileprivate var desiredRate: Float = 1.0

    var activeQualityDisplayLabel: String {
        switch backend {
        case .youtubeIFrame:
            return Self.prettyYouTubeQuality(iframeQualityLabel)
        case .avPlayer:
            return selectedStream?.qualityLabel ?? "360p"
        case .none:
            return AppPreferences.shared.videoPlaybackMode == .smooth ? "Smooth" : "HD"
        }
    }

    /// True ONLY when the actual playing video resolution is >= 720p.
    var isActualHD: Bool {
        switch backend {
        case .avPlayer:
            if let h = selectedStream?.height, h >= 720 { return true }
            if let presH = videoPlayer?.currentItem?.presentationSize.height, presH >= 720 { return true }
            return false
        case .youtubeIFrame:
            let q = iframeQualityLabel.lowercased()
            return q == "hd720" || q == "hd1080" || q == "hd1440" || q == "hd2160" || q == "highres"
        case .none:
            return false
        }
    }

    func switchVideoMode(_ mode: AppPreferences.VideoPlaybackMode, at currentTime: TimeInterval, isPlaying: Bool, rate: Float) {
        AppPreferences.shared.videoPlaybackMode = mode
        desiredTime = currentTime
        desiredIsPlaying = isPlaying
        desiredRate = rate
        noSmoothStreamAvailable = false
        errorMessage = nil
        transitionStartTime = CFAbsoluteTimeGetCurrent()
        loggedFirstFrameForTransition = false

        print("[SurMusic Video] switchVideoMode -> \(mode.rawValue) at \(String(format: "%.1f", currentTime))s (resolvedVideoId=\(resolvedVideoId ?? "nil"), bundleStreams=\(bundle?.streams.count ?? 0))")

        if mode == .hdYouTube {
            // Stop AVPlayer first before starting YouTube IFrame
            stopAVPlayerOnly()
            guard let resolvedVideoId else {
                if let track = currentTrackRef {
                    loadedTrackKey = nil
                    loadIfNeeded(for: track, currentTime: currentTime, isPlaying: isPlaying, rate: rate)
                } else {
                    isLoading = false
                    errorMessage = "No video loaded to switch to HD."
                }
                return
            }
            isLoading = true
            startYouTubeIFrame(videoId: resolvedVideoId, at: currentTime, isPlaying: isPlaying, rate: rate)
            return
        }

        // Switching HD -> Smooth: fully stop and unload WKWebView first
        unloadIFrameWebView()
        failedStreamIDs.removeAll()

        if let bundle, !bundle.streams.isEmpty {
            if let hls = preferredHLSStream(in: bundle) {
                startAVStream(hls, at: currentTime, isPlaying: isPlaying, rate: rate)
                return
            }
            if let fallback360 = fallbackProgressiveStream() {
                startAVStream(fallback360, at: currentTime, isPlaying: isPlaying, rate: rate)
                return
            }
        }

        // Re-resolve native streams if bundle is nil or stale
        if let track = currentTrackRef, let vid = track.videoId {
            isLoading = true
            backend = .none
            let key = loadedTrackKey ?? "\(vid)|\(track.title)"
            loadTask?.cancel()
            loadTask = Task { [weak self] in
                let target = await LastWaveOnlineService.shared.resolveVideoTarget(
                    videoId: vid,
                    title: track.title,
                    artist: track.artist
                )
                guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
                self.applyResolvedTarget(target, at: self.desiredTime, isPlaying: self.desiredIsPlaying, rate: self.desiredRate)
            }
        } else {
            backend = .none
            isLoading = false
            noSmoothStreamAvailable = true
            errorMessage = "No smooth stream for this video. Try HD"
        }
    }

    private func stopAVPlayerOnly() {
        statusObserver?.invalidate()
        statusObserver = nil
        videoPlayer?.pause()
        videoPlayer?.replaceCurrentItem(with: nil)
        videoPlayer = nil
        selectedStream = nil
    }

    private func unloadIFrameWebView() {
        if let webView = activeWebView {
            webView.evaluateJavaScript("if (window.player && player.stopVideo) { player.stopVideo(); }", completionHandler: nil)
            webView.stopLoading()
        }
        activeWebView = nil
        iframeIsReady = false
        iframePlayerState = -1
        YouTubeIFramePool.shared.hasLoadedInitialHTML = false
    }

    var hlsStreamsForMenu: [LastWaveOnlineService.VideoStreamOption] {
        guard let bundle else { return [] }
        return bundle.streams.filter { $0.isHLS && $0.isAVC }
    }

    func loadIfNeeded(for track: Track?, currentTime: TimeInterval, isPlaying: Bool, rate: Float) {
        guard let track, let videoId = track.videoId else {
            stopAndClear()
            errorMessage = "Music Video is only available for online tracks."
            return
        }

        let key = "\(videoId)|\(track.title)"
        if loadedTrackKey == key && (backend != .none || isLoading) {
            return
        }

        stopAndClear()
        currentTrackRef = track
        loadedTrackKey = key
        expectedDuration = track.duration
        desiredTime = currentTime
        desiredIsPlaying = isPlaying
        desiredRate = rate
        transitionStartTime = CFAbsoluteTimeGetCurrent()
        loggedFirstFrameForTransition = false
        isLoading = true
        errorMessage = nil
        noSmoothStreamAvailable = false

        loadTask = Task { [weak self] in
            let target = await LastWaveOnlineService.shared.resolveVideoTarget(
                videoId: videoId,
                title: track.title,
                artist: track.artist
            )
            guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
            self.applyResolvedTarget(target, at: currentTime, isPlaying: isPlaying, rate: rate)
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
        desiredTime = currentTime
        desiredIsPlaying = isPlaying
        desiredRate = rate
        isLoading = true
        errorMessage = nil

        loadTask = Task { [weak self] in
            let target = await LastWaveOnlineService.shared.resolveDirectVideoTarget(videoId: videoId)
            guard !Task.isCancelled, let self, self.loadedTrackKey == key else { return }
            self.applyResolvedTarget(target, at: currentTime, isPlaying: isPlaying, rate: rate)
        }
    }

    private func applyResolvedTarget(
        _ target: LastWaveOnlineService.VideoResolutionTarget,
        at currentTime: TimeInterval,
        isPlaying: Bool,
        rate: Float
    ) {
        self.resolvedVideoId = target.resolvedVideoId
        self.introOffsetSeconds = target.introOffsetSeconds
        self.bundle = target.bundle

        if AppPreferences.shared.videoPlaybackMode == .hdYouTube {
            startYouTubeIFrame(videoId: target.resolvedVideoId, at: currentTime, isPlaying: isPlaying, rate: rate)
            return
        }

        // Smooth (default): ALWAYS native AVPlayer (HLS when available, otherwise 360p MP4). Never silently switch to YouTube embed.
        if let bundle = target.bundle,
           let hlsOption = preferredHLSStream(in: bundle) {
            print("[SurMusic Video] Smooth -> AVPlayer HLS: videoId=\(target.resolvedVideoId) quality=\(hlsOption.qualityLabel)")
            startAVStream(hlsOption, at: currentTime, isPlaying: isPlaying, rate: rate)
            return
        }

        if let fallback360 = fallbackProgressiveStream() {
            print("[SurMusic Video] Smooth -> AVPlayer 360p MP4: videoId=\(target.resolvedVideoId)")
            startAVStream(fallback360, at: currentTime, isPlaying: isPlaying, rate: rate)
            return
        }

        print("[SurMusic Video] Smooth unavailable for videoId=\(target.resolvedVideoId) (no native HLS or 360p stream)")
        backend = .none
        isLoading = false
        noSmoothStreamAvailable = true
        errorMessage = "No smooth stream for this video. Try HD"
    }

    func selectQuality(_ option: LastWaveOnlineService.VideoStreamOption, at currentTime: TimeInterval, isPlaying: Bool, rate: Float) {
        if let pref = VideoQualityPreference.allCases.first(where: { $0.targetHeight == option.height }) {
            AppPreferences.shared.preferredVideoQuality = pref
        } else if option.height >= 1440 {
            AppPreferences.shared.preferredVideoQuality = .highest
        }
        guard selectedStream?.id != option.id || backend != .avPlayer else { return }
        failedStreamIDs.removeAll()
        if option.isHLS, let master = bundle?.masterHLSStream {
            if backend == .avPlayer, let item = videoPlayer?.currentItem {
                selectedStream = option
                item.preferredPeakBitRate = option.height >= 1080 ? 25_000_000 : (option.height >= 720 ? 3_500_000 : 1_200_000)
                item.preferredMaximumResolution = CGSize(width: Double(option.height) * (16.0 / 9.0), height: Double(option.height))
                return
            }
            startAVStream(master, at: currentTime, isPlaying: isPlaying, rate: rate)
        } else {
            startAVStream(option, at: currentTime, isPlaying: isPlaying, rate: rate)
        }
    }

    private func preferredHLSStream(in bundle: LastWaveOnlineService.VideoStreamBundle) -> LastWaveOnlineService.VideoStreamOption? {
        let hlsAVC = bundle.streams.filter { $0.isHLS && $0.isAVC && $0.height >= 720 }
        guard !hlsAVC.isEmpty else { return nil }
        // Always use the master .m3u8 (paired with preferredPeakBitRate) because standalone video-only
        // HLS variant playlists lack the master AUDIO group and stall at time=0.0 in AVPlayer.
        return bundle.masterHLSStream ?? hlsAVC.first
    }

    func sync(to time: TimeInterval, isPlaying: Bool, rate: Float, forceSeek: Bool = false) {
        desiredTime = time
        desiredIsPlaying = isPlaying
        desiredRate = rate
        updateDisplaySleepAssertion(shouldPreventSleep: isPlaying && backend != .none)
        let targetTime = max(0, time + introOffsetSeconds)

        switch backend {
        case .none:
            return

        case .avPlayer:
            guard let videoPlayer else { return }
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
                let target = CMTime(seconds: targetTime, preferredTimescale: 600)
                videoPlayer.seek(
                    to: target,
                    toleranceBefore: .init(seconds: 0.2, preferredTimescale: 600),
                    toleranceAfter: .init(seconds: 0.2, preferredTimescale: 600)
                )
                return
            }

            guard !isInitialSeekPending,
                  videoPlayer.timeControlStatus != .waitingToPlayAtSpecifiedRate,
                  Date().timeIntervalSince(lastAutoSeekDate) > 1.8,
                  !videoTime.isFinite || abs(videoTime - targetTime) > 1.0 else {
                return
            }

            lastAutoSeekDate = Date()
            let target = CMTime(seconds: targetTime, preferredTimescale: 600)
            videoPlayer.seek(
                to: target,
                toleranceBefore: .init(seconds: 0.25, preferredTimescale: 600),
                toleranceAfter: .init(seconds: 0.25, preferredTimescale: 600)
            )

        case .youtubeIFrame:
            guard iframeIsReady, let webView = activeWebView else { return }

            var jsCommands: [String] = [
                "if (window.player && player.isMuted && !player.isMuted()) { player.mute(); player.setVolume(0); }"
            ]

            // Sync play / pause state
            if isPlaying {
                if iframePlayerState != 1 && iframePlayerState != 3 {
                    jsCommands.append("if (window.player && player.playVideo) { player.playVideo(); }")
                }
            } else {
                if iframePlayerState == 1 || iframePlayerState == 3 {
                    jsCommands.append("if (window.player && player.pauseVideo) { player.pauseVideo(); }")
                }
            }

            // Sync playback rate
            jsCommands.append("if (window.player && player.getPlaybackRate && Math.abs(player.getPlaybackRate() - \(rate)) > 0.05) { player.setPlaybackRate(\(rate)); }")

            // Sync seek & drift > 1.5s (skip seeking while an ad or initial buffer is running)
            if !iframeAdPlaying {
                let drift = abs(iframeCurrentTime - targetTime)
                let minCooldown: TimeInterval = drift > 3.0 ? 0.6 : 1.8
                if forceSeek {
                    lastAutoSeekDate = Date()
                    jsCommands.append("if (window.player && player.seekTo) { player.seekTo(\(String(format: "%.2f", targetTime)), true); }")
                } else if iframePlayerState != 3,
                          Date().timeIntervalSince(lastAutoSeekDate) > minCooldown,
                          drift > 1.5 {
                    lastAutoSeekDate = Date()
                    jsCommands.append("if (window.player && player.seekTo) { player.seekTo(\(String(format: "%.2f", targetTime)), true); }")
                }
            }

            webView.evaluateJavaScript(jsCommands.joined(separator: "\n"), completionHandler: nil)
        }
    }

    func stopAndClear() {
        loadTask?.cancel()
        loadTask = nil
        statusObserver?.invalidate()
        statusObserver = nil
        failedStreamIDs.removeAll()
        didTryIFrameForCurrentTrack = false
        videoPlayer?.pause()
        videoPlayer?.replaceCurrentItem(with: nil)
        videoPlayer = nil
        activeWebView?.stopLoading()
        activeWebView = nil
        iframeIsReady = false
        iframePlayerState = -1
        iframeCurrentTime = 0
        iframeDuration = 0
        iframeAdPlaying = false
        iframeQualityLabel = "HD"
        backend = .none
        updateDisplaySleepAssertion(shouldPreventSleep: false)
        bundle = nil
        selectedStream = nil
        resolvedVideoId = nil
        introOffsetSeconds = 0
        loadedTrackKey = nil
        isLoading = false
        errorMessage = nil
    }

    // MARK: - Tier 2: Official YouTube IFrame Player API

    private func startYouTubeIFrame(videoId: String, at time: TimeInterval, isPlaying: Bool, rate: Float) {
        statusObserver?.invalidate()
        statusObserver = nil
        videoPlayer?.pause()
        videoPlayer?.replaceCurrentItem(with: nil)
        videoPlayer = nil
        selectedStream = nil

        didTryIFrameForCurrentTrack = true
        iframeIsReady = false
        iframePlayerState = -1
        iframeCurrentTime = max(0, time + introOffsetSeconds)
        iframeAdPlaying = false
        iframeHasErrorOrSignInPrompt = false
        iframeQualityLabel = "HD"
        desiredTime = time
        desiredIsPlaying = isPlaying
        desiredRate = rate
        isLoading = false
        errorMessage = nil
        backend = .youtubeIFrame(videoId: videoId)
        updateDisplaySleepAssertion(shouldPreventSleep: isPlaying)
        updateWebViewMousePolicy()
        print("[SurMusic Video] Tier 2 (YouTube IFrame WKWebView): videoId=\(videoId) startTime=\(String(format: "%.1f", iframeCurrentTime))s")
    }

    fileprivate func updateWebViewMousePolicy() {
        activeWebView?.ignoresMouse = !(iframeAdPlaying || iframeHasErrorOrSignInPrompt)
    }

    fileprivate func handleIFrameError(code: Int, videoId: String) {
        print("[SurMusic Video] YouTube IFrame onError code=\(code) videoId=\(videoId) — falling back to 360p AVPlayer")
        iframeHasErrorOrSignInPrompt = true
        updateWebViewMousePolicy()
        activeWebView = nil
        iframeIsReady = false

        if let fallback360 = fallbackProgressiveStream() {
            AppPreferences.shared.videoPlaybackMode = .smooth
            startAVStream(fallback360, at: desiredTime, isPlaying: desiredIsPlaying, rate: desiredRate)
            errorMessage = "YouTube HD embed unavailable — switched to Smooth."
        } else {
            backend = .none
            isLoading = false
            errorMessage = "YouTube embed unavailable (error \(code)) and no Smooth fallback stream was found."
        }
    }

    private func fallbackProgressiveStream() -> LastWaveOnlineService.VideoStreamOption? {
        guard let streams = bundle?.streams else { return nil }
        return streams.first(where: { !$0.isHLS && $0.height == 360 && !failedStreamIDs.contains($0.id) })
            ?? streams.first(where: { !$0.isHLS && $0.height <= 480 && !failedStreamIDs.contains($0.id) })
            ?? streams.last(where: { !failedStreamIDs.contains($0.id) })
    }

    // MARK: - Tier 1 & Tier 3: Native AVPlayer (H.264 HLS & 360p Fallback)

    private func startAVStream(_ option: LastWaveOnlineService.VideoStreamOption, at time: TimeInterval, isPlaying: Bool, rate: Float) {
        activeWebView = nil
        iframeIsReady = false
        backend = .avPlayer
        updateDisplaySleepAssertion(shouldPreventSleep: isPlaying)
        selectedStream = option
        isLoading = true

        print("[SurMusic Video] Starting AVPlayer stream: client=\(option.clientName) quality=\(option.qualityLabel) height=\(option.height) isHLS=\(option.isHLS) isAVC=\(option.isAVC) url=\(option.url.host ?? "")")

        let asset = AVURLAsset(
            url: option.url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": option.headers]
        )
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = option.isHLS ? 0 : 2.0
        if option.isHLS {
            let targetH = AppPreferences.shared.preferredVideoQuality.targetHeight ?? 2160
            item.preferredPeakBitRate = targetH >= 1080 ? 25_000_000 : (targetH >= 720 ? 3_500_000 : 1_200_000)
            if let maxH = AppPreferences.shared.preferredVideoQuality.targetHeight {
                let maxW = Double(maxH) * (16.0 / 9.0)
                item.preferredMaximumResolution = CGSize(width: maxW, height: Double(maxH))
            }
        }

        statusObserver?.invalidate()
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            Task { @MainActor [weak self] in
                guard let self, self.videoPlayer?.currentItem === observedItem else { return }
                if observedItem.status == .readyToPlay {
                    let size = observedItem.presentationSize
                    if !self.loggedFirstFrameForTransition && self.transitionStartTime > 0 {
                        self.loggedFirstFrameForTransition = true
                        let ttffMs = Int((CFAbsoluteTimeGetCurrent() - self.transitionStartTime) * 1000)
                        print("[SurMusic Video] FirstFrame mode=Smooth backend=AVPlayer stream=\(option.qualityLabel) res=\(Int(size.width))x\(Int(size.height)) ttff=\(ttffMs)ms")
                    }
                    // Do not disable AVPlayerItemTrack on master HLS playlists (breaks AUDIO="233"->"234" 1080p variant switch);
                    // player.isMuted = true + player.volume = 0.0 already silences HLS completely.
                    if !option.isHLS {
                        for track in observedItem.tracks where track.assetTrack?.mediaType == .audio {
                            track.isEnabled = false
                        }
                    }
                    self.videoPlayer?.isMuted = true
                    self.videoPlayer?.volume = 0.0
                } else if observedItem.status == .failed {
                    let errDesc = observedItem.error?.localizedDescription ?? "unknown error"
                    let errLog = observedItem.errorLog()?.events.last?.errorComment ?? ""
                    print("[SurMusic Video] AVPlayerItem FAILED: client=\(option.clientName) quality=\(option.qualityLabel) error=\(errDesc) log=\(errLog)")
                    self.handleAVStreamFailure(failed: option)
                }
            }
        }

        let player = videoPlayer ?? AVPlayer()
        player.isMuted = true
        player.volume = 0.0
        player.automaticallyWaitsToMinimizeStalling = option.isHLS
        player.replaceCurrentItem(with: item)
        videoPlayer = player

        isInitialSeekPending = true
        lastAutoSeekDate = Date()
        let targetTime = max(0, time + introOffsetSeconds)
        let target = CMTime(seconds: targetTime, preferredTimescale: 600)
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

    private func handleAVStreamFailure(failed: LastWaveOnlineService.VideoStreamOption) {
        failedStreamIDs.insert(failed.id)

        // 1. Try remaining H.264 HLS streams (>= 720p)
        if let streams = bundle?.streams {
            if let master = bundle?.masterHLSStream, !failedStreamIDs.contains(master.id) {
                startAVStream(master, at: desiredTime, isPlaying: desiredIsPlaying, rate: desiredRate)
                return
            }
            if let nextHLS = streams.first(where: { $0.isHLS && $0.isAVC && $0.height >= 720 && !failedStreamIDs.contains($0.id) }) {
                startAVStream(nextHLS, at: desiredTime, isPlaying: desiredIsPlaying, rate: desiredRate)
                return
            }
        }

        // 2. Last native fallback: 360p progressive MP4 (never silently switch to YouTube IFrame in Smooth mode)
        if let fallback360 = fallbackProgressiveStream() {
            startAVStream(fallback360, at: desiredTime, isPlaying: desiredIsPlaying, rate: desiredRate)
            return
        }

        backend = .none
        isLoading = false
        noSmoothStreamAvailable = true
        errorMessage = "No smooth stream for this video. Try HD"
    }

    private func updateDisplaySleepAssertion(shouldPreventSleep: Bool) {
        guard shouldPreventSleep != isPreventingDisplaySleep else { return }
        if shouldPreventSleep {
            var assertionID: IOPMAssertionID = 0
            let reason = "Sur Music is playing a music video" as CFString
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &assertionID
            )
            if result == kIOReturnSuccess {
                displaySleepAssertionID = assertionID
                isPreventingDisplaySleep = true
            }
        } else {
            if isPreventingDisplaySleep && displaySleepAssertionID != 0 {
                IOPMAssertionRelease(displaySleepAssertionID)
            }
            displaySleepAssertionID = 0
            isPreventingDisplaySleep = false
        }
    }

    private static func prettyYouTubeQuality(_ raw: String) -> String {
        switch raw {
        case "hd2160", "highres": return "4K UHD"
        case "hd1440": return "1440p QHD"
        case "hd1080": return "1080p HD"
        case "hd720": return "720p HD"
        case "large": return "480p"
        case "medium": return "360p"
        case "small": return "240p"
        case "tiny": return "144p"
        default: return "YouTube HD"
        }
    }
}

// MARK: - Official YouTube IFrame Player WKWebView (Non-Persistent, No Overlays, Muted & Synced)

@MainActor
private final class YouTubeIFramePool {
    static let shared = YouTubeIFramePool()
    private var cachedWebView: NonInteractiveIFrameWebView?
    private weak var currentHandler: WKScriptMessageHandler?
    var hasLoadedInitialHTML = false

    func acquireWebView(handler: WKScriptMessageHandler) -> NonInteractiveIFrameWebView {
        if let existing = cachedWebView {
            existing.configuration.userContentController.removeScriptMessageHandler(forName: "ytBridge")
            existing.configuration.userContentController.add(handler, name: "ytBridge")
            currentHandler = handler
            return existing
        }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(handler, name: "ytBridge")
        let webView = NonInteractiveIFrameWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        cachedWebView = webView
        currentHandler = handler
        return webView
    }

    func releaseHandler() {
        cachedWebView?.configuration.userContentController.removeScriptMessageHandler(forName: "ytBridge")
        currentHandler = nil
    }
}

final class NonInteractiveIFrameWebView: WKWebView {
    var ignoresMouse: Bool = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        ignoresMouse ? nil : super.hitTest(point)
    }

    override func mouseEntered(with event: NSEvent) {
        if !ignoresMouse { super.mouseEntered(with: event) }
    }

    override func mouseMoved(with event: NSEvent) {
        if !ignoresMouse { super.mouseMoved(with: event) }
    }

    override func mouseExited(with event: NSEvent) {
        if !ignoresMouse { super.mouseExited(with: event) }
    }
}

struct YouTubeIFramePlayerView: NSViewRepresentable {
    let videoId: String
    let controller: SyncedVideoController

    private static let embedOrigin = "https://aneesh-1999.github.io"

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller, videoId: videoId)
    }

    func makeNSView(context: Context) -> NonInteractiveIFrameWebView {
        let webView = YouTubeIFramePool.shared.acquireWebView(handler: context.coordinator)
        context.coordinator.webView = webView
        controller.activeWebView = webView
        controller.updateWebViewMousePolicy()
        context.coordinator.loadVideo(videoId: videoId)
        return webView
    }

    func updateNSView(_ nsView: NonInteractiveIFrameWebView, context: Context) {
        context.coordinator.controller = controller
        controller.activeWebView = nsView
        controller.updateWebViewMousePolicy()
        let currentKey = controller.loadedTrackKey ?? videoId
        if context.coordinator.loadedVideoId != videoId || context.coordinator.loadedTrackKey != currentKey {
            context.coordinator.loadVideo(videoId: videoId, trackKey: currentKey)
        }
    }

    static func dismantleNSView(_ nsView: NonInteractiveIFrameWebView, coordinator: Coordinator) {
        nsView.evaluateJavaScript("if (window.player && player.pauseVideo) { player.pauseVideo(); }", completionHandler: nil)
        YouTubeIFramePool.shared.releaseHandler()
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler {
        var controller: SyncedVideoController
        weak var webView: NonInteractiveIFrameWebView?
        var loadedVideoId: String
        var loadedTrackKey: String
        private var didSendActivationClick = false

        init(controller: SyncedVideoController, videoId: String) {
            self.controller = controller
            self.loadedVideoId = videoId
            self.loadedTrackKey = controller.loadedTrackKey ?? videoId
        }

        func loadVideo(videoId: String, trackKey: String? = nil) {
            loadedVideoId = videoId
            loadedTrackKey = trackKey ?? controller.loadedTrackKey ?? videoId
            didSendActivationClick = false
            guard let webView else { return }

            let startSeconds = Int(max(0, controller.desiredTime).rounded())
            if YouTubeIFramePool.shared.hasLoadedInitialHTML {
                let js = "if (window.player && typeof player.loadVideoById === 'function') { player.loadVideoById({videoId: '\(videoId)', startSeconds: \(startSeconds)}); player.mute(); player.setVolume(0); true; } else { false; }"
                webView.evaluateJavaScript(js) { [weak self] result, _ in
                    if let ok = result as? Bool, ok {
                        return
                    }
                    self?.loadFreshHTML(videoId: videoId, startSeconds: startSeconds, into: webView)
                }
                return
            }
            loadFreshHTML(videoId: videoId, startSeconds: startSeconds, into: webView)
        }

        private func loadFreshHTML(videoId: String, startSeconds: Int, into webView: NonInteractiveIFrameWebView) {
            YouTubeIFramePool.shared.hasLoadedInitialHTML = true
            let origin = YouTubeIFramePlayerView.embedOrigin
            let encodedOrigin = "https%3A%2F%2Faneesh-1999.github.io"
            let expectedDur = max(0, controller.iframeDuration)

            let html = """
            <!DOCTYPE html>
            <html>
            <head>
            <meta charset="utf-8">
            <meta name="referrer" content="strict-origin-when-cross-origin">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
            html, body, #player {
                margin: 0;
                padding: 0;
                width: 100%;
                height: 100%;
                background: #000;
                overflow: hidden;
                border: 0;
            }
            </style>
            </head>
            <body>
            <iframe id="player"
                allow="autoplay; encrypted-media; picture-in-picture"
                referrerpolicy="strict-origin-when-cross-origin"
                src="https://www.youtube.com/embed/\(videoId)?enablejsapi=1&autoplay=1&mute=1&controls=0&disablekb=1&fs=0&iv_load_policy=3&playsinline=1&rel=0&start=\(startSeconds)&origin=\(encodedOrigin)"
                frameborder="0"></iframe>
            <script>
            var player;
            function post(obj) {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.ytBridge) {
                    window.webkit.messageHandlers.ytBridge.postMessage(obj);
                }
            }
            var tag = document.createElement('script');
            tag.src = "https://www.youtube.com/iframe_api";
            document.head.appendChild(tag);

            function onYouTubeIframeAPIReady() {
                player = new YT.Player('player', {
                    playerVars: {
                        controls: 0,
                        disablekb: 1,
                        fs: 0,
                        iv_load_policy: 3,
                        playsinline: 1,
                        rel: 0,
                        origin: '\(origin)'
                    },
                    events: {
                        onReady: function(e) {
                            e.target.mute();
                            e.target.setVolume(0);
                            post({ event: 'ready' });
                        },
                        onStateChange: function(e) {
                            e.target.mute();
                            e.target.setVolume(0);
                            post({
                                event: 'state',
                                state: e.data,
                                quality: e.target.getPlaybackQuality ? e.target.getPlaybackQuality() : ''
                            });
                        },
                        onPlaybackQualityChange: function(e) {
                            post({ event: 'quality', quality: e.data });
                        },
                        onError: function(e) {
                            post({ event: 'error', code: e.data });
                        }
                    }
                });

                setInterval(function() {
                    if (!player || !player.getCurrentTime) return;
                    if (player.isMuted && !player.isMuted()) {
                        player.mute();
                        player.setVolume(0);
                    }
                    var dur = player.getDuration ? player.getDuration() : 0;
                    var url = player.getVideoUrl ? player.getVideoUrl() : '';
                    var isAd = (url.length > 0 && url.indexOf('\(videoId)') === -1) || (\(expectedDur) > 30 && dur > 0 && dur < 45);
                    post({
                        event: 'tick',
                        time: player.getCurrentTime(),
                        duration: dur,
                        state: player.getPlayerState ? player.getPlayerState() : -1,
                        quality: player.getPlaybackQuality ? player.getPlaybackQuality() : '',
                        ad: isAd
                    });
                }, 350);
            }
            </script>
            </body>
            </html>
            """

            webView.loadHTMLString(html, baseURL: URL(string: "\(origin)/")!)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let dict = message.body as? [String: Any], let evt = dict["event"] as? String else { return }
            handleMessage(event: evt, payload: dict)
        }

        private func handleMessage(event: String, payload: [String: Any]) {
            switch event {
            case "ready":
                controller.iframeIsReady = true
                print("[SurMusic Video] IFrame onReady videoId=\(loadedVideoId)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
                    guard let self else { return }
                    if self.controller.iframePlayerState == -1 && !self.didSendActivationClick {
                        self.didSendActivationClick = true
                        self.sendCenterClickIfNeeded()
                    }
                    if !self.controller.desiredIsPlaying {
                        self.webView?.evaluateJavaScript("if (window.player && player.pauseVideo) { player.pauseVideo(); }", completionHandler: nil)
                    }
                }
                // If the embed stays stuck unstarted (-1) when playback is desired (e.g. sign-in prompt), allow mouse interaction
                let expectedVid = loadedVideoId
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
                    guard let self,
                          self.loadedVideoId == expectedVid,
                          self.controller.desiredIsPlaying,
                          self.controller.iframePlayerState == -1
                    else { return }
                    self.controller.iframeHasErrorOrSignInPrompt = true
                    self.controller.updateWebViewMousePolicy()
                }

            case "state":
                let st = payload["state"] as? Int ?? -1
                controller.iframePlayerState = st
                if st == 1 || st == 2 {
                    if controller.iframeHasErrorOrSignInPrompt {
                        controller.iframeHasErrorOrSignInPrompt = false
                        controller.updateWebViewMousePolicy()
                    }
                }
                if let q = payload["quality"] as? String, !q.isEmpty, q != "unknown" {
                    controller.iframeQualityLabel = q
                }
                if st == 1 && !controller.desiredIsPlaying {
                    webView?.evaluateJavaScript("if (window.player && player.pauseVideo) { player.pauseVideo(); }", completionHandler: nil)
                }

            case "quality":
                if let q = payload["quality"] as? String, !q.isEmpty, q != "unknown" {
                    controller.iframeQualityLabel = q
                    print("[SurMusic Video] IFrame quality changed: \(q) (videoId=\(loadedVideoId))")
                }

            case "tick":
                controller.iframeCurrentTime = payload["time"] as? Double ?? controller.iframeCurrentTime
                controller.iframeDuration = payload["duration"] as? Double ?? controller.iframeDuration
                if let st = payload["state"] as? Int {
                    controller.iframePlayerState = st
                }
                if let q = payload["quality"] as? String, !q.isEmpty, q != "unknown" {
                    controller.iframeQualityLabel = q
                }
                let ad = payload["ad"] as? Bool ?? false
                if ad != controller.iframeAdPlaying {
                    controller.iframeAdPlaying = ad
                    controller.updateWebViewMousePolicy()
                    print("[SurMusic Video] IFrame ad state=\(ad) videoId=\(loadedVideoId)")
                }

            case "error":
                let code = payload["code"] as? Int ?? -1
                controller.handleIFrameError(code: code, videoId: loadedVideoId)

            default:
                break
            }
        }

        private func sendCenterClickIfNeeded() {
            guard controller.desiredIsPlaying,
                  let webView,
                  let win = webView.window,
                  webView.bounds.width > 10,
                  webView.bounds.height > 10
            else { return }

            let localCenter = NSPoint(x: webView.bounds.midX, y: webView.bounds.midY)
            let winPoint = webView.convert(localCenter, to: nil)
            let now = ProcessInfo.processInfo.systemUptime
            if let down = NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: winPoint,
                modifierFlags: [],
                timestamp: now,
                windowNumber: win.windowNumber,
                context: nil,
                eventNumber: 1,
                clickCount: 1,
                pressure: 1.0
            ),
               let up = NSEvent.mouseEvent(
                with: .leftMouseUp,
                location: winPoint,
                modifierFlags: [],
                timestamp: now + 0.02,
                windowNumber: win.windowNumber,
                context: nil,
                eventNumber: 2,
                clickCount: 1,
                pressure: 0.0
               ) {
                webView.mouseDown(with: down)
                webView.mouseUp(with: up)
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
}

final class PlayerLayerNSView: NSView {
    let playerLayer = AVPlayerLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}
