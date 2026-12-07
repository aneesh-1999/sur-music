import SwiftUI
import AppKit

// MARK: - Shared Context Menu

struct TrackContextMenu: View {
    let track: Track
    let contextTracks: [Track]
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    var body: some View {
        Button {
            player.play(track: track, in: contextTracks)
        } label: {
            Label("Play", systemImage: "play.fill")
        }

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

        Divider()

        Button {
            library.toggleFavorite(trackID: track.id)
        } label: {
            Label(
                track.isFavorite ? "Undo Favorite" : "Favorite",
                systemImage: track.isFavorite ? "heart.slash" : "heart"
            )
        }

        Menu {
            ForEach(library.playlists) { playlist in
                Button(playlist.name) {
                    library.addTrack(track.id, toPlaylist: playlist.id)
                }
            }
            if !library.playlists.isEmpty {
                Divider()
            }
            Button("New Playlist with Song") {
                library.createPlaylist(name: track.title, initialTrackIDs: [track.id])
            }
        } label: {
            Label("Add to Playlist", systemImage: "plus.rectangle.on.folder")
        }

        Divider()

        if !track.isOnline {
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([track.url])
            } label: {
                Label("Show in Finder", systemImage: "folder")
            }
        }

        Button(role: .destructive) {
            library.removeTrack(id: track.id)
        } label: {
            Label("Remove from Library", systemImage: "trash")
        }
    }
}

// MARK: - Recently Added View

struct RecentlyAddedView: View {
    @Binding var searchText: String
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onSelectAlbum: (Album) -> Void

    @State private var filterFocusID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()

    private var filteredAlbums: [Album] {
        let base = library.recentlyAddedAlbums
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.title.localizedCaseInsensitiveContains(q)
            || $0.artist.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        Group {
            if library.tracks.isEmpty {
                EmptyLibraryView(library: library)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 14) {
                            Text("Recently Added")
                                .font(.largeTitle.bold())
                            Spacer()
                            LiquidSearchBar(
                                text: $searchText,
                                placeholder: "Filter library...",
                                fontSize: 13,
                                voiceRecognizer: voiceRecognizer,
                                focusRequestID: $filterFocusID
                            )
                            .frame(maxWidth: 280)

                            Button {
                                player.playAll(tracks: library.recentlyAddedTracks, shuffled: true)
                            } label: {
                                Label("Shuffle All", systemImage: "shuffle")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }

                        VoiceSearchStatusBanner(voiceRecognizer: voiceRecognizer)

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 170, maximum: 210), spacing: 20)],
                            spacing: 24
                        ) {
                            ForEach(filteredAlbums) { album in
                                AlbumCardView(album: album, player: player) {
                                    onSelectAlbum(album)
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .onDisappear { voiceRecognizer.stopListening() }
            }
        }
    }
}

// MARK: - Albums Grid & Detail

struct AlbumsGridView: View {
    @Binding var searchText: String
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onSelectAlbum: (Album) -> Void

    @State private var filterFocusID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()

    private var filteredAlbums: [Album] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return library.albums }
        return library.albums.filter {
            $0.title.localizedCaseInsensitiveContains(q)
            || $0.artist.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        Group {
            if library.albums.isEmpty {
                EmptyLibraryView(library: library)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 14) {
                            Text("Albums")
                                .font(.largeTitle.bold())
                            Spacer()
                            LiquidSearchBar(
                                text: $searchText,
                                placeholder: "Filter albums...",
                                fontSize: 13,
                                voiceRecognizer: voiceRecognizer,
                                focusRequestID: $filterFocusID
                            )
                            .frame(maxWidth: 280)
                        }

                        VoiceSearchStatusBanner(voiceRecognizer: voiceRecognizer)

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 170, maximum: 210), spacing: 20)],
                            spacing: 24
                        ) {
                            ForEach(filteredAlbums) { album in
                                AlbumCardView(album: album, player: player) {
                                    onSelectAlbum(album)
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .onDisappear { voiceRecognizer.stopListening() }
            }
        }
    }
}

