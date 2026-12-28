import SwiftUI

/// Clean, modern Expanded Now Playing view with Artwork Focus, Spotify-style open Lyrics,
/// Add to Playlist, and clickable Artist navigation.
struct ExpandedNowPlayingView: View {
    enum PanelMode: String, CaseIterable {
        case artwork = "Artwork"
        case video = "Video"
        case lyrics = "Lyrics"
        case queue = "Up Next"
    }

    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var preferences: AppPreferences = .shared
    @Binding var isPresented: Bool
    @Binding var selectedMode: PanelMode
    var onOpenArtist: (Track) -> Void

    @State private var animateBackdrop = false
    @State private var isHoveringArtist = false
    @State private var showPlaylistPopover = false
    @State private var videoController = SyncedVideoController()
    @State private var canvasAsset: CanvasService.CanvasAsset?
    @State private var customVideoURLInput = ""
    @State private var showCustomVideoPopover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let availableHeight = max(240, geo.size.height - 180)
            let isSplit = (selectedMode == .lyrics || selectedMode == .queue) && player.currentTrack != nil
            let artSize: CGFloat = isSplit
                ? min(295, max(185, availableHeight * 0.56))
                : min(350, max(200, availableHeight * 0.60))
            let videoWidth: CGFloat = min(820, max(440, geo.size.width * 0.72), max(380, (availableHeight - 155) * (16.0 / 9.0)))
            let rightPanelWidth: CGFloat = min(540, max(340, geo.size.width * 0.48))

