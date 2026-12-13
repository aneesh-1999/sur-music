import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    @Bindable var preferences: AppPreferences

    @State private var selection: SidebarItem = .onlineBrowse
    @State private var activeOnlineArtist: LastWaveOnlineService.OnlineArtist?
    @State private var activeLibraryAlbum: Album?
    @State private var searchText: String = ""
    @State private var showLyrics: Bool = false
    @State private var showExpandedPlayer: Bool = false
    @State private var expandedPlayerMode: ExpandedNowPlayingView.PanelMode = .artwork
    @State private var isCreatingPlaylist = false
    @State private var newPlaylistName = ""
    @State private var renamingPlaylist: Playlist?
    @State private var renameText = ""
    @State private var playbackErrorMessage: String?
    @State private var ambientPalette: SurArtworkPalette = .fallback
    @State private var measuredBarHeight: CGFloat = 90
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var bottomBarInset: CGFloat {
        guard player.currentTrack != nil else { return 0 }
        return measuredBarHeight + 24
    }

    /// The floating sidebar always stops above the player bar so the two never overlap.
    private var sidebarBottomPadding: CGFloat {
        player.currentTrack != nil ? measuredBarHeight + 6 : 10
    }

    private var isShowingDetailPage: Bool {
        activeOnlineArtist != nil || activeLibraryAlbum != nil
    }

    var body: some View {
        let scale = preferences.uiScale
        Group {
            if abs(scale - 1.0) > 0.01 {
                GeometryReader { geo in
                    rootStage
                        .frame(width: geo.size.width / scale, height: geo.size.height / scale)
                        .scaleEffect(scale, anchor: .center)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            } else {
                rootStage
            }
        }
        .frame(minWidth: 980, minHeight: 640)
        .preferredColorScheme(preferences.surfaceStyle.colorScheme)
    }

    @ViewBuilder
    private var rootStage: some View {
        ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 0) {
                modernSidebar
                    .padding(.leading, 10)
                    .padding(.top, 10)
                    .padding(.bottom, sidebarBottomPadding)
                    .zIndex(10)

                VStack(spacing: 0) {
                    if library.isScanning {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(library.scanProgressMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(.bar)
                        Divider()
                    }

                    mainContentArea
                        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)

                if showLyrics && !showExpandedPlayer {
                    Divider().opacity(0.35)
                    LyricsSidePanel(player: player, preferences: preferences)
                        .frame(width: 340)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }

            // Full-width floating player bar (the sidebar card stops above it)
            if player.currentTrack != nil || showExpandedPlayer {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    NowPlayingBar(
                        player: player,
                        library: library,
                        showLyrics: $showLyrics,
                        showExpandedPlayer: $showExpandedPlayer,
                        expandedPlayerMode: $expandedPlayerMode,
                        onOpenArtist: { track in openArtist(for: track) }
                    )
                }
                .onPreferenceChange(NowPlayingBarHeightPreferenceKey.self) { height in
                    if abs(measuredBarHeight - height) > 0.5 {
                        measuredBarHeight = height
                    }
                }
                .zIndex(100)
            }

            // Back button lives in the content column, never over the sidebar or traffic lights
            if isShowingDetailPage && !showExpandedPlayer {
                Button {
                    activeOnlineArtist = nil
                    activeLibraryAlbum = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 30, height: 30)
                        .surGlass(in: Circle(), interactive: true)
                        .contentShape(Circle())
                }
                .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                .help("Back")
                .padding(.leading, Self.sidebarWidth + 10 + 16)
                .padding(.top, 12)
                .zIndex(150)
            }

            if !preferences.hasCompletedOnboarding {
                OnboardingOverlayView(library: library, preferences: preferences)
                    .zIndex(200)
                    .transition(.opacity)
            }

            if let update = AppUpdaterService.shared.availableUpdate {
                VStack {
                    HStack {
                        Spacer()
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.down.app.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.appleMusicRed)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Update Available · v\(update.version)")
                                    .font(.system(size: 12.5, weight: .bold))
                                Text("Ready to download & install")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Button {
                                Task { await AppUpdaterService.shared.installAvailableUpdate() }
                            } label: {
                                Text(AppUpdaterService.shared.isDownloading ? "Updating…" : "Update")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(AppUpdaterService.shared.isDownloading)

                            Button {
                                AppUpdaterService.shared.dismissUpdateBanner()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 22)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .liquidGlass(in: Capsule())
                        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
                    }
                    .padding(.top, 14)
                    .padding(.trailing, 18)
                    Spacer()
                }
                .zIndex(150)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let banner = PlaybackDiagnosticsStore.shared.activeBanner {
                playbackFailureBannerView(banner)
                    .zIndex(145)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background {
            appSurfaceBackdrop
                .ignoresSafeArea()
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleFileDrop(providers)
        }
        .onAppear {
            Task.detached(priority: .utility) {
                await LastWaveOnlineService.shared.prewarm()
            }
            AppUpdaterService.shared.checkForUpdatesOnLaunch()
            if let lastTrack = library.recentlyPlayed.first {
                player.restoreLastPlayedTrack(lastTrack)
            }
            player.onTrackPlayed = { track in
                library.recordPlayback(of: track)
            }
            player.onPlaybackError = { message in
                if PlaybackDiagnosticsStore.shared.activeBanner == nil {
                    playbackErrorMessage = message
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .surSelectSidebarItem)) { note in
            if let item = note.object as? SidebarItem {
                selectTab(item)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .surToggleLyrics)) { _ in
            withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                showLyrics.toggle()
            }
        }
        .background {
            SurAmbientPaletteBackground(palette: ambientPalette)
        }
        .task(id: player.currentTrack?.id) {
            ambientPalette = await SurArtworkPaletteCache.shared.palette(for: player.currentTrack)
        }
        .alert("New Playlist", isPresented: $isCreatingPlaylist) {
            TextField("Playlist Name", text: $newPlaylistName)
            Button("Create") {
                let created = library.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
                selectTab(.playlist(created.id))
            }
            Button("Cancel", role: .cancel) {
                newPlaylistName = ""
            }
        }
        .alert("Rename Playlist", isPresented: Binding(
            get: { renamingPlaylist != nil },
            set: { if !$0 { renamingPlaylist = nil } }
        )) {
            TextField("Playlist Name", text: $renameText)
            Button("Save") {
                if let playlist = renamingPlaylist {
                    library.renamePlaylist(id: playlist.id, to: renameText)
                }
                renamingPlaylist = nil
            }
            Button("Cancel", role: .cancel) {
                renamingPlaylist = nil
            }
        }
        .alert("Playback Error", isPresented: Binding(
            get: { playbackErrorMessage != nil },
            set: { if !$0 { playbackErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(playbackErrorMessage ?? "")
        }
    }

    // MARK: - Playback Failure Banner

    @ViewBuilder
    private func playbackFailureBannerView(_ banner: PlaybackFailureBanner) -> some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                Image(systemName: banner.kind.symbolName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.appleMusicRed)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(banner.kind.shortBadge.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.appleMusicRed)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.appleMusicRed.opacity(0.16), in: Capsule())
                        Text(banner.trackTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    Text(banner.message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("Retry") {
                    player.retryCurrentTrack()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.appleMusicRed, in: Capsule())
                .buttonStyle(.plain)

                Button {
                    PlaybackDiagnosticsStore.shared.clearBanner()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 680)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
            .padding(.horizontal, 24)
            .padding(.bottom, player.currentTrack == nil ? 24 : 96)
        }
    }

    // MARK: - Main Content Area (Guaranteed Now Playing across ALL tabs)

    @ViewBuilder
    private var mainContentArea: some View {
        if showExpandedPlayer {
            ExpandedNowPlayingView(
                player: player,
                library: library,
                preferences: preferences,
                isPresented: $showExpandedPlayer,
                selectedMode: $expandedPlayerMode,
                onOpenArtist: { track in openArtist(for: track) }
            )
            .transition(.opacity.combined(with: .scale(scale: 0.985)))
        } else {
            detailView
                .safeAreaInset(edge: .top) {
                    Color.clear.frame(height: isShowingDetailPage ? 48 : 12)
                }
                .safeAreaInset(edge: .bottom) {
                    Color.clear.frame(height: bottomBarInset)
                }
        }
    }

    // MARK: - Floating Sidebar

    private static let sidebarWidth: CGFloat = 224

    @ViewBuilder
    private func navItem(_ title: String, _ icon: String, _ item: SidebarItem) -> some View {
        let selected = !showExpandedPlayer && selection == item
        SidebarNavRow(
            title: title,
            isSelected: selected,
            action: { selectTab(item) },
            icon: {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(selected ? Color.appleMusicRed : Color.secondary)
            }
        )
    }

    private var sidebarPlaylistsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                SidebarSectionHeader(title: "Playlists")
                Spacer(minLength: 0)
                Button {
                    PlaylistImporterWindowController.shared.show(library: library) { created in
                        selectTab(.playlist(created.id))
                    }
                } label: {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Import Playlist (Spotify / Apple Music / CSV)")

                Button {
                    newPlaylistName = ""
                    isCreatingPlaylist = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 8)
                .help("New Playlist")
            }

            if library.playlists.isEmpty {
                SidebarNavRow(
                    title: "Create Playlist",
                    isSelected: false,
                    action: {
                        newPlaylistName = ""
                        isCreatingPlaylist = true
                    },
                    icon: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.appleMusicRed)
                    }
                )
            } else {
                ForEach(library.playlists) { playlist in
                    let selected = !showExpandedPlayer && selection == .playlist(playlist.id)
                    SidebarNavRow(
                        title: playlist.name,
                        isSelected: selected,
                        action: { selectTab(.playlist(playlist.id)) },
                        icon: {
                            if let customData = playlist.customArtworkData {
                                ArtworkView(data: customData, cornerRadius: 6)
                                    .frame(width: 22, height: 22)
                            } else {
                                Image(systemName: "music.note.list")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(selected ? Color.appleMusicRed : Color.secondary)
                            }
                        }
                    )
                    .contextMenu {
                        Button("Play") {
                            let tracks = library.tracks(in: playlist)
                            player.playAll(tracks: tracks)
                        }
                        Button("Upload Cover Photo...") {
                            library.promptAndUploadPlaylistArtwork(playlistID: playlist.id)
                        }
                        Button("Rename...") {
                            renamingPlaylist = playlist
                            renameText = playlist.name
                        }
                        Divider()
                        Button("Delete Playlist", role: .destructive) {
                            if selection == .playlist(playlist.id) {
                                selection = .onlineBrowse
                            }
                            library.deletePlaylist(id: playlist.id)
                        }
                    }
                }
            }
        }
    }

    private var modernSidebar: some View {
        let displayName = preferences.userDisplayName.isEmpty ? "Sur Music" : preferences.userDisplayName
        let settingsSelected = !showExpandedPlayer && selection == .settings

        return VStack(spacing: 0) {
            // Brand (top inset clears the traffic lights that float over this card)
            HStack(spacing: 10) {
                SurMusicLogoMark(size: 26)
                Text("Sur Music")
                    .font(.system(size: 15.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 48)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 2) {
                        SidebarSectionHeader(title: "Discover")
                        navItem("Home", "house.fill", .onlineBrowse)
                        navItem("Radio", "dot.radiowaves.left.and.right", .onlineRadio)
                        navItem("Search", "magnifyingglass", .onlineSearch)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        SidebarSectionHeader(title: "Library")
                        navItem("Recently Added", "clock.fill", .recentlyAdded)
                        navItem("History", "clock.arrow.circlepath", .history)
                        navItem("Statistics", "chart.bar.fill", .stats)
                        navItem("Artists", "music.mic", .artists)
                        navItem("Albums", "square.stack.fill", .albums)
                        navItem("Favorites", "heart.fill", .favorites)
                        navItem("Downloaded", "arrow.down.circle.fill", .downloaded)
                    }

                    sidebarPlaylistsSection
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            VStack(spacing: 6) {
                Divider().opacity(0.3).padding(.horizontal, 6)
                SidebarNavRow(
                    title: displayName,
                    subtitle: "Account & Settings",
                    isSelected: settingsSelected,
                    action: { selectTab(.settings) },
                    icon: {
                        ZStack {
                            Circle()
                                .fill(Color.appleMusicRed.gradient)
                                .frame(width: 26, height: 26)
                            Text(String(displayName.prefix(1)).uppercased())
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                    }
                )
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, 10)
        }
        .frame(width: Self.sidebarWidth)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                )
        }
        .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
    }

    @ViewBuilder
    private var appSurfaceBackdrop: some View {
        switch preferences.surfaceStyle {
        case .plainBlack:
            Color.black
        case .midnightGlass:
            ZStack {
                Color(red: 0.03, green: 0.04, blue: 0.08)
                RadialGradient(
                    colors: [preferences.accentTheme.color.opacity(0.14), .clear],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 680
                )
            }
        default:
            Color.clear
        }
    }

    private func selectTab(_ item: SidebarItem) {
        // Resign any detached AppKit table/text responder before remounting the destination tab.
        NSApp.keyWindow?.makeFirstResponder(nil)
        selection = item
        showExpandedPlayer = false
        activeOnlineArtist = nil
        activeLibraryAlbum = nil
    }

    private func openArtist(for track: Track) {
        if track.isOnline {
            Task {
                let matches = (try? await LastWaveOnlineService.shared.searchArtists(query: track.artist, limit: 1)) ?? []
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.2)) {
                        selection = .onlineSearch
                        showExpandedPlayer = false
                        activeLibraryAlbum = nil
                        if let artist = matches.first {
                            activeOnlineArtist = artist
                        }
                    }
                }
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                selection = .artists
                showExpandedPlayer = false
                activeOnlineArtist = nil
                activeLibraryAlbum = nil
            }
        }
    }

    // MARK: - Detail View

    @ViewBuilder
    private var detailView: some View {
        ZStack {
            // Keep Home persistently mounted for 0ms instant tab-back & preserved scroll position
            OnlineBrowseView(
                player: player,
                library: library,
                isActiveTab: selection == .onlineBrowse && !showExpandedPlayer,
                onSelectArtist: { artist in
                    selection = .onlineSearch
                    activeOnlineArtist = artist
                },
                onOpenHistory: {
                    selectTab(.history)
                }
            )
            .opacity(selection == .onlineBrowse ? 1 : 0)
            .allowsHitTesting(selection == .onlineBrowse)
            .accessibilityHidden(selection != .onlineBrowse)

            if selection != .onlineBrowse {
                otherDetailView
            }
        }
    }

    @ViewBuilder
    private var otherDetailView: some View {
        switch selection {
        case .onlineBrowse:
            EmptyView()
        case .onlineRadio:
            OnlineRadioView(player: player)
        case .onlineSearch:
            if let artist = activeOnlineArtist {
                OnlineArtistDetailView(
                    artist: artist,
                    player: player,
                    library: library,
                    onBack: { activeOnlineArtist = nil },
                    onSelectArtist: { nextArtist in activeOnlineArtist = nextArtist }
                )
            } else {
                OnlineSearchView(
                    player: player,
                    library: library,
                    onSelectArtist: { artist in activeOnlineArtist = artist }
                )
            }
        case .recentlyAdded:
            if let album = activeLibraryAlbum {
                AlbumDetailView(
                    album: album,
                    player: player,
                    library: library,
                    onBack: { activeLibraryAlbum = nil }
                )
            } else {
                RecentlyAddedView(
                    searchText: $searchText,
                    player: player,
                    library: library,
                    onSelectAlbum: { album in activeLibraryAlbum = album }
                )
            }
        case .history:
            ListeningHistoryView(player: player, library: library)
        case .stats:
            if let artist = activeOnlineArtist {
                OnlineArtistDetailView(
                    artist: artist,
                    player: player,
                    library: library,
                    onBack: { activeOnlineArtist = nil },
                    onSelectArtist: { nextArtist in activeOnlineArtist = nextArtist }
                )
            } else {
                ListeningStatsView(
                    player: player,
                    library: library,
                    onSelectArtist: { artist in activeOnlineArtist = artist }
                )
            }
        case .artists:
            if let artist = activeOnlineArtist {
                OnlineArtistDetailView(
                    artist: artist,
                    player: player,
                    library: library,
                    onBack: { activeOnlineArtist = nil },
                    onSelectArtist: { nextArtist in activeOnlineArtist = nextArtist }
                )
            } else {
                ArtistsSplitView(
                    searchText: $searchText,
                    player: player,
                    library: library,
                    onSelectOnlineArtist: { artist in
                        activeOnlineArtist = artist
                    }
                )
            }
        case .albums:
            if let album = activeLibraryAlbum {
                AlbumDetailView(
                    album: album,
                    player: player,
                    library: library,
                    onBack: { activeLibraryAlbum = nil }
                )
            } else {
                AlbumsGridView(
                    searchText: $searchText,
                    player: player,
                    library: library,
                    onSelectAlbum: { album in activeLibraryAlbum = album }
                )
            }
        case .songs, .favorites:
            FavoritesView(
                player: player,
                library: library,
                onOpenArtist: { track in openArtist(for: track) }
            )
        case .downloaded:
            DownloadedLibraryView(
                player: player,
                library: library,
                searchText: $searchText
            )
        case .playlist(let id):
            if let playlist = library.playlists.first(where: { $0.id == id }) {
                PlaylistDetailView(playlist: playlist, player: player, library: library)
            } else {
                OnlineBrowseView(player: player, library: library)
            }
        case .settings:
            SettingsView(player: player, library: library, preferences: preferences)
        }
    }

    // MARK: - Drag & Drop

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    guard let data = item as? Data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else {
                        return
                    }
                    Task { @MainActor in
                        await library.importURLs([url])
                    }
                }
            }
        }
        return accepted
    }
}

private struct SidebarSectionHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.secondary)
            .tracking(0.8)
            .padding(.horizontal, 10)
            .padding(.bottom, 2)
    }
}

private struct SidebarNavRow<Icon: View>: View {
    let title: String
    var subtitle: String? = nil
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let icon: () -> Icon

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon()
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.appleMusicRed : Color.primary)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, subtitle == nil ? 6 : 7)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.appleMusicRed.opacity(colorScheme == .dark ? 0.20 : 0.13)
                            : (isHovered ? SurTokens.Colors.surfaceHover(colorScheme) : Color.clear)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.98))
        .onHover { hovering in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .help(title)
    }
}
