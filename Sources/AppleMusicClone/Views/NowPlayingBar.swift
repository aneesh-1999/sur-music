import SwiftUI

/// Modern Liquid Glass floating Now Playing bar with Spotify-style 3-zone ergonomics
/// and Apple Music's #FA243C accent.
struct NowPlayingBar: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    @Binding var showLyrics: Bool
    @Binding var showExpandedPlayer: Bool
    @Binding var expandedPlayerMode: ExpandedNowPlayingView.PanelMode
    var onOpenArtist: ((Track) -> Void)? = nil
    @Environment(\.openWindow) private var openWindow

    @State private var showQueuePopover = false
    @State private var showOptionsPopover = false
    @State private var showPlaylistPopover = false
    @State private var showEqualizerPopover = false
    @State private var ambientPalette: SurArtworkPalette = .fallback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var preferences: AppPreferences { .shared }

    var body: some View {
        Group {
            switch preferences.miniPlayerLayout {
            case .standard:
                standardBar
            case .compact:
                compactBar
            case .artworkOnly:
                artworkOnlyBar
            }
        }
        .task(id: player.currentTrack?.id) {
            ambientPalette = await SurArtworkPaletteCache.shared.palette(for: player.currentTrack)
        }
    }

    @ViewBuilder
    private var standardBar: some View {
        HStack(spacing: 16) {
            // LEFT ZONE: Artwork + Title/Artist + Favorite
            HStack(spacing: 12) {
                if let track = player.currentTrack {
                    Button {
                        withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) {
                            showExpandedPlayer.toggle()
                        }
                    } label: {
                        ZStack {
                            ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 10, shadowRadius: 8)
                                .frame(width: 48, height: 48)

                            if player.isLoadingStream {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(.black.opacity(0.5))
                                    .frame(width: 48, height: 48)
                                MusicWaveformBars(barCount: 4, width: 3, maxHeight: 16, tint: .white)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Open Now Playing")

                    VStack(alignment: .leading, spacing: 2) {
                        Button {
                            withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) {
                                showExpandedPlayer.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(track.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                                if player.isPlaying {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color.appleMusicRed)
                                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Open Now Playing")

                        HStack(spacing: 6) {
                            Button {
                                onOpenArtist?(track)
                            } label: {
                                Text(track.artist)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Go to Artist")

                            let q = player.activeQualityLabel.isEmpty ? (track.isOnline ? "AAC 256k" : track.url.pathExtension.uppercased()) : player.activeQualityLabel
                            if !q.isEmpty {
                                Text(EqualizerEngine.shared.isEnabled ? "\(q) · EQ" : q)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(minWidth: 100, maxWidth: 190, alignment: .leading)

                    Button {
                        if let existing = library.tracks.first(where: { $0.id == track.id || (track.videoId != nil && $0.videoId == track.videoId) }) {
                            library.toggleFavorite(trackID: existing.id)
                        } else {
                            _ = library.addOnlineTrack(track, favorite: true)
                        }
                    } label: {
                        let isFav = library.tracks.first(where: { $0.id == track.id || (track.videoId != nil && $0.videoId == track.videoId) })?.isFavorite ?? track.isFavorite
                        Image(systemName: isFav ? "star.fill" : "star")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(isFav ? Color.appleMusicRed : .secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.90))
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
                            onOpenArtist?(track)
                        } label: {
                            Label("Go to Artist", systemImage: "music.mic")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .contentShape(Circle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("More Options")
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.quaternary.opacity(0.5))
                        .frame(width: 48, height: 48)
                        .overlay {
                            Image(systemName: "music.note")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.appleMusicRed)
                        }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sur Music")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Ready to play")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .frame(minWidth: 120, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // CENTER ZONE: Transport Controls + Modern Scrubber
            VStack(spacing: 5) {
                HStack(spacing: 18) {
                    GlassIconButton(
                        systemName: "shuffle",
                        size: 12,
                        isActive: player.isShuffled,
                        helpText: "Shuffle"
                    ) {
                        player.toggleShuffle()
                    }

                    GlassIconButton(systemName: "backward.fill", size: 15, disabled: player.currentTrack == nil) {
                        player.playPrevious()
                    }

                    Button {
                        player.togglePlayPause()
                    } label: {
                        ZStack {
                            Image(systemName: player.showsPauseIcon ? "pause.fill" : "play.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                            if player.isLoadingStream && player.wantsToPlay {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(.white)
                                    .offset(x: 11, y: -11)
                            }
                        }
                        .frame(width: 36, height: 36)
                        .background(Color.appleMusicRed.gradient, in: Circle())
                        .shadow(color: Color.appleMusicRed.opacity(0.4), radius: 8, y: 2)
                        .contentShape(Circle())
                    }
                    .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                    .disabled(player.currentTrack == nil)

                    GlassIconButton(systemName: "forward.fill", size: 15, disabled: player.currentTrack == nil) {
                        player.playNext()
                    }

                    GlassIconButton(
                        systemName: player.repeatMode.systemImage,
                        size: 12,
                        isActive: player.repeatMode != .off,
                        helpText: "Repeat"
                    ) {
                        player.cycleRepeatMode()
                    }
                }

                NowPlayingBarProgressRow(player: player)
            }
            .frame(maxWidth: 470)

            // RIGHT ZONE: Add to Playlist, Download, Options, Lyrics, Queue, Volume, Expand, MiniPlayer
            HStack(spacing: 10) {
                if let track = player.currentTrack {
                    GlassIconButton(
                        systemName: "plus.rectangle.on.folder",
                        size: 13,
                        isActive: showPlaylistPopover,
                        helpText: "Add to Playlist"
                    ) {
                        showPlaylistPopover.toggle()
                    }
                    .popover(isPresented: $showPlaylistPopover, arrowEdge: .top) {
                        AddToPlaylistPopover(track: track, library: library, isPresented: $showPlaylistPopover)
                    }
                }

                if let track = player.currentTrack, track.isOnline {
                    let vid = track.videoId ?? ""
                    let isDownloading = library.activeDownloads.contains(vid)
                    let isDownloaded = library.tracks.first(where: { $0.videoId == vid })?.isDownloaded ?? track.isDownloaded

                    Button {
                        if !isDownloaded && !isDownloading {
                            Task { await library.downloadTrack(track) }
                        }
                    } label: {
                        if isDownloading {
                            ProgressView().controlSize(.small)
                                .frame(width: 26, height: 26)
                        } else {
                            Image(systemName: isDownloaded ? "arrow.down.circle.fill" : "arrow.down.circle")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(isDownloaded ? Color.appleMusicRed : .secondary)
                                .frame(width: 26, height: 26)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(isDownloaded ? "Downloaded" : "Download")
                }

                let timerActive = player.sleepTimerRemaining != nil || player.stopAfterCurrentTrack || player.playbackRate != 1.0
                Button {
                    showOptionsPopover.toggle()
                } label: {
                    Image(systemName: (player.sleepTimerRemaining != nil || player.stopAfterCurrentTrack) ? "moon.zzz.fill" : "timer")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(timerActive ? Color.appleMusicRed : .secondary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help("Sleep Timer & Playback Options")
                .popover(isPresented: $showOptionsPopover, arrowEdge: .top) {
                    PlaybackOptionsPopover(player: player)
                }

                GlassIconButton(
                    systemName: "slider.vertical.3",
                    size: 13,
                    isActive: EqualizerEngine.shared.isEnabled || showEqualizerPopover,
                    helpText: "10-Band Equalizer & Headphone Presets"
                ) {
                    showEqualizerPopover.toggle()
                }
                .popover(isPresented: $showEqualizerPopover, arrowEdge: .top) {
                    EqualizerView(compact: true)
                        .padding(16)
                        .frame(width: 450)
                }

                let lyricsOpen = showExpandedPlayer && expandedPlayerMode == .lyrics
                GlassIconButton(
                    systemName: lyricsOpen ? "quote.bubble.fill" : "quote.bubble",
                    size: 13,
                    isActive: lyricsOpen,
                    helpText: "Now Playing Lyrics"
                ) {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.85)) {
                        if showExpandedPlayer && expandedPlayerMode == .lyrics {
                            showExpandedPlayer = false
                            expandedPlayerMode = .artwork
                        } else {
                            expandedPlayerMode = .lyrics
                            showExpandedPlayer = true
                        }
                    }
                }

                Button {
                    showQueuePopover.toggle()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(showQueuePopover ? Color.appleMusicRed : .secondary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help("Queue")
                .popover(isPresented: $showQueuePopover, arrowEdge: .top) {
                    QueuePopoverView(player: player)
                }

                HStack(spacing: 6) {
                    Button {
                        player.isMuted.toggle()
                    } label: {
                        Image(systemName: volumeIcon)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                    }
                    .buttonStyle(.plain)

                    GlassVolumeBar(volume: Binding(
                        get: { player.isMuted ? 0 : Double(player.volume) },
                        set: { newVal in
                            player.isMuted = false
                            player.volume = Float(newVal)
                        }
                    ))
                    .frame(width: 74)
                }

                GlassIconButton(
                    systemName: showExpandedPlayer ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                    size: 12,
                    isActive: showExpandedPlayer,
                    helpText: showExpandedPlayer ? "Collapse Now Playing" : "Expand Now Playing"
                ) {
                    withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                        showExpandedPlayer.toggle()
                    }
                }

                GlassIconButton(systemName: "pip.enter", size: 13, helpText: "MiniPlayer") {
                    openWindow(id: "miniplayer")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(ambientPalette.primary.opacity(0.14))
        )
        .surGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.24), radius: 22, y: 10)
        .frame(maxWidth: 1120)
        .padding(.horizontal, 28)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var compactBar: some View {
        HStack(spacing: 12) {
            if let track = player.currentTrack {
                Button {
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) {
                        showExpandedPlayer.toggle()
                    }
                } label: {
                    ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 9, shadowRadius: 6)
                        .frame(width: 40, height: 40)
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(track.artist)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        let q = player.activeQualityLabel.isEmpty ? (track.isOnline ? "AAC 256k" : track.url.pathExtension.uppercased()) : player.activeQualityLabel
                        if !q.isEmpty {
                            Text(q)
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                    }
                }
                .frame(maxWidth: 190, alignment: .leading)
            } else {
                Text("Not Playing")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }

            HStack(spacing: 10) {
                Button { player.playPrevious() } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 13))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(player.currentTrack == nil)

                Button { player.togglePlayPause() } label: {
                    ZStack {
                        Image(systemName: player.showsPauseIcon ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                        if player.isLoadingStream && player.wantsToPlay {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                                .offset(x: 10, y: -10)
                        }
                    }
                    .frame(width: 34, height: 34)
                    .background(Color.appleMusicRed.gradient, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(player.currentTrack == nil)

                Button { player.playNext() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 13))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(player.currentTrack == nil)
            }

            Button {
                showOptionsPopover.toggle()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showOptionsPopover, arrowEdge: .top) {
                PlaybackOptionsPopover(player: player)
            }

            GlassIconButton(
                systemName: showExpandedPlayer ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                size: 11,
                isActive: showExpandedPlayer,
                helpText: "Expand Now Playing"
            ) {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) {
                    showExpandedPlayer.toggle()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlass(in: Capsule())
        .shadow(color: .black.opacity(0.24), radius: 20, y: 10)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var artworkOnlyBar: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.85)) {
                    showExpandedPlayer.toggle()
                }
            } label: {
                ArtworkView(data: player.currentTrack?.artworkData, artworkURL: player.currentTrack?.artworkURL, cornerRadius: 12, shadowRadius: 6)
                    .frame(width: 44, height: 44)
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .help(player.currentTrack.map { "\($0.title) — \($0.artist)" } ?? "Open Now Playing")

            Button { player.togglePlayPause() } label: {
                ZStack {
                    Image(systemName: player.showsPauseIcon ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    if player.isLoadingStream && player.wantsToPlay {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(.white)
                            .offset(x: 11, y: -11)
                    }
                }
                .frame(width: 36, height: 36)
                .background(Color.appleMusicRed.gradient, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(player.currentTrack == nil)

            Button { player.playNext() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 13))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(player.currentTrack == nil)

            Button {
                showOptionsPopover.toggle()
            } label: {
                Image(systemName: "rectangle.3.group")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Mini-Player Layout & Playback Options")
            .popover(isPresented: $showOptionsPopover, arrowEdge: .top) {
                PlaybackOptionsPopover(player: player)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlass(in: Capsule())
        .shadow(color: .black.opacity(0.24), radius: 20, y: 10)
        .padding(.bottom, 12)
    }

    private var volumeIcon: String {
        if player.isMuted || player.volume == 0 {
            return "speaker.slash.fill"
        } else if player.volume < 0.35 {
            return "speaker.wave.1.fill"
        } else if player.volume < 0.7 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }
}

struct GlassIconButton: View {
    let systemName: String
    var size: CGFloat = 13
    var isActive: Bool = false
    var disabled: Bool = false
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isActive ? Color.appleMusicRed : (isHovered ? .primary : .secondary))
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(isHovered ? Color.primary.opacity(0.08) : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}

/// Isolated progress row so `player.currentTime` updates never redraw the entire NowPlayingBar.
private struct NowPlayingBarProgressRow: View {
    @Bindable var player: AudioPlayerEngine

    var body: some View {
        HStack(spacing: 8) {
            Text(Track.formatTime(player.currentTime))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)

            GlassProgressBar(
                value: player.currentTime,
                total: max(player.duration, 1),
                accent: Color.appleMusicRed,
                onScrubStart: { player.beginScrubbing() },
                onScrubEnd: { newTime in player.endScrubbing(at: newTime) }
            )
            .frame(minWidth: 240, maxWidth: 390)

            Text(Track.formatTime(player.duration))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)
        }
    }
}

// MARK: - Custom Liquid Glass Progress & Volume Bars

struct GlassProgressBar: View {
    let value: TimeInterval
    let total: TimeInterval
    var accent: Color = .white
    var onScrubStart: () -> Void
    var onScrubEnd: (TimeInterval) -> Void

    @State private var isHovered = false
    @State private var isDragging = false
    @State private var dragFraction: Double = 0

    private var fraction: Double {
        if isDragging { return dragFraction }
        guard total > 0 else { return 0 }
        return min(max(value / total, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            let height: CGFloat = (isHovered || isDragging) ? 6 : 4
            let fillW = max(0, geo.size.width * fraction)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.primary.opacity(0.16))
                    .frame(height: height)

                Capsule()
                    .fill(accent)
                    .frame(width: fillW, height: height)

                if isHovered || isDragging {
                    Circle()
                        .fill(.white)
                        .frame(width: 11, height: 11)
                        .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                        .offset(x: max(0, min(geo.size.width - 11, fillW - 5.5)))
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            onScrubStart()
                        }
                        let frac = min(max(gesture.location.x / max(geo.size.width, 1), 0), 1)
                        dragFraction = frac
                    }
                    .onEnded { gesture in
                        let frac = min(max(gesture.location.x / max(geo.size.width, 1), 0), 1)
                        isDragging = false
                        onScrubEnd(frac * total)
                    }
            )
        }
        .frame(height: 16)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

struct GlassVolumeBar: View {
    @Binding var volume: Double
    @State private var isHovered = false

    var body: some View {
        GeometryReader { geo in
            let height: CGFloat = isHovered ? 6 : 4
            let fillW = max(0, geo.size.width * min(max(volume, 0), 1))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.primary.opacity(0.16))
                    .frame(height: height)

                Capsule()
                    .fill(.primary.opacity(0.75))
                    .frame(width: fillW, height: height)

                if isHovered {
                    Circle()
                        .fill(.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: .black.opacity(0.25), radius: 2)
                        .offset(x: max(0, min(geo.size.width - 10, fillW - 5)))
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let frac = min(max(gesture.location.x / max(geo.size.width, 1), 0), 1)
                        volume = frac
                    }
            )
        }
        .frame(height: 16)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

/// Popover for adding a track to any playlist or creating a new playlist.
struct AddToPlaylistPopover: View {
    let track: Track
    @Bindable var library: MusicLibraryStore
    @Binding var isPresented: Bool

    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add to Playlist")
                .font(.headline)

            Divider()

            if library.playlists.isEmpty {
                Text("No playlists yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(library.playlists) { playlist in
                            let tracks = library.tracks(in: playlist)
                            Button {
                                let saved = track.isOnline ? library.addOnlineTrack(track) : track
                                library.addTrack(saved.id, toPlaylist: playlist.id)
                                isPresented = false
                            } label: {
                                HStack(spacing: 10) {
                                    PlaylistArtworkView(
                                        tracks: tracks,
                                        customArtworkData: playlist.customArtworkData,
                                        cornerRadius: 6
                                    )
                                    .frame(width: 30, height: 30)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(playlist.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .lineLimit(1)
                                        Text("\(tracks.count) \(tracks.count == 1 ? "song" : "songs")")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: "plus.circle")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Color.appleMusicRed)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 200)
            }

            Divider()

            HStack(spacing: 8) {
                TextField("New playlist name...", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { createAndAdd() }

                Button("Create") {
                    createAndAdd()
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.appleMusicRed)
            }
        }
        .padding(14)
        .frame(width: 270)
    }

    private func createAndAdd() {
        let saved = track.isOnline ? library.addOnlineTrack(track) : track
        let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        library.createPlaylist(name: title.isEmpty ? saved.title : title, initialTrackIDs: [saved.id])
        newName = ""
        isPresented = false
    }
}

/// Popover for Sleep Timer, Playback Speed, and Autoplay Related Radio.
struct PlaybackOptionsPopover: View {
    @Bindable var player: AudioPlayerEngine

    private let speeds: [Float] = [0.75, 1.0, 1.25, 1.5]
    private let timerMinutes: [Int] = [15, 30, 45, 60]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Playback Options")
                    .font(.headline)
                Spacer()
                if let remaining = player.sleepTimerRemaining {
                    Text(Track.formatTime(remaining))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.appleMusicRed)
                } else if player.stopAfterCurrentTrack {
                    Text("End of Track")
                        .font(.caption.bold())
                        .foregroundStyle(Color.appleMusicRed)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Sleep Timer")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Button("Off") {
                        player.setSleepTimer(minutes: nil)
                    }
                    .buttonStyle(.bordered)
                    .tint((player.sleepTimerRemaining == nil && !player.stopAfterCurrentTrack) ? Color.appleMusicRed : .secondary)

                    Button("Track End") {
                        player.setStopAfterCurrentTrack()
                    }
                    .buttonStyle(.bordered)
                    .tint(player.stopAfterCurrentTrack ? Color.appleMusicRed : .secondary)
                }

                HStack(spacing: 6) {
                    ForEach(timerMinutes, id: \.self) { mins in
                        Button("\(mins)m") {
                            player.setSleepTimer(minutes: mins)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Playback Speed")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach(speeds, id: \.self) { speed in
                        let isSelected = abs(player.playbackRate - speed) < 0.01
                        Button(String(format: "%.2g×", speed)) {
                            player.playbackRate = speed
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isSelected ? Color.appleMusicRed : .gray.opacity(0.3))
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Crossfade")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach([0.0, 2.0, 3.0, 5.0, 8.0], id: \.self) { secs in
                        let isSelected = abs(AppPreferences.shared.crossfadeSeconds - secs) < 0.1
                        Button(secs == 0 ? "Off" : "\(Int(secs))s") {
                            AppPreferences.shared.crossfadeSeconds = secs
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isSelected ? Color.appleMusicRed : .gray.opacity(0.3))
                    }
                }
            }

            Divider()

            Toggle("Autoplay Related Songs", isOn: $player.autoPlayRelated)
                .toggleStyle(.switch)
                .tint(Color.appleMusicRed)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Mini-Player Layout")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    ForEach(MiniPlayerLayout.allCases) { layout in
                        let isSelected = AppPreferences.shared.miniPlayerLayout == layout
                        Button(layout.rawValue) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                AppPreferences.shared.miniPlayerLayout = layout
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isSelected ? Color.appleMusicRed : .gray.opacity(0.3))
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 260)
    }
}

/// Popover showing the "Playing Next" queue.
struct QueuePopoverView: View {
    @Bindable var player: AudioPlayerEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Playing Next")
                    .font(.headline)
                Spacer()
                if !player.upNext.isEmpty {
                    Button("Clear") {
                        player.clearQueue()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .foregroundStyle(Color.appleMusicRed)
                }
            }
            .padding()

            Divider()

            if player.upNext.isEmpty {
                ContentUnavailableView(
                    "Queue is Empty",
                    systemImage: "music.note.list",
                    description: Text("Right-click any song and choose Play Next or Add to Queue.")
                )
                .frame(width: 300, height: 220)
            } else {
                List {
                    ForEach(player.upNext) { track in
                        HStack(spacing: 10) {
                            ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 5)
                                .frame(width: 36, height: 36)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Text(track.formattedDuration)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            player.jumpToQueuedTrack(track)
                        }
                    }
                    .onDelete { offsets in
                        player.removeFromQueue(at: offsets)
                    }
                }
                .listStyle(.plain)
                .frame(width: 320, height: 340)
            }
        }
    }
}