            ZStack {
                // Animated multi-layer blurred album artwork + live Motion Canvas backdrop
                if let track = player.currentTrack {
                    ZStack {
                        ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 0)
                            .blur(radius: 64)
                            .saturation(1.6)
                            .scaleEffect(animateBackdrop ? 1.24 : 1.12)
                            .drawingGroup()

                        if preferences.animatedCanvasEnabled,
                           let bgCanvasURL = canvasAsset?.wideURL ?? canvasAsset?.primaryURL {
                            CanvasMotionView(
                                url: bgCanvasURL,
                                isPlaying: player.isPlaying,
                                cornerRadius: 0
                            )
                            .blur(radius: 24)
                            .saturation(1.35)
                            .scaleEffect(1.06)
                            .opacity(0.85)
                        }
                    }
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.32), .black.opacity(0.68)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .allowsHitTesting(false)
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) {
                            animateBackdrop = true
                        }
                    }
                } else {
                    Color.black.opacity(0.88)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .allowsHitTesting(false)
                }

                VStack(spacing: 12) {
                    // Top Bar: Clean Collapse Pill + Mode Switcher
                    HStack {
                        Button {
                            isPresented = false
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .liquidGlass(in: Circle(), interactive: true)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.escape, modifiers: [])
                        .help("Close Now Playing (Esc)")

                        Spacer()

                        // Segmented Liquid Glass Mode Switcher (Icon-Only: Artwork | Video | Lyrics | Up Next)
                        HStack(spacing: 4) {
                            ForEach(PanelMode.allCases.filter { $0 != .artwork }, id: \.self) { mode in
                                Button {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                        selectedMode = (selectedMode == mode) ? .artwork : mode
                                    }
                                } label: {
                                    Image(systemName: modeIcon(mode))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(selectedMode == mode ? .white : .white.opacity(0.72))
                                        .frame(width: 34, height: 28)
                                        .background(
                                            Capsule()
                                                .fill(selectedMode == mode ? Color.appleMusicRed : Color.clear)
                                        )
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .help(mode.rawValue)
                            }
                        }
                        .padding(4)
                        .liquidGlass(in: Capsule())
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .zIndex(20)

                    // Main Content: Centered Artwork Focus OR Apple Music Balanced Split with Lyrics / Up Next
                    HStack(alignment: .center, spacing: isSplit ? 44 : 36) {
                        VStack(spacing: 18) {
                            if let track = player.currentTrack {
                                if selectedMode == .video {
                                    videoStageView(width: videoWidth)
                                } else {
                                    ZStack {
                                        ArtworkView(
                                            data: track.artworkData,
                                            artworkURL: track.artworkURL,
                                            cornerRadius: 24,
                                            shadowRadius: player.isPlaying ? 30 : 14
                                        )

                                        if preferences.animatedCanvasEnabled,
                                           let canvasURL = canvasAsset?.primaryURL {
                                            CanvasMotionView(
                                                url: canvasURL,
                                                isPlaying: player.isPlaying,
                                                cornerRadius: 24
                                            )
                                        }
                                    }
                                    .frame(width: artSize, height: artSize)
                                    .scaleEffect((player.isPlaying || reduceMotion) ? 1.0 : 0.94)
                                    .animation(reduceMotion ? nil : SurTokens.Motion.transition, value: player.isPlaying)
                                }

                                VStack(spacing: 6) {
                                    Text(track.title)
                                        .font(.system(size: isSplit ? 22 : 26, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    HStack(spacing: 6) {
                                        Button {
                                            onOpenArtist(track)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(track.artist)
                                                    .font(.system(size: isSplit ? 14 : 15, weight: .semibold))
                                                    .underline(isHoveringArtist)
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 10, weight: .bold))
                                            }
                                            .foregroundStyle(.white.opacity(isHoveringArtist ? 1.0 : 0.88))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(
                                                Capsule()
                                                    .fill(isHoveringArtist ? .white.opacity(0.14) : .clear)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .onHover { isHoveringArtist = $0 }
                                        .help("Go to Artist")

                                        if !track.album.isEmpty && track.album != "Sur Music" {
                                            Text("· \(track.album)")
                                                .font(.system(size: isSplit ? 13 : 14))
                                                .foregroundStyle(.white.opacity(0.62))
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                .frame(width: max(artSize, 320))

                                // Clean Action Row (Artist, Add to Playlist, Download, Favorite)
                                HStack(spacing: 12) {
                                    Button {
                                        onOpenArtist(track)
                                    } label: {
                                        Image(systemName: "music.mic")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 34, height: 34)
                                            .liquidGlass(in: Circle(), interactive: true)
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Go to Artist")

                                    Button {
                                        showPlaylistPopover.toggle()
                                    } label: {
                                        Image(systemName: "plus.rectangle.on.folder")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(showPlaylistPopover ? Color.appleMusicRed : .white)
                                            .frame(width: 34, height: 34)
                                            .liquidGlass(in: Circle(), interactive: true)
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Add to Playlist")
                                    .popover(isPresented: $showPlaylistPopover, arrowEdge: .bottom) {
                                        AddToPlaylistPopover(track: track, library: library, isPresented: $showPlaylistPopover)
                                    }

                                    if track.isOnline {
                                        let vid = track.videoId ?? ""
                                        let isDownloading = library.activeDownloads.contains(vid)
                                        let isDownloaded = library.tracks.first(where: { $0.videoId == vid })?.isDownloaded ?? track.isDownloaded
                                        Button {
                                            if !isDownloaded && !isDownloading {
                                                Task { await library.downloadTrack(track) }
                                            }
                                        } label: {
                                            Group {
                                                if isDownloading {
                                                    ProgressView().controlSize(.small).tint(.white)
                                                } else {
                                                    Image(systemName: isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundStyle(isDownloaded ? Color.appleMusicRed : .white)
                                                }
                                            }
                                            .frame(width: 34, height: 34)
                                            .liquidGlass(in: Circle(), interactive: true)
                                            .contentShape(Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .help(isDownloaded ? "Downloaded" : "Download")
                                    }

                                    Button {
                                        if let existing = library.tracks.first(where: { $0.id == track.id || (track.videoId != nil && $0.videoId == track.videoId) }) {
                                            library.toggleFavorite(trackID: existing.id)
                                        } else {
                                            _ = library.addOnlineTrack(track, favorite: true)
                                        }
                                    } label: {
                                        let isFav = library.tracks.first(where: { $0.id == track.id || (track.videoId != nil && $0.videoId == track.videoId) })?.isFavorite ?? track.isFavorite
                                        Image(systemName: isFav ? "star.fill" : "star")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isFav ? Color.appleMusicRed : .white)
                                            .frame(width: 34, height: 34)
                                            .liquidGlass(in: Circle(), interactive: true)
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                                    .help("Favorite")

                                    Menu {
                                        Button {
                                            player.playNextInQueue(track)
                                        } label: {
                                            Label("Play Next", systemImage: "text.insert")
                                        }
                                        Button {
                                            player.appendToQueue(track)
                                        } label: {
                                            Label("Add to Queue", systemImage: "text.append")
                                        }
                                        Button {
                                            showPlaylistPopover.toggle()
                                        } label: {
                                            Label("Add to Playlist...", systemImage: "plus.rectangle.on.folder")
                                        }
                                        Divider()
                                        Button {
                                            onOpenArtist(track)
                                        } label: {
                                            Label("Go to Artist", systemImage: "music.mic")
                                        }
                                        Button {
                                            withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                                                selectedMode = selectedMode == .lyrics ? .artwork : .lyrics
                                            }
                                        } label: {
                                            Label(selectedMode == .lyrics ? "Hide Lyrics" : "Show Lyrics", systemImage: "quote.bubble")
                                        }
                                        Button {
                                            showMixPopover = true
                                        } label: {
                                            Label("Automix & BPM", systemImage: "waveform.path.ecg")
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 34, height: 34)
                                            .liquidGlass(in: Circle(), interactive: true)
                                            .contentShape(Circle())
                                    }
                                    .menuStyle(.borderlessButton)
                                    .menuIndicator(.hidden)
                                    .fixedSize()
                                    .help("More Options")
                                    .popover(isPresented: $showMixPopover) {
                                        MixDetailPopover(player: player)
                                    }
                                }

                                NowPlayingMixBadge(player: player) {
                                    showMixPopover = true
                                }

                                // In Artwork Focus mode, show a sleek single-line "Up Next" glass pill
                                if !isSplit, let nextTrack = player.upNext.first {
                                    Button {
                                        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                            selectedMode = .queue
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Text("UP NEXT")
                                                .font(.system(size: 9, weight: .heavy))
                                                .tracking(0.8)
                                                .foregroundStyle(Color.appleMusicRed)

                                            ArtworkView(data: nextTrack.artworkData, artworkURL: nextTrack.artworkURL, cornerRadius: 5)
                                                .frame(width: 26, height: 26)

                                            Text("\(nextTrack.title) — \(nextTrack.artist)")
                                                .font(.system(size: 12, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.9))
                                                .lineLimit(1)

                                            Spacer()

                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.white.opacity(0.6))
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .frame(width: max(artSize, 320))
                                        .liquidGlass(in: Capsule(), interactive: true)
                                        .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            } else {
                                VStack(spacing: 14) {
                                    Image(systemName: "music.note")
                                        .font(.system(size: 46, weight: .semibold))
                                        .foregroundStyle(Color.appleMusicRed)
                                        .frame(width: 110, height: 110)
                                        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                                    Text("Nothing Playing")
                                        .font(.title2.bold())
                                        .foregroundStyle(.white)

                                    Text("Pick a song from Home, Search, or your Library.")
                                        .font(.subheadline)
                                        .foregroundStyle(.white.opacity(0.7))

                                    Button {
                                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                            isPresented = false
                                        }
                                    } label: {
                                        Text("Browse Music")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 18)
                                            .padding(.vertical, 8)
                                            .background(Color.appleMusicRed.gradient, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(maxWidth: isSplit ? max(artSize + 24, 320) : .infinity)

                        if isSplit {
                            switch selectedMode {
                            case .lyrics:
                                LyricsSidePanel(player: player, preferences: preferences, showOwnBackdrop: false)
                                    .frame(width: rightPanelWidth, height: availableHeight)
                                    .mask(
                                        LinearGradient(
                                            stops: [
                                                .init(color: .clear, location: 0.0),
                                                .init(color: .black, location: 0.08),
                                                .init(color: .black, location: 0.90),
                                                .init(color: .clear, location: 1.0)
                                            ],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            case .queue:
                                upNextPanel
                                    .frame(width: rightPanelWidth, height: availableHeight)
                                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            case .artwork, .video:
                                EmptyView()
                            }
                        }
                    }
                    .frame(height: availableHeight)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 24)

                    Spacer(minLength: 92)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
        }
        .background {
            if selectedMode == .video {
                SyncedVideoClockBridge(player: player, videoController: videoController)
            }
        }
        .onAppear {
            if selectedMode == .video {
                videoController.loadIfNeeded(
                    for: player.currentTrack,
                    currentTime: player.currentTime,
                    isPlaying: player.isPlaying,
                    rate: player.playbackRate
                )
            }
        }
        .onChange(of: selectedMode) { _, mode in
            if mode == .video {
                videoController.loadIfNeeded(
                    for: player.currentTrack,
                    currentTime: player.currentTime,
                    isPlaying: player.isPlaying,
                    rate: player.playbackRate
                )
            } else {
                videoController.stopAndClear()
            }
        }
        .onChange(of: player.currentTrack?.id) { _, _ in
            if selectedMode == .video {
                videoController.loadIfNeeded(
                    for: player.currentTrack,
                    currentTime: player.currentTime,
                    isPlaying: player.isPlaying,
                    rate: player.playbackRate
                )
            }
        }
        .onDisappear {
            videoController.stopAndClear()
        }
        .task(id: "\(player.currentTrack?.id.uuidString ?? "none")|\(preferences.animatedCanvasEnabled)") {
            canvasAsset = nil
            guard preferences.animatedCanvasEnabled, let track = player.currentTrack else { return }
            let fetched = await CanvasService.shared.fetchSongCanvas(
                title: track.title,
                artist: track.artist,
                album: track.album == "Sur Music" ? nil : track.album
            )
            if player.currentTrack?.id == track.id {
                canvasAsset = fetched
            }
        }
    }

    @ViewBuilder
    private func videoStageView(width: CGFloat) -> some View {
        let videoHeight = max(180, width * (9.0 / 16.0) - 36)
        VStack(spacing: 10) {
            Group {
                switch videoController.backend {
                case .youtubeIFrame(let videoId):
                    // Official YouTube IFrame Player with zero overlays on top of the player
                    YouTubeIFramePlayerView(videoId: videoId, controller: videoController)
                        .frame(width: width, height: videoHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                case .avPlayer:
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.black)
                        NativeVideoLayerView(player: videoController.videoPlayer)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        if videoController.isLoading {
                            SurMusicBrandLoader(message: "Loading synced music video...", lightForeground: true)
                                .padding(24)
                                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }
                    }
                    .frame(width: width, height: videoHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 0.9)
                    )

                case .none:
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.black)
                        if videoController.isLoading {
                            SurMusicBrandLoader(message: "Loading synced music video...", lightForeground: true)
                                .padding(24)
                        } else if let error = videoController.errorMessage {
                            VStack(spacing: 12) {
                                Image(systemName: "video.slash.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.white.opacity(0.75))
                                Text(error)
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.8))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                                HStack(spacing: 10) {
                                    Button {
                                        videoController.stopAndClear()
                                        videoController.loadIfNeeded(
                                            for: player.currentTrack,
                                            currentTime: player.currentTime,
                                            isPlaying: player.isPlaying,
                                            rate: player.playbackRate
                                        )
                                    } label: {
                                        Label("Retry", systemImage: "arrow.clockwise")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .liquidGlass(in: Capsule(), interactive: true)
                                    }
                                    .buttonStyle(.plain)

                                    if videoController.noSmoothStreamAvailable {
                                        Button {
                                            videoController.switchVideoMode(
                                                .hdYouTube,
                                                at: player.currentTime,
                                                isPlaying: player.isPlaying,
                                                rate: player.playbackRate
                                            )
                                        } label: {
                                            Label("Try HD", systemImage: "sparkles.tv")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 7)
                                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }

                                HStack(spacing: 8) {
                                    TextField("Paste YouTube link or video ID...", text: $customVideoURLInput)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(.white.opacity(0.12), in: Capsule())
                                        .frame(maxWidth: 260)
                                        .onSubmit {
                                            videoController.loadCustomYouTubeVideo(
                                                customVideoURLInput,
                                                currentTime: player.currentTime,
                                                isPlaying: player.isPlaying,
                                                rate: player.playbackRate
                                            )
                                        }

                                    Button("Play Video") {
                                        videoController.loadCustomYouTubeVideo(
                                            customVideoURLInput,
                                            currentTime: player.currentTime,
                                            isPlaying: player.isPlaying,
                                            rate: player.playbackRate
                                        )
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                                    .contentShape(Capsule())
                                    .buttonStyle(.plain)
                                    .disabled(customVideoURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                                .padding(.top, 4)
                            }
                        }
                    }
                    .frame(width: width, height: videoHeight)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 0.9)
                    )
                }
            }
            .shadow(color: .black.opacity(0.38), radius: 22, y: 10)

            // Toolbar placed outside/below the video player so zero overlays sit on top of the player
            if videoController.backend != .none {
                HStack(spacing: 8) {
                    Spacer()

                    Button {
                        showCustomVideoPopover.toggle()
                    } label: {
                        Label("YouTube Link", systemImage: "link")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .liquidGlass(in: Capsule(), interactive: true)
                    }
                    .buttonStyle(.plain)
                    .help("Play a custom YouTube video link")
                    .popover(isPresented: $showCustomVideoPopover, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Play Custom YouTube Video")
                                .font(.caption.weight(.bold))
                            HStack(spacing: 8) {
                                TextField("https://youtube.com/watch?v=...", text: $customVideoURLInput)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 220)
                                    .onSubmit {
                                        showCustomVideoPopover = false
                                        videoController.loadCustomYouTubeVideo(
                                            customVideoURLInput,
                                            currentTime: player.currentTime,
                                            isPlaying: player.isPlaying,
                                            rate: player.playbackRate
                                        )
                                    }
                                Button("Play") {
                                    showCustomVideoPopover = false
                                    videoController.loadCustomYouTubeVideo(
                                        customVideoURLInput,
                                        currentTime: player.currentTime,
                                        isPlaying: player.isPlaying,
                                        rate: player.playbackRate
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.appleMusicRed)
                            }
                        }
                        .padding(12)
                    }

                    Button {
                        videoController.sync(
                            to: player.currentTime,
                            isPlaying: player.isPlaying,
                            rate: player.playbackRate,
                            forceSeek: true
                        )
                    } label: {
                        Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .liquidGlass(in: Capsule(), interactive: true)
                    }
                    .buttonStyle(.plain)
                    .help("Resync video to audio")

                    let hlsOptions = videoController.hlsStreamsForMenu
                    if videoController.backend == .avPlayer, !hlsOptions.isEmpty {
                        Menu {
                            ForEach(hlsOptions) { opt in
                                Button {
                                    videoController.selectQuality(
                                        opt,
                                        at: player.currentTime,
                                        isPlaying: player.isPlaying,
                                        rate: player.playbackRate
                                    )
                                } label: {
                                    HStack {
                                        Text(opt.qualityLabel)
                                        if opt.id == videoController.selectedStream?.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 10, weight: .bold))
                                Text(videoController.activeQualityDisplayLabel)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .liquidGlass(in: Capsule(), interactive: true)
                        }
                        .menuStyle(.borderlessButton)
                    } else {
                        Text(videoController.activeQualityDisplayLabel)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .liquidGlass(in: Capsule())
                    }

                    // Smooth / HD (YouTube player) mode selector + actual >=720p HD badge
                    Menu {
                        ForEach(AppPreferences.VideoPlaybackMode.allCases, id: \.self) { mode in
                            Button {
                                videoController.switchVideoMode(
                                    mode,
                                    at: player.currentTime,
                                    isPlaying: player.isPlaying,
                                    rate: player.playbackRate
                                )
                            } label: {
                                VStack(alignment: .leading) {
                                    Label(
                                        mode.rawValue,
                                        systemImage: preferences.videoPlaybackMode == mode ? "checkmark" : "play.rectangle"
                                    )
                                    if let sub = mode.subtitle {
                                        Text(sub)
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(preferences.videoPlaybackMode == .hdYouTube ? "YouTube Player" : "Smooth")
                                .font(.system(size: 11, weight: .semibold))
                            if videoController.isActualHD {
                                Text("HD")
                                    .font(.system(size: 9, weight: .heavy))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.appleMusicRed, in: Capsule())
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .liquidGlass(in: Capsule(), interactive: true)
                    }
                    .menuStyle(.borderlessButton)
                    .help("Switch between Smooth (native) and HD (YouTube player)")
                }
                .frame(width: width)
            }
        }
    }

    private func modeIcon(_ mode: PanelMode) -> String {
        switch mode {
        case .artwork: return "photo.fill"
        case .video: return "play.rectangle.fill"
        case .lyrics: return "quote.bubble.fill"
        case .queue: return "list.bullet"
        }
    }

    @State private var queueSavedNotice = false
    @State private var showMixPopover = false

    private var upNextPanel: some View {
        let historyItems = Array(library.recentlyPlayed.filter { $0.id != player.currentTrack?.id }.prefix(8))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Up Next")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                if !player.upNext.isEmpty {
                    Button(queueSavedNotice ? "Saved ✓" : "Save Playlist") {
                        let baseTitle = player.currentTrack?.title ?? "Up Next"
                        let allTracks = (player.currentTrack.map { [$0] } ?? []) + player.upNext
                        library.saveQueueAsPlaylist(name: "\(baseTitle) Radio", tracks: allTracks)
                        queueSavedNotice = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                            queueSavedNotice = false
                        }
                    }
                    .buttonStyle(SurPressScaleButtonStyle())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.82))

                    Button("Clear") {
                        player.clearQueue()
                    }
                    .buttonStyle(SurPressScaleButtonStyle())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.appleMusicRed)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)

            Divider().overlay(.white.opacity(0.12))

            if player.upNext.isEmpty && historyItems.isEmpty {
                ContentUnavailableView(
                    "Up Next is Empty",
                    systemImage: "music.note.list",
                    description: Text("Related songs will appear here automatically.")
                )
                .foregroundStyle(.white.opacity(0.75))
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if !historyItems.isEmpty {
                            Text("HISTORY")
                                .font(SurTokens.TypeScale.badge)
                                .tracking(0.8)
                                .foregroundStyle(.white.opacity(0.55))
                                .padding(.horizontal, 4)

                            ForEach(historyItems) { pastTrack in
                                Button {
                                    player.play(track: pastTrack, in: historyItems)
                                } label: {
                                    HStack(spacing: 12) {
                                        ArtworkView(data: pastTrack.artworkData, artworkURL: pastTrack.artworkURL, cornerRadius: 7)
                                            .frame(width: 38, height: 38)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pastTrack.title)
                                                .font(SurTokens.TypeScale.rowTitle)
                                                .foregroundStyle(.white.opacity(0.88))
                                                .lineLimit(1)
                                            Text(pastTrack.artist)
                                                .font(SurTokens.TypeScale.rowSubtitle)
                                                .foregroundStyle(.white.opacity(0.55))
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.4))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(SurPressScaleButtonStyle())
                            }
                        }

                        if !player.upNext.isEmpty {
                            Text("CONTINUE PLAYING")
                                .font(SurTokens.TypeScale.badge)
                                .tracking(0.8)
                                .foregroundStyle(.white.opacity(0.55))
                                .padding(.horizontal, 4)
                                .padding(.top, historyItems.isEmpty ? 0 : 8)

                            ForEach(player.upNext) { nextTrack in
                                Button {
                                    player.jumpToQueuedTrack(nextTrack)
                                } label: {
                                    HStack(spacing: 12) {
                                        ArtworkView(data: nextTrack.artworkData, artworkURL: nextTrack.artworkURL, cornerRadius: 7)
                                            .frame(width: 42, height: 42)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(nextTrack.title)
                                                .font(SurTokens.TypeScale.rowTitle)
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Text(nextTrack.artist)
                                                .font(SurTokens.TypeScale.rowSubtitle)
                                                .foregroundStyle(.white.opacity(0.65))
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if nextTrack.duration > 0 {
                                            Text(nextTrack.formattedDuration)
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(.white.opacity(0.55))
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(SurPressScaleButtonStyle())
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }
}

/// Only mounted when Video mode is active so `player.currentTime` never triggers backdrop redraws.
private struct SyncedVideoClockBridge: View {
    @Bindable var player: AudioPlayerEngine
    var videoController: SyncedVideoController

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .onChange(of: player.currentTime) { _, newTime in
                videoController.sync(to: newTime, isPlaying: player.isPlaying, rate: player.playbackRate)
            }
            .onChange(of: player.isPlaying) { _, playing in
                videoController.sync(to: player.currentTime, isPlaying: playing, rate: player.playbackRate)
            }
            .onChange(of: player.playbackRate) { _, newRate in
                videoController.sync(to: player.currentTime, isPlaying: player.isPlaying, rate: newRate)
            }
    }
}