struct AlbumCardView: View {
    let album: Album
    @Bindable var player: AudioPlayerEngine
    let onOpen: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Button(action: onOpen) {
                    ArtworkView(data: album.artworkData, artworkURL: album.artworkURL, cornerRadius: 12, shadowRadius: isHovered ? 10 : 4)
                        .aspectRatio(1, contentMode: .fit)
                }
                .buttonStyle(.plain)

                if isHovered {
                    Button {
                        player.playAll(tracks: album.tracks)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .liquidGlass(in: Circle(), interactive: true)
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isHovered = hovering
                }
            }

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(album.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

struct AlbumDetailView: View {
    let album: Album
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Button(action: onBack) {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                        Text("Back")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .liquidGlass(in: Capsule(), interactive: true)
                }
                .buttonStyle(.plain)

                HStack(alignment: .bottom, spacing: 24) {
                    ArtworkView(data: album.artworkData, artworkURL: album.artworkURL, cornerRadius: 14, shadowRadius: 12)
                        .frame(width: 210, height: 210)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(album.title)
                            .font(.system(size: 28, weight: .bold))
                        Text(album.artist)
                            .font(.title3)
                            .foregroundStyle(Color.appleMusicRed)
                        Text(album.formattedTotalDuration)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Spacer().frame(height: 8)

                        HStack(spacing: 12) {
                            Button {
                                player.playAll(tracks: album.tracks, shuffled: false)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 9)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                player.playAll(tracks: album.tracks, shuffled: true)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 9)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Divider()

                VStack(spacing: 2) {
                    ForEach(Array(album.tracks.enumerated()), id: \.element.id) { index, track in
                        TrackListRow(
                            index: index + 1,
                            track: track,
                            contextTracks: album.tracks,
                            player: player,
                            library: library
                        )
                    }
                }
                .padding(10)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(28)
        }
        .navigationTitle(album.title)
    }
}

// MARK: - Modern Artists Hub & Artist Detail

struct ArtistsSplitView: View {
    @Binding var searchText: String
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onSelectOnlineArtist: ((LastWaveOnlineService.OnlineArtist) -> Void)? = nil

    @State private var selectedLocalArtist: Artist?
    @State private var filterFocusID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()
    @State private var resolvedHistoryArtists: [LastWaveOnlineService.OnlineArtist] = []

