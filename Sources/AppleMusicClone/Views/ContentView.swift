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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            HStack(spacing: 0) {
                modernSidebar
                    .frame(width: preferences.isSidebarCollapsed ? 64 : 236)
                    .zIndex(10)

                Divider().opacity(0.35)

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

                    ZStack(alignment: .bottom) {
                        mainContentArea
                            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()

                        NowPlayingBar(
                            player: player,
                            library: library,
                            showLyrics: $showLyrics,
                            showExpandedPlayer: $showExpandedPlayer,
                            expandedPlayerMode: $expandedPlayerMode,
                            onOpenArtist: { track in openArtist(for: track) }
                        )
                        .zIndex(100)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)

                if showLyrics && !showExpandedPlayer {
                    Divider().opacity(0.35)
                    LyricsSidePanel(player: player, preferences: preferences)
                        .frame(width: 340)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }

            // Single fixed titlebar strip: sidebar toggle beside traffic lights + optional back button
            if !showExpandedPlayer {
                HStack(spacing: 6) {
                    Button {
                        withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                            preferences.isSidebarCollapsed.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 28, height: 28)
                            .surGlass(in: Circle(), interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                    .help(preferences.isSidebarCollapsed ? "Expand Sidebar (⌘\\)" : "Collapse Sidebar (⌘\\)")

                    if activeOnlineArtist != nil || activeLibraryAlbum != nil {
                        Button {
                            activeOnlineArtist = nil
                            activeLibraryAlbum = nil
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.primary)
                                .frame(width: 28, height: 28)
                                .surGlass(in: Circle(), interactive: true)
                                .contentShape(Circle())
                        }
                        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                        .help("Back")
                    }
                }
                .padding(.leading, 78)
                .padding(.top, 9)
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
                playbackErrorMessage = message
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
            // Hidden button for ⌘\ keyboard shortcut to toggle sidebar
            Button("") {
                withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                    preferences.isSidebarCollapsed.toggle()
                }
            }
            .keyboardShortcut("\\", modifiers: [.command])
            .opacity(0)
            .allowsHitTesting(false)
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
                    Color.clear.frame(height: 32)
                }
                .safeAreaInset(edge: .bottom) {
                    Color.clear.frame(height: 102)
                }
                .background {
                    SurAmbientPaletteBackground(palette: ambientPalette)
                }
                .task(id: player.currentTrack?.id) {
                    ambientPalette = await SurArtworkPaletteCache.shared.palette(for: player.currentTrack)
                }
        }
    }

    // MARK: - Modern Liquid Glass Sidebar

    private var modernSidebar: some View {
        let collapsed = preferences.isSidebarCollapsed
        return VStack(spacing: 0) {
            // Brand Header (below traffic lights + fixed toggle)
            HStack(spacing: 8) {
                if collapsed {
                    SurMusicLogoMark(size: 28)
                        .frame(maxWidth: .infinity)
                } else {
                    SurMusicBrandLockup(iconSize: 28, fontSize: 16)
                    Spacer(minLength: 4)
                }
            }
            .padding(.horizontal, collapsed ? 8 : 14)
            .padding(.top, 44)
            .padding(.bottom, 10)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Discover
                    VStack(alignment: .leading, spacing: 4) {
                        if !collapsed {
                            SidebarSectionHeader(title: "Discover")
                        }
                        SidebarTabButton(
                            title: "Home",
                            systemImage: "house.fill",
                            isSelected: !showExpandedPlayer && selection == .onlineBrowse,
                            isCollapsed: collapsed
                        ) { selectTab(.onlineBrowse) }

                        SidebarTabButton(
                            title: "Radio",
                            systemImage: "dot.radiowaves.left.and.right",
                            isSelected: !showExpandedPlayer && selection == .onlineRadio,
                            isCollapsed: collapsed
                        ) { selectTab(.onlineRadio) }

                        SidebarTabButton(
                            title: "Search",
                            systemImage: "magnifyingglass",
                            isSelected: !showExpandedPlayer && selection == .onlineSearch,
                            isCollapsed: collapsed
                        ) { selectTab(.onlineSearch) }
                    }

                    // Library
                    if collapsed {
                        Divider().opacity(0.25).padding(.horizontal, 10)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !collapsed {
                            SidebarSectionHeader(title: "Library")
                        }
                        SidebarTabButton(
                            title: "Recently Added",
                            systemImage: "clock.fill",
                            isSelected: !showExpandedPlayer && selection == .recentlyAdded,
                            isCollapsed: collapsed
                        ) { selectTab(.recentlyAdded) }

                        SidebarTabButton(
                            title: "History",
                            systemImage: "clock.arrow.circlepath",
                            isSelected: !showExpandedPlayer && selection == .history,
                            isCollapsed: collapsed
                        ) { selectTab(.history) }

                        SidebarTabButton(
                            title: "Statistics",
                            systemImage: "chart.bar.fill",
                            isSelected: !showExpandedPlayer && selection == .stats,
                            isCollapsed: collapsed
                        ) { selectTab(.stats) }

                        SidebarTabButton(
                            title: "Artists",
                            systemImage: "music.mic",
                            isSelected: !showExpandedPlayer && selection == .artists,
                            isCollapsed: collapsed
                        ) { selectTab(.artists) }

                        SidebarTabButton(
                            title: "Albums",
                            systemImage: "square.stack.fill",
                            isSelected: !showExpandedPlayer && selection == .albums,
                            isCollapsed: collapsed
                        ) { selectTab(.albums) }

                        SidebarTabButton(
                            title: "Favorites",
                            systemImage: "heart.fill",
                            isSelected: !showExpandedPlayer && selection == .favorites,
                            isCollapsed: collapsed
                        ) { selectTab(.favorites) }

                        SidebarTabButton(
                            title: "Downloaded",
                            systemImage: "arrow.down.circle.fill",
                            isSelected: !showExpandedPlayer && selection == .downloaded,
                            isCollapsed: collapsed
                        ) { selectTab(.downloaded) }
                    }

                    // Playlists
                    if collapsed {
                        Divider().opacity(0.25).padding(.horizontal, 10)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !collapsed {
                            HStack(spacing: 8) {
                                SidebarSectionHeader(title: "Playlists")
                                Spacer()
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
                        }

                        if library.playlists.isEmpty {
                            Button {
                                newPlaylistName = ""
                                isCreatingPlaylist = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "plus.circle")
                                        .foregroundStyle(Color.appleMusicRed)
                                    if !collapsed {
                                        Text("Create Playlist")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
                                .padding(.horizontal, collapsed ? 4 : 10)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            .help("Create Playlist")
                        } else {
                            ForEach(library.playlists) { playlist in
                                let isSelected = !showExpandedPlayer && selection == .playlist(playlist.id)
                                Button {
                                    selectTab(.playlist(playlist.id))
                                } label: {
                                    HStack(spacing: 10) {
                                        if let customData = playlist.customArtworkData {
                                            ArtworkView(data: customData, cornerRadius: 7)
                                                .frame(width: 26, height: 26)
                                        } else {
                                            Image(systemName: "music.note.list")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(isSelected ? .white : Color.appleMusicRed)
                                                .frame(width: 26, height: 26)
                                                .background {
                                                    if isSelected {
                                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                            .fill(Color.appleMusicRed.gradient)
                                                    } else {
                                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                            .fill(.clear)
                                                            .liquidGlass(in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                                    }
                                                }
                                        }

                                        if !collapsed {
                                            Text(playlist.name)
                                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
                                    .padding(.horizontal, collapsed ? 4 : 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSelected ? Color.primary.opacity(0.10) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(playlist.name)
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
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            Divider().opacity(0.35)

            // Bottom Pinned Profile & Settings Row (above bottom NowPlayingBar clearance)
            VStack(spacing: 6) {
                if collapsed {
                    Button {
                        withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                            preferences.isSidebarCollapsed = false
                        }
                    } label: {
                        Image(systemName: "arrow.right.to.line")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 32, height: 28)
                            .background(SurTokens.Colors.surfaceSubtle(.dark), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(SurPressScaleButtonStyle())
                    .help("Expand Sidebar (⌘\\)")
                }

                Button {
                    selectTab(.settings)
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(Color.appleMusicRed.gradient)
                                .frame(width: 28, height: 28)
                            Text(String((preferences.userDisplayName.isEmpty ? "S" : preferences.userDisplayName).prefix(1)).uppercased())
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        if !collapsed {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(preferences.userDisplayName.isEmpty ? "Sur Music" : preferences.userDisplayName)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text("Account & Settings")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(!showExpandedPlayer && selection == .settings ? Color.appleMusicRed : .secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
                    .padding(.horizontal, collapsed ? 4 : 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: SurTokens.Radius.md, style: .continuous)
                            .fill(!showExpandedPlayer && selection == .settings ? SurTokens.Colors.surfaceElevated(.dark) : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(SurPressScaleButtonStyle())
                .help("Open Account & Settings")
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .background {
            switch preferences.surfaceStyle {
            case .plainBlack:
                Color.black
            case .midnightGlass:
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.05, blue: 0.11),
                        Color.black.opacity(0.96)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            default:
                Rectangle().fill(.ultraThinMaterial)
            }
        }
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

struct SidebarTabButton: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    var isCollapsed: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: isCollapsed ? 0 : 11) {
                ZStack {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.appleMusicRed, Color.appleMusicRed.opacity(0.75)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(.white.opacity(0.45), lineWidth: 0.8)
                            )
                            .shadow(color: Color.appleMusicRed.opacity(0.42), radius: 7, y: 3)
                    } else {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.appleMusicRed.opacity(isHovered ? 0.16 : 0.08))
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 9, style: .continuous), interactive: isHovered)
                    }

                    Image(systemName: systemImage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(isSelected ? .white : Color.appleMusicRed)
                }
                .frame(width: 28, height: 28)
                .scaleEffect(isHovered ? 1.07 : 1.0)

                if !isCollapsed {
                    Text(title)
                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)

                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: isCollapsed ? .center : .leading)
            .padding(.horizontal, isCollapsed ? 4 : 8)
            .padding(.vertical, 5)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .liquidGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(title)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                isHovered = hovering
            }
        }
    }
}