    private var filteredLocalArtists: [Artist] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return library.artists }
        return library.artists.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    private var onlineArtists: [LastWaveOnlineService.OnlineArtist] {
        let base = library.cachedPersonalizedFeed?.topArtists ?? []
        var combined = base
        var seen = Set(base.map { $0.name.lowercased() })
        for artist in resolvedHistoryArtists where seen.insert(artist.name.lowercased()).inserted {
            combined.append(artist)
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return combined }
        return combined.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        Group {
            if let localArtist = selectedLocalArtist {
                LocalArtistDetailView(
                    artist: localArtist,
                    player: player,
                    library: library,
                    onBack: { selectedLocalArtist = nil }
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        // Modern Header + Search
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Artists")
                                    .font(.system(size: 32, weight: .bold, design: .rounded))
                                Text("Explore artists from your listening & library")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            LiquidSearchBar(
                                text: $searchText,
                                placeholder: "Filter artists...",
                                fontSize: 13,
                                voiceRecognizer: voiceRecognizer,
                                focusRequestID: $filterFocusID
                            )
                            .frame(maxWidth: 280)
                        }

                        VoiceSearchStatusBanner(voiceRecognizer: voiceRecognizer)

                        if onlineArtists.isEmpty && filteredLocalArtists.isEmpty {
                            if library.artists.isEmpty && library.recentlyPlayed.isEmpty {
                                EmptyLibraryView(library: library)
                                    .frame(minHeight: 360)
                            } else {
                                ContentUnavailableView(
                                    "No Matching Artists",
                                    systemImage: "music.mic",
                                    description: Text("Try another artist name.")
                                )
                                .frame(minHeight: 300)
                            }
                        } else {
                            // Artists You Listen To (Online / High-Res Portraits)
                            if !onlineArtists.isEmpty {
                                VStack(alignment: .leading, spacing: 14) {
                                    Text("Artists You Listen To")
                                        .font(.title2.bold())

                                    LazyVGrid(
                                        columns: [GridItem(.adaptive(minimum: 150, maximum: 185), spacing: 20)],
                                        spacing: 24
                                    ) {
                                        ForEach(onlineArtists) { artist in
                                            Button {
                                                onSelectOnlineArtist?(artist)
                                            } label: {
                                                VStack(spacing: 10) {
                                                    ArtworkView(data: nil, artworkURL: artist.artworkURL, cornerRadius: 70, shadowRadius: 10)
                                                        .frame(width: 136, height: 136)
                                                        .clipShape(Circle())
                                                        .overlay(
                                                            Circle()
                                                                .strokeBorder(
                                                                    LinearGradient(
                                                                        colors: [.white.opacity(0.45), .white.opacity(0.08)],
                                                                        startPoint: .topLeading,
                                                                        endPoint: .bottomTrailing
                                                                    ),
                                                                    lineWidth: 1.0
                                                                )
                                                        )

                                                    Text(artist.name)
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)

                                                    Text("Artist")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .padding(.vertical, 12)
                                                .padding(.horizontal, 10)
                                                .frame(maxWidth: .infinity)
                                                .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), interactive: true)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            // Library Artists (Saved & Local Files)
                            if !filteredLocalArtists.isEmpty {
                                VStack(alignment: .leading, spacing: 14) {
                                    Text("Library Artists")
                                        .font(.title2.bold())

                                    LazyVGrid(
                                        columns: [GridItem(.adaptive(minimum: 150, maximum: 185), spacing: 20)],
                                        spacing: 24
                                    ) {
                                        ForEach(filteredLocalArtists) { artist in
                                            let firstTrack = artist.tracks.first
                                            Button {
                                                if let track = firstTrack, track.isOnline {
                                                    Task {
                                                        if let match = (try? await LastWaveOnlineService.shared.searchArtists(query: artist.name, limit: 1))?.first {
                                                            onSelectOnlineArtist?(match)
                                                        } else {
                                                            selectedLocalArtist = artist
                                                        }
                                                    }
                                                } else {
                                                    selectedLocalArtist = artist
                                                }
                                            } label: {
                                                VStack(spacing: 10) {
                                                    ZStack {
                                                        if let track = firstTrack, (track.artworkData != nil || track.artworkURL != nil) {
                                                            ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 68, shadowRadius: 8)
                                                                .frame(width: 132, height: 132)
                                                                .clipShape(Circle())
                                                        } else {
                                                            Circle()
                                                                .fill(Color.appleMusicRed.opacity(0.18))
                                                                .frame(width: 132, height: 132)
                                                                .overlay {
                                                                    Text(String(artist.name.prefix(1)).uppercased())
                                                                        .font(.system(size: 42, weight: .bold, design: .rounded))
                                                                        .foregroundStyle(Color.appleMusicRed)
                                                                }
                                                        }
                                                    }
                                                    .overlay(
                                                        Circle()
                                                            .strokeBorder(.white.opacity(0.24), lineWidth: 1.0)
                                                    )

                                                    Text(artist.name)
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)

                                                    Text("\(artist.tracks.count) \(artist.tracks.count == 1 ? "song" : "songs")")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .padding(.vertical, 12)
                                                .padding(.horizontal, 10)
                                                .frame(maxWidth: .infinity)
                                                .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), interactive: true)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .task {
                    await loadArtistsFromHistoryIfNeeded()
                }
                .onDisappear { voiceRecognizer.stopListening() }
            }
        }
    }

    private func loadArtistsFromHistoryIfNeeded() async {
        guard resolvedHistoryArtists.isEmpty else { return }
        var names: [String] = []
        var seen = Set<String>()
        for track in library.recentlyPlayed {
            let name = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = name.lowercased()
            guard !name.isEmpty, key != "unknown artist", key != "sur music", seen.insert(key).inserted else { continue }
            names.append(name)
            if names.count >= 10 { break }
        }
        guard !names.isEmpty else { return }

        var fetched: [LastWaveOnlineService.OnlineArtist] = []
        await withTaskGroup(of: LastWaveOnlineService.OnlineArtist?.self) { group in
            for name in names {
                group.addTask {
                    (try? await LastWaveOnlineService.shared.searchArtists(query: name, limit: 1))?.first
                }
            }
            for await artist in group {
                if let artist { fetched.append(artist) }
            }
        }
        resolvedHistoryArtists = fetched
    }
}

private struct LocalArtistDetailView: View {
    let artist: Artist
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onBack: () -> Void

    private var heroTrack: Track? { artist.tracks.first }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let heroTrack {
                    ArtworkView(data: heroTrack.artworkData, artworkURL: heroTrack.artworkURL, cornerRadius: 0)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 90)
                        .saturation(1.6)
                        .opacity(0.20)
                        .clipped()
                        .allowsHitTesting(false)
                        .drawingGroup()
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        // Big Full-Bleed Artist Hero strictly bounded to geo.size.width
                        ZStack(alignment: .bottomLeading) {
                            ArtworkView(data: heroTrack?.artworkData, artworkURL: heroTrack?.artworkURL, cornerRadius: 0)
                                .frame(width: geo.size.width, height: 360)
                                .clipped()
                                .overlay(
                                    LinearGradient(
                                        stops: [
                                            .init(color: .black.opacity(0.22), location: 0.0),
                                            .init(color: .black.opacity(0.45), location: 0.5),
                                            .init(color: .black.opacity(0.90), location: 1.0)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .allowsHitTesting(false)

                            VStack(alignment: .leading, spacing: 0) {
                                Button(action: onBack) {
                                    HStack(spacing: 5) {
                                        Image(systemName: "chevron.left")
                                            .font(.system(size: 11, weight: .bold))
                                        Text("Back")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                                }
                                .buttonStyle(.plain)
                                .padding(.leading, 44)

                            Spacer()

                            HStack(alignment: .bottom, spacing: 22) {
                                ArtworkView(data: heroTrack?.artworkData, artworkURL: heroTrack?.artworkURL, cornerRadius: 68, shadowRadius: 20)
                                    .frame(width: 136, height: 136)
                                    .clipShape(Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.45), lineWidth: 1.5))

                                VStack(alignment: .leading, spacing: 8) {
                                    Text("LIBRARY ARTIST")
                                        .font(.system(size: 10, weight: .heavy))
                                        .tracking(1.1)
                                        .foregroundStyle(.white.opacity(0.88))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .liquidGlass(in: Capsule())

                                    Text(artist.name)
                                        .font(.system(size: 42, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    Text("\(artist.albums.count) \(artist.albums.count == 1 ? "album" : "albums") · \(artist.tracks.count) \(artist.tracks.count == 1 ? "song" : "songs")")
                                        .font(.subheadline)
                                        .foregroundStyle(.white.opacity(0.78))

                                    HStack(spacing: 12) {
                                        Button {
                                            player.playAll(tracks: artist.tracks, shuffled: false)
                                        } label: {
                                            Label("Play", systemImage: "play.fill")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 22)
                                                .padding(.vertical, 9)
                                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            player.playAll(tracks: artist.tracks, shuffled: true)
                                        } label: {
                                            Label("Shuffle", systemImage: "shuffle")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 18)
                                                .padding(.vertical, 9)
                                                .liquidGlass(in: Capsule(), interactive: true)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.top, 4)
                                }
                            }
                        }
                        .padding(24)
                        .frame(width: geo.size.width, height: 360, alignment: .bottomLeading)
                    }
                    .frame(width: geo.size.width, height: 360)
                    .clipped()

                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(artist.albums) { album in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 14) {
                                    ArtworkView(data: album.artworkData, artworkURL: album.artworkURL, cornerRadius: 10)
                                        .frame(width: 68, height: 68)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(album.title)
                                            .font(.title3.bold())
                                        Text(album.formattedTotalDuration)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        player.playAll(tracks: album.tracks)
                                    } label: {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 36, height: 36)
                                            .background(Color.appleMusicRed.gradient, in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                }

                                ForEach(Array(album.tracks.enumerated()), id: \.element.id) { index, track in
                                    TrackListRow(
                                        index: index + 1,
                                        track: track,
                                        contextTracks: album.tracks,
                                        player: player,
                                        library: library
                                    )
                                }
                            }
                            .padding(16)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 28)
                    .frame(width: geo.size.width, alignment: .leading)
                }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }
}

// MARK: - Songs Table View

struct SongsTableView: View {
    let title: String
    let tracks: [Track]
    @Binding var searchText: String
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var selection = Set<Track.ID>()
    @State private var sortOrder = [KeyPathComparator(\Track.title)]
    @State private var filterFocusID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()

    private var sortedTracks: [Track] {
        tracks.sorted(using: sortOrder)
    }

    var body: some View {
        Group {
            if tracks.isEmpty && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                EmptyLibraryView(library: library)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Text(title)
                                .font(.largeTitle.bold())
                            Spacer()

                            LiquidSearchBar(
                                text: $searchText,
                                placeholder: "Filter \(title.lowercased())...",
                                fontSize: 13,
                                voiceRecognizer: voiceRecognizer,
                                focusRequestID: $filterFocusID
                            )
                            .frame(maxWidth: 260)

                            Text("\(tracks.count) \(tracks.count == 1 ? "song" : "songs")")
                                .foregroundStyle(.secondary)
                            Button {
                                player.playAll(tracks: sortedTracks, shuffled: false)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 8)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(sortedTracks.isEmpty)

                            Button {
                                player.playAll(tracks: sortedTracks, shuffled: true)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(sortedTracks.isEmpty)
                        }

                        VoiceSearchStatusBanner(voiceRecognizer: voiceRecognizer)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)

                    Table(sortedTracks, selection: $selection, sortOrder: $sortOrder) {
                        TableColumn("Title", value: \.title) { track in
                            HStack(spacing: 10) {
                                ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 4)
                                    .frame(width: 30, height: 30)
                                Text(track.title)
                                    .fontWeight(player.currentTrack?.id == track.id ? .bold : .regular)
                                    .foregroundStyle(player.currentTrack?.id == track.id ? Color.appleMusicRed : .primary)
                                    .lineLimit(1)
                            }
                        }
                        .width(min: 180, ideal: 260)

                        TableColumn("Artist", value: \.artist) { track in
                            Text(track.artist)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .width(min: 120, ideal: 180)

                        TableColumn("Album", value: \.album) { track in
                            Text(track.album)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .width(min: 120, ideal: 180)

                        TableColumn("Time", value: \.duration) { track in
                            Text(track.formattedDuration)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .width(64)

                        TableColumn("") { track in
                            Button {
                                library.toggleFavorite(trackID: track.id)
                            } label: {
                                Image(systemName: track.isFavorite ? "heart.fill" : "heart")
                                    .foregroundStyle(track.isFavorite ? Color.appleMusicRed : .secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .width(34)
                    }
                    .contextMenu(forSelectionType: Track.ID.self) { ids in
                        if let id = ids.first, let track = sortedTracks.first(where: { $0.id == id }) {
                            TrackContextMenu(track: track, contextTracks: sortedTracks, player: player, library: library)
                        }
                    } primaryAction: { ids in
                        if let id = ids.first, let track = sortedTracks.first(where: { $0.id == id }) {
                            player.play(track: track, in: sortedTracks)
                        }
                    }
                }
                .onDisappear { voiceRecognizer.stopListening() }
            }
        }
    }
}

// MARK: - Playlist Detail View

struct PlaylistDetailView: View {
    let playlist: Playlist
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var isHoveringArtwork = false
    @State private var isEditingDetails = false
    @State private var editName = ""
    @State private var editDescription = ""

    private var playlistTracks: [Track] {
        library.tracks(in: playlist)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ZStack(alignment: .leading) {
                    if let lead = playlistTracks.first {
                        ArtworkView(data: playlist.customArtworkData ?? lead.artworkData, artworkURL: lead.artworkURL, cornerRadius: 0)
                            .frame(height: 224)
                            .blur(radius: 54)
                            .saturation(1.55)
                            .scaleEffect(1.18)
                            .overlay(
                                LinearGradient(
                                    colors: [.black.opacity(0.30), .black.opacity(0.78)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    } else {
                        LinearGradient(
                            colors: [Color.appleMusicRed.opacity(0.42), Color.black.opacity(0.78)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(height: 224)
                    }

                    HStack(alignment: .center, spacing: 24) {
                        Button {
                            library.promptAndUploadPlaylistArtwork(playlistID: playlist.id)
                        } label: {
                            ZStack {
                                PlaylistArtworkView(
                                    tracks: playlistTracks,
                                    customArtworkData: playlist.customArtworkData,
                                    cornerRadius: 18
                                )
                                .frame(width: 164, height: 164)
                                .shadow(color: .black.opacity(0.28), radius: 14, y: 6)

                                if isHoveringArtwork {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(.black.opacity(0.45))
                                        .frame(width: 164, height: 164)

                                    VStack(spacing: 6) {
                                        Image(systemName: "camera.fill")
                                            .font(.system(size: 22, weight: .semibold))
                                        Text(playlist.customArtworkData == nil ? "Upload Photo" : "Change Photo")
                                            .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule())
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            withAnimation(.easeOut(duration: 0.14)) {
                                isHoveringArtwork = hovering
                            }
                        }
                        .help("Upload custom cover photo")

                        VStack(alignment: .leading, spacing: 7) {
                            Text("PLAYLIST")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(.white.opacity(0.78))
                                .tracking(1.1)
                            Text(playlist.name)
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if !playlist.details.isEmpty {
                                Text(playlist.details)
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.76))
                                    .lineLimit(2)
                            }
                            Text("\(playlistTracks.count) \(playlistTracks.count == 1 ? "song" : "songs")")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.76))

                            HStack(spacing: 10) {
                                Button {
                                    player.playAll(tracks: playlistTracks, shuffled: false)
                                } label: {
                                    Label("Play", systemImage: "play.fill")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 8)
                                        .background(Color.appleMusicRed.gradient, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .disabled(playlistTracks.isEmpty)

                                Button {
                                    player.playAll(tracks: playlistTracks, shuffled: true)
                                } label: {
                                    Label("Shuffle", systemImage: "shuffle")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 8)
                                        .liquidGlass(in: Capsule(), interactive: true)
                                }
                                .buttonStyle(.plain)
                                .disabled(playlistTracks.isEmpty)

                                Button {
                                    library.promptAndUploadPlaylistArtwork(playlistID: playlist.id)
                                } label: {
                                    Label("Edit Photo", systemImage: "photo.badge.plus")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 15)
                                        .padding(.vertical, 8)
                                        .liquidGlass(in: Capsule(), interactive: true)
                                }
                                .buttonStyle(.plain)

                                if playlist.customArtworkData != nil {
                                    Button {
                                        library.clearPlaylistArtwork(playlistID: playlist.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .frame(width: 34, height: 34)
                                            .liquidGlass(in: Circle(), interactive: true)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Remove Custom Photo")
                                }

                                Button {
                                    editName = playlist.name
                                    editDescription = playlist.details
                                    isEditingDetails = true
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 34, height: 34)
                                        .liquidGlass(in: Circle(), interactive: true)
                                }
                                .buttonStyle(.plain)
                                .help("Edit Playlist Details")
                            }
                            .padding(.top, 4)
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(24)
                }
                .frame(height: 224)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(.white.opacity(0.22), lineWidth: 0.9)
                )
                .shadow(color: .black.opacity(0.22), radius: 18, y: 8)

                if playlistTracks.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundStyle(Color.appleMusicRed.opacity(0.85))
                        Text("Playlist is Empty")
                            .font(.title3.bold())
                        Text("Right-click any song in your library and choose Add to Playlist, or import a public playlist.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    }
                    .frame(maxWidth: .infinity, minHeight: 240)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(playlistTracks.enumerated()), id: \.element.id) { index, track in
                            TrackListRow(
                                index: index + 1,
                                track: track,
                                contextTracks: playlistTracks,
                                player: player,
                                library: library,
                                onRemoveFromPlaylist: {
                                    library.removeTrack(at: IndexSet(integer: index), fromPlaylist: playlist.id)
                                }
                            )
                        }
                    }
                    .padding(14)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .padding(.bottom, 110)
        }
        .sheet(isPresented: $isEditingDetails) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Edit Playlist")
                    .font(.title3.bold())

                TextField("Playlist Name", text: $editName)
                    .textFieldStyle(.roundedBorder)

                TextField("Description (optional)", text: $editDescription)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Spacer()
                    Button("Cancel") {
                        isEditingDetails = false
                    }
                    Button("Save") {
                        library.updatePlaylistDetails(id: playlist.id, name: editName, details: editDescription)
                        isEditingDetails = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.appleMusicRed)
                    .disabled(editName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(24)
            .frame(width: 360)
        }
    }
}

// MARK: - Track Row & Empty State

struct TrackListRow: View {
    let index: Int
    let track: Track
    let contextTracks: [Track]
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onRemoveFromPlaylist: (() -> Void)? = nil

    @State private var isHovered = false

    private var isCurrent: Bool {
        player.currentTrack?.id == track.id
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                if isHovered {
                    Button {
                        if isCurrent {
                            player.togglePlayPause()
                        } else {
                            player.play(track: track, in: contextTracks)
                        }
                    } label: {
                        Image(systemName: (isCurrent && player.isPlaying) ? "pause.fill" : "play.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.appleMusicRed)
                    }
                    .buttonStyle(.plain)
                } else if isCurrent {
                    Image(systemName: player.isPlaying ? "waveform" : "speaker.wave.2.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.appleMusicRed)
                } else {
                    Text("\(index)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 26, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                library.toggleFavorite(trackID: track.id)
            } label: {
                Image(systemName: track.isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 12))
                    .foregroundStyle(track.isFavorite ? Color.appleMusicRed : .secondary.opacity(isHovered ? 0.8 : 0.3))
            }
            .buttonStyle(.plain)

            Text(track.formattedDuration)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture(count: 2) {
            player.play(track: track, in: contextTracks)
        }
        .contextMenu {
            TrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
            if let onRemoveFromPlaylist {
                Divider()
                Button(role: .destructive) {
                    onRemoveFromPlaylist()
                } label: {
                    Label("Remove from Playlist", systemImage: "minus.circle")
                }
            }
        }
    }
}

struct EmptyLibraryView: View {
    @Bindable var library: MusicLibraryStore

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "music.note.house.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.appleMusicRed.gradient)

            Text("Your Music Library is Empty")
                .font(.title2.bold())

            Text("Add a folder of MP3, M4A, FLAC, WAV, or AIFF files, or drag and drop audio files anywhere into this window.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            HStack(spacing: 12) {
                Button {
                    library.promptAndImportFolder()
                } label: {
                    Label("Add Music Folder...", systemImage: "folder.badge.plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.appleMusicRed.gradient, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    library.promptAndImportFiles()
                } label: {
                    Label("Add Audio Files...", systemImage: "doc.badge.plus")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .liquidGlass(in: Capsule(), interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

// MARK: - Listening History View (Recently Played Songs)

struct ListeningHistoryView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var query = ""
    @State private var filterFocusID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()
    @State private var showClearAlert = false

    private var filteredTracks: [Track] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return library.recentlyPlayed }
        return library.recentlyPlayed.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
            || $0.artist.localizedCaseInsensitiveContains(trimmed)
            || $0.album.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("History")
                            .font(.largeTitle.bold())
                        Text("\(library.recentlyPlayed.count) recently played \(library.recentlyPlayed.count == 1 ? "song" : "songs")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if !library.recentlyPlayed.isEmpty {
                        LiquidSearchBar(
                            text: $query,
                            placeholder: "Filter history...",
                            fontSize: 13,
                            voiceRecognizer: voiceRecognizer,
                            focusRequestID: $filterFocusID
                        )
                        .frame(maxWidth: 260)

                        Button {
                            player.playAll(tracks: filteredTracks, shuffled: false)
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(filteredTracks.isEmpty)

                        Button {
                            player.playAll(tracks: filteredTracks, shuffled: true)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .liquidGlass(in: Capsule(), interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(filteredTracks.isEmpty)

                        Button {
                            showClearAlert = true
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 34, height: 34)
                                .liquidGlass(in: Circle(), interactive: true)
                        }
                        .buttonStyle(.plain)
                        .help("Clear Listening History")
                    }
                }

                VoiceSearchStatusBanner(voiceRecognizer: voiceRecognizer)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)

            if library.recentlyPlayed.isEmpty {
                ContentUnavailableView(
                    "No Listening History Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Songs you play from Home, Search, or your Library will appear here.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredTracks.isEmpty {
                ContentUnavailableView(
                    "No Matching Songs",
                    systemImage: "magnifyingglass",
                    description: Text("Try another search term in your listening history.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { index, track in
                            HistoryTrackRow(
                                index: index + 1,
                                track: track,
                                contextTracks: filteredTracks,
                                player: player,
                                library: library
                            )
                        }
                    }
                    .padding(14)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 110)
                }
            }
        }
        .onDisappear { voiceRecognizer.stopListening() }
        .alert("Clear Listening History?", isPresented: $showClearAlert) {
            Button("Clear", role: .destructive) {
                library.clearRecentlyPlayed()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes your recently played songs list.")
        }
    }
}

private struct HistoryTrackRow: View {
    let index: Int
    let track: Track
    let contextTracks: [Track]
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var isHovered = false

    private var isCurrent: Bool {
        if let vid = track.videoId, let cVid = player.currentTrack?.videoId {
            return vid == cVid
        }
        return player.currentTrack?.id == track.id
    }

    private var playedTimeText: String {
        guard let date = track.lastPlayedAt else { return "Recently" }
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 { return "Just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(index)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .trailing)

            Button {
                if isCurrent {
                    player.togglePlayPause()
                } else {
                    player.play(track: track, in: contextTracks)
                }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 7)
                            .frame(width: 44, height: 44)

                        if isHovered || isCurrent {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(.black.opacity(0.45))
                                .frame(width: 44, height: 44)
                            Image(systemName: (isCurrent && player.isPlaying) ? "pause.fill" : "play.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 13, weight: isCurrent ? .bold : .semibold))
                            .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                            .lineLimit(1)
                        Text("\(track.artist)\(track.album.isEmpty || track.album == "Sur Music" ? "" : " · \(track.album)")")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(playedTimeText)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 68, alignment: .trailing)

            if track.duration > 0 {
                Text(track.formattedDuration)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .onHover { isHovered = $0 }
        .contextMenu {
            if track.isOnline {
                OnlineTrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
            } else {
                TrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
            }
            Divider()
            Button(role: .destructive) {
                library.removeFromHistory(track: track)
            } label: {
                Label("Remove from History", systemImage: "clock.badge.xmark")
            }
        }
    }
}
