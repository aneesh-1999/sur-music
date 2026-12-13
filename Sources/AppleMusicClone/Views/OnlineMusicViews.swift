import SwiftUI
import AppKit

// MARK: - Apple Music Home View

struct OnlineBrowseView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var isActiveTab: Bool = true
    var onSelectArtist: ((LastWaveOnlineService.OnlineArtist) -> Void)? = nil
    var onOpenHistory: (() -> Void)? = nil

    @State private var sections: LastWaveOnlineService.HomeSections?
    @State private var personalizedFeed: LastWaveOnlineService.PersonalizedHomeFeed?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var loadingStation: String?
    @State private var loadingMixID: String?

    // Inline Home Search + Voice Mic
    @State private var homeQuery = ""
    @State private var homeSearchFocusID: Int = 0
    @State private var searchArtists: [LastWaveOnlineService.OnlineArtist] = []
    @State private var searchSongs: [Track] = []
    @State private var isSearchingHome = false
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var activeHomeSearchTask: Task<Void, Never>?
    @State private var homeSearchRequestID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()
    @State private var selectedMood: String = "All"
    @State private var moodTracks: [Track] = []
    @State private var isLoadingMood = false
    @State private var ambientPalette: SurArtworkPalette = .fallback

    private let homeMoods: [String] = ["All", "Energize", "Relax", "Workout", "Focus", "Feel Good", "Party", "Commute"]

    private let moodStations: [(title: String, subtitle: String, query: String, colors: [Color])] = [
        ("Sur Music 1", "Live Hits & Trending", "top hits 2026", [Color(red: 0.98, green: 0.14, blue: 0.24), Color(red: 0.65, green: 0.05, blue: 0.28)]),
        ("Chill Mix", "Relaxing & Aesthetic", "chill aesthetic indie", [Color(red: 0.16, green: 0.56, blue: 0.92), Color(red: 0.11, green: 0.24, blue: 0.56)]),
        ("Lo-Fi Focus", "Beats to Study & Code", "lofi hip hop beats", [Color(red: 0.52, green: 0.34, blue: 0.88), Color(red: 0.25, green: 0.14, blue: 0.52)]),
        ("Workout", "High Energy & Bass", "workout gym hype music", [Color(red: 0.96, green: 0.42, blue: 0.14), Color(red: 0.72, green: 0.14, blue: 0.10)]),
        ("Late Night", "R&B & Soul", "late night rnb soul", [Color(red: 0.18, green: 0.20, blue: 0.32), Color(red: 0.06, green: 0.07, blue: 0.12)])
    ]

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let base: String
        switch hour {
        case 5..<12: base = "Good Morning"
        case 12..<17: base = "Good Afternoon"
        default: base = "Good Evening"
        }
        let name = AppPreferences.shared.userDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? base : "\(base), \(name)"
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                // Modern Liquid Glass Home Header + Inline Search & Voice Mic
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(greeting.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.appleMusicRed)
                            .tracking(1.0)
                        Text("Home")
                            .font(SurTokens.TypeScale.pageTitle)
                    }

                    Spacer(minLength: 16)

                    // Inline Liquid Glass Search + Microphone Pill
                    LiquidSearchBar(
                        text: $homeQuery,
                        placeholder: "Search songs, artists, albums",
                        fontSize: 13,
                        voiceRecognizer: voiceRecognizer,
                        isSearching: isSearchingHome,
                        focusRequestID: $homeSearchFocusID,
                        onSubmit: {
                            searchDebounceTask?.cancel()
                            activeHomeSearchTask?.cancel()
                            activeHomeSearchTask = Task { await performHomeSearch(recordHistory: true) }
                        },
                        onClear: {
                            searchDebounceTask?.cancel()
                            activeHomeSearchTask?.cancel()
                            homeSearchRequestID &+= 1
                            homeQuery = ""
                            searchArtists = []
                            searchSongs = []
                            isSearchingHome = false
                        }
                    )
                    .frame(maxWidth: 360)
                    .onChange(of: homeQuery) { _, newValue in
                        searchDebounceTask?.cancel()
                        activeHomeSearchTask?.cancel()
                        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty {
                            homeSearchRequestID &+= 1
                            searchArtists = []
                            searchSongs = []
                            isSearchingHome = false
                            return
                        }
                        isSearchingHome = true
                        searchDebounceTask = Task {
                            try? await Task.sleep(nanoseconds: 280_000_000)
                            guard !Task.isCancelled else { return }
                            activeHomeSearchTask = Task {
                                await performHomeSearch(recordHistory: false)
                            }
                        }
                    }

                    Button {
                        Task { await loadHome() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 34, height: 34)
                            .liquidGlass(in: Circle(), interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                    .help("Refresh Home")
                }

                VoiceSearchStatusBanner(
                    voiceRecognizer: voiceRecognizer,
                    onUseSystemDictation: {
                        homeSearchFocusID &+= 1
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil)
                        }
                    }
                )

                if homeQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    moodChipsBar()
                }

                // Inline Search Results when typing or speaking in Home
                if !homeQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if isSearchingHome && searchSongs.isEmpty && searchArtists.isEmpty {
                        HStack(spacing: 12) {
                            MusicWaveformBars(barCount: 4, width: 3, maxHeight: 16)
                            Text("Searching \"\(homeQuery)\"...")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 200)
                    } else {
                        VStack(alignment: .leading, spacing: 22) {
                            if !searchArtists.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Artists")
                                        .font(.title3.bold())
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 16) {
                                            ForEach(searchArtists.prefix(8)) { artist in
                                                ArtistCircleCard(artist: artist) {
                                                    onSelectArtist?(artist)
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            if !searchSongs.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Songs")
                                        .font(.title3.bold())
                                    SurSurfaceCard(cornerRadius: SurTokens.Radius.card, padding: 10) {
                                        LazyVStack(spacing: 2) {
                                            ForEach(searchSongs.prefix(20)) { track in
                                                OnlineTrackRow(
                                                    track: track,
                                                    contextTracks: searchSongs,
                                                    player: player,
                                                    library: library
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else if isLoading && sections == nil {
                    HomeSkeletonView()
                } else if let errorMessage, sections == nil {
                    SurEmptyState(
                        icon: "wifi.exclamationmark",
                        title: "Unable to Connect",
                        message: errorMessage,
                        actionTitle: "Try Again"
                    ) {
                        Task { await loadHome() }
                    }
                    .frame(minHeight: 320)
                } else if let activeSections = sections ?? library.cachedHomeSections {
                    let sections = activeSections
                    let feed = personalizedFeed ?? library.cachedPersonalizedFeed
                    let isPersonalized = feed?.isPersonalized == true
                    let quickPicksTracks = (feed?.quickPicks.isEmpty == false ? feed!.quickPicks : sections.trending)
                    let topPicksTracks = (feed?.topPicksForYou.isEmpty == false ? feed!.topPicksForYou : sections.topPicks)
                    let becauseTracks = (feed?.becauseYouListened.isEmpty == false ? feed!.becauseYouListened : library.cachedPersonalizedTracks)
                    let heroTrack = topPicksTracks.first ?? quickPicksTracks.first ?? sections.topPicks.first

                    // 0. Selected Mood Picks (when a Mood chip is active)
                    moodResultsSection()

                    // 0b. Compact Listening Stats Pill Strip
                    homeStatsStrip()

                    // 1. Premium Liquid Glass Hero Spotlight
                    if let hero = heroTrack {
                        let heroContext = topPicksTracks.isEmpty ? sections.topPicks : topPicksTracks
                        let isHeroSaved = hero.videoId != nil && library.tracks.contains { $0.videoId == hero.videoId }
                        ZStack(alignment: .leading) {
                            ArtworkView(data: hero.artworkData, artworkURL: hero.artworkURL, cornerRadius: 0)
                                .frame(height: 232)
                                .blur(radius: 50)
                                .saturation(1.75)
                                .scaleEffect(1.18)
                                .overlay(
                                    LinearGradient(
                                        colors: [.black.opacity(0.28), .black.opacity(0.58), .black.opacity(0.84)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    RadialGradient(
                                        colors: [Color.appleMusicRed.opacity(0.26), .clear],
                                        center: .topLeading,
                                        startRadius: 10,
                                        endRadius: 340
                                    )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: [.white.opacity(0.38), .white.opacity(0.10)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            lineWidth: 0.9
                                        )
                                )
                                .allowsHitTesting(false)
                                .drawingGroup()

                            HStack(spacing: 24) {
                                ArtworkView(data: hero.artworkData, artworkURL: hero.artworkURL, cornerRadius: 18, shadowRadius: 20)
                                    .frame(width: 168, height: 168)

                                VStack(alignment: .leading, spacing: 9) {
                                    HStack(spacing: 8) {
                                        Text(isPersonalized ? "MADE FOR YOU" : "FEATURED PICK")
                                            .font(.system(size: 10, weight: .heavy))
                                            .tracking(1.2)
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 4)
                                            .background(Color.appleMusicRed.gradient, in: Capsule())

                                        if isPersonalized, let seed = feed?.primarySeedLabel, !seed.isEmpty {
                                            Text("Inspired by \(seed)")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(.white.opacity(0.82))
                                                .lineLimit(1)
                                        }
                                    }

                                    Text(hero.title)
                                        .font(.system(size: 28, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)

                                    Button {
                                        Task {
                                            if let artist = (try? await LastWaveOnlineService.shared.searchArtists(query: hero.artist, limit: 1))?.first {
                                                onSelectArtist?(artist)
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(hero.artist)
                                                .font(.system(size: 14, weight: .semibold))
                                            if !hero.album.isEmpty && hero.album != "Sur Music" {
                                                Text("· \(hero.album)")
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(.white.opacity(0.70))
                                            }
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.white.opacity(0.65))
                                        }
                                        .foregroundStyle(.white.opacity(0.92))
                                        .lineLimit(1)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .help("Open \(hero.artist)")

                                    HStack(spacing: 10) {
                                        Button {
                                            player.play(track: hero, in: heroContext)
                                        } label: {
                                            Label("Listen Now", systemImage: "play.fill")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 18)
                                                .padding(.vertical, 9)
                                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                                .shadow(color: Color.appleMusicRed.opacity(0.45), radius: 10, y: 4)
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            Task {
                                                if let vid = hero.videoId {
                                                    let radio = await LastWaveOnlineService.shared.fetchRelatedTracks(
                                                        videoId: vid,
                                                        artist: hero.artist,
                                                        title: hero.title
                                                    )
                                                    player.playAll(tracks: [hero] + radio)
                                                } else {
                                                    player.play(track: hero, in: heroContext)
                                                }
                                            }
                                        } label: {
                                            Label("Start Radio", systemImage: "dot.radiowaves.left.and.right")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 9)
                                                .liquidGlass(in: Capsule(), interactive: true)
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            _ = library.addOnlineTrack(hero)
                                        } label: {
                                            Label(isHeroSaved ? "In Library" : "Add", systemImage: isHeroSaved ? "checkmark" : "plus")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 15)
                                                .padding(.vertical, 9)
                                                .liquidGlass(in: Capsule(), interactive: true)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.top, 4)
                                }

                                Spacer(minLength: 20)

                                // Right half: 3-song Up Next / Radio Preview
                                let radioPreview = Array(heroContext.dropFirst().prefix(3))
                                if !radioPreview.isEmpty {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text("UP NEXT IN RADIO")
                                            .font(SurTokens.TypeScale.badge)
                                            .tracking(0.9)
                                            .foregroundStyle(.white.opacity(0.68))
                                            .padding(.horizontal, 4)

                                        ForEach(radioPreview) { previewTrack in
                                            Button {
                                                player.play(track: previewTrack, in: heroContext)
                                            } label: {
                                                HStack(spacing: 10) {
                                                    ArtworkView(data: previewTrack.artworkData, artworkURL: previewTrack.artworkURL, cornerRadius: 7)
                                                        .frame(width: 36, height: 36)
                                                    VStack(alignment: .leading, spacing: 1) {
                                                        Text(previewTrack.title)
                                                            .font(.system(size: 12.5, weight: .semibold))
                                                            .foregroundStyle(.white)
                                                            .lineLimit(1)
                                                        Text(previewTrack.artist)
                                                            .font(.system(size: 11))
                                                            .foregroundStyle(.white.opacity(0.68))
                                                            .lineLimit(1)
                                                    }
                                                    Spacer(minLength: 4)
                                                    Image(systemName: "play.fill")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.white.opacity(0.75))
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            }
                                            .buttonStyle(SurPressScaleButtonStyle())
                                        }
                                    }
                                    .frame(width: 260)
                                }
                            }
                            .padding(24)
                        }
                        .shadow(color: .black.opacity(0.24), radius: 18, y: 8)
                    }

                    // 1b. Jump Back In (Recently Played)
                    jumpBackInSection()

                    // 2. Artists You Follow
                    followingArtistsSection()

                    // 3. Made For You (Personalized Mixes)
                    if let mixes = feed?.mixes, !mixes.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HomeSectionHeader(
                                title: "Made for You",
                                subtitle: "Personal mixes built from your listening history"
                            )

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(Array(mixes.enumerated()), id: \.element.id) { index, mix in
                                        PersonalizedMixCard(
                                            mix: mix,
                                            paletteIndex: index,
                                            isLoading: loadingMixID == mix.id
                                        ) {
                                            if !mix.tracks.isEmpty {
                                                player.playAll(tracks: mix.tracks, shuffled: true)
                                            } else {
                                                Task {
                                                    loadingMixID = mix.id
                                                    if let tracks = try? await LastWaveOnlineService.shared.searchSongs(query: mix.queryFallback, limit: 20),
                                                       !tracks.isEmpty {
                                                        player.playAll(tracks: tracks, shuffled: true)
                                                    }
                                                    loadingMixID = nil
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 3. Quick Picks (Personalized 3-column Liquid Glass Grid)
                    if !quickPicksTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .bottom) {
                                HomeSectionHeader(
                                    title: "Quick Picks",
                                    subtitle: isPersonalized
                                        ? "Personalized from what you listen to"
                                        : "Popular tracks right now"
                                )
                                Spacer()
                                HStack(spacing: 8) {
                                    Button {
                                        player.playAll(tracks: quickPicksTracks, shuffled: true)
                                    } label: {
                                        Label("Shuffle", systemImage: "shuffle")
                                            .font(.system(size: 12, weight: .semibold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .liquidGlass(in: Capsule(), interactive: true)
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        player.playAll(tracks: quickPicksTracks)
                                    } label: {
                                        Label("Play All", systemImage: "play.fill")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.appleMusicRed.gradient, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 14),
                                    GridItem(.flexible(), spacing: 14),
                                    GridItem(.flexible(), spacing: 14)
                                ],
                                spacing: 8
                            ) {
                                ForEach(quickPicksTracks.prefix(12)) { track in
                                    QuickPickRow(
                                        track: track,
                                        contextTracks: quickPicksTracks,
                                        player: player,
                                        library: library
                                    )
                                }
                            }
                            .padding(14)
                            .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                    }

                    // 4. Top Picks for You (Personalized Editorial Carousel)
                    if !topPicksTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HomeSectionHeader(
                                title: "Top Picks for You",
                                subtitle: isPersonalized ? "Curated around your favorite sounds" : "Hand-picked highlights"
                            )

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(topPicksTracks.prefix(10)) { track in
                                        EditorialPickCard(
                                            track: track,
                                            contextTracks: topPicksTracks,
                                            badgeText: isPersonalized ? "FOR YOU" : "SUR MUSIC PICK",
                                            player: player,
                                            library: library
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 5. Your Top Artists (resolved from your listening history)
                    if let topArtists = feed?.topArtists, !topArtists.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HomeSectionHeader(
                                title: "Your Top Artists",
                                subtitle: "Artists you listen to most"
                            )

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 18) {
                                    ForEach(topArtists) { artist in
                                        ArtistCircleCard(artist: artist) {
                                            onSelectArtist?(artist)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 6. Recently Played ("Jump Back In")
                    if !library.recentlyPlayed.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .bottom) {
                                HomeSectionHeader(
                                    title: "Recently Played",
                                    subtitle: "Jump back into your recent listens"
                                )
                                Spacer()
                                HStack(spacing: 14) {
                                    if let onOpenHistory {
                                        Button("See All") {
                                            onOpenHistory()
                                        }
                                        .buttonStyle(.link)
                                        .foregroundStyle(.secondary)
                                    }
                                    Button("Play All") {
                                        player.playAll(tracks: library.recentlyPlayed)
                                    }
                                    .buttonStyle(.link)
                                    .foregroundStyle(Color.appleMusicRed)
                                }
                            }

                            SurHorizontalShelf(itemCount: library.recentlyPlayed.prefix(15).count, spacing: 16) {
                                ForEach(Array(library.recentlyPlayed.prefix(15).enumerated()), id: \.element.id) { idx, track in
                                    OnlineTrackCard(
                                        track: track,
                                        contextTracks: library.recentlyPlayed,
                                        player: player,
                                        library: library
                                    )
                                    .frame(width: 168)
                                    .id(idx)
                                }
                            }
                        }
                    }

                    // 7. Because You Listened To <Primary Artist>
                    if !becauseTracks.isEmpty {
                        let seedTitle = feed?.primarySeedLabel.isEmpty == false
                            ? feed!.primarySeedLabel
                            : library.cachedPersonalizedSeedTitle
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .bottom) {
                                HomeSectionHeader(
                                    title: seedTitle.isEmpty ? "Recommended for You" : "Because You Listened to \(seedTitle)",
                                    subtitle: "Similar tracks and radio matches"
                                )
                                Spacer()
                                Button("Play Mix") {
                                    player.playAll(tracks: becauseTracks, shuffled: true)
                                }
                                .buttonStyle(.link)
                                .foregroundStyle(Color.appleMusicRed)
                            }

                            SurHorizontalShelf(itemCount: becauseTracks.prefix(15).count, spacing: 16) {
                                ForEach(Array(becauseTracks.prefix(15).enumerated()), id: \.element.id) { idx, track in
                                    OnlineTrackCard(
                                        track: track,
                                        contextTracks: becauseTracks,
                                        player: player,
                                        library: library
                                    )
                                    .frame(width: 168)
                                    .id(idx)
                                }
                            }
                        }
                    }

                    // 8. More Like <Secondary Artist>
                    if let moreTracks = feed?.moreLikeSecondary,
                       let secName = feed?.secondarySeedLabel,
                       !moreTracks.isEmpty,
                       !secName.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .bottom) {
                                HomeSectionHeader(
                                    title: "More Like \(secName)",
                                    subtitle: "Fresh picks from another favorite"
                                )
                                Spacer()
                                Button("Play Mix") {
                                    player.playAll(tracks: moreTracks, shuffled: true)
                                }
                                .buttonStyle(.link)
                                .foregroundStyle(Color.appleMusicRed)
                            }

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(moreTracks.prefix(12)) { track in
                                        OnlineTrackCard(
                                            track: track,
                                            contextTracks: moreTracks,
                                            player: player,
                                            library: library
                                        )
                                        .frame(width: 168)
                                    }
                                }
                            }
                        }
                    }

                    // 9. Moods & Radio Stations
                    VStack(alignment: .leading, spacing: 12) {
                        HomeSectionHeader(
                            title: "Stations for You",
                            subtitle: "Endless mood and genre radio"
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(moodStations, id: \.title) { station in
                                    Button {
                                        Task {
                                            loadingStation = station.title
                                            if let tracks = try? await LastWaveOnlineService.shared.searchSongs(query: station.query, limit: 20),
                                               !tracks.isEmpty {
                                                player.playAll(tracks: tracks, shuffled: true)
                                            }
                                            loadingStation = nil
                                        }
                                    } label: {
                                        ZStack(alignment: .bottomLeading) {
                                            LinearGradient(
                                                colors: station.colors,
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                            .frame(width: 196, height: 114)
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                    .strokeBorder(.white.opacity(0.24), lineWidth: 0.85)
                                            )

                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(station.title)
                                                        .font(.system(size: 16, weight: .bold))
                                                        .foregroundStyle(.white)
                                                    Text(station.subtitle)
                                                        .font(.system(size: 11, weight: .medium))
                                                        .foregroundStyle(.white.opacity(0.82))
                                                }
                                                Spacer()
                                                if loadingStation == station.title {
                                                    MusicWaveformBars(barCount: 3, width: 2.5, maxHeight: 13, tint: .white)
                                                } else {
                                                    Image(systemName: "play.circle.fill")
                                                        .font(.system(size: 26))
                                                        .foregroundStyle(.white.opacity(0.92))
                                                }
                                            }
                                            .padding(14)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // 10. Trending Charts Horizontal Carousel
                    if !sections.trending.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HomeSectionHeader(
                                title: "Trending Charts",
                                subtitle: "Top songs playing worldwide"
                            )

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(Array(sections.trending.prefix(20).enumerated()), id: \.element.id) { index, track in
                                        OnlineTrackCard(
                                            track: track,
                                            rank: index + 1,
                                            contextTracks: sections.trending,
                                            player: player,
                                            library: library
                                        )
                                        .frame(width: 168)
                                    }
                                }
                            }
                        }
                    }

                    // 11. Chill & Focus
                    if !sections.chill.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HomeSectionHeader(
                                title: "Chill & Focus",
                                subtitle: "Ambient, lo-fi, and late-night vibes"
                            )

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(sections.chill) { track in
                                        OnlineTrackCard(
                                            track: track,
                                            contextTracks: sections.chill,
                                            player: player,
                                            library: library
                                        )
                                        .frame(width: 168)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(24)
        }
        .task {
            if let cached = library.cachedHomeSections {
                sections = cached
                prefetchArtwork(for: cached.topPicks + cached.trending.prefix(12))
            }
            if let cachedFeed = library.cachedPersonalizedFeed {
                personalizedFeed = cachedFeed
                prefetchArtwork(for: cachedFeed.quickPicks + cachedFeed.topPicksForYou)
            }
            if sections == nil {
                await loadHome()
            } else {
                // Background refresh only if cache is older than 20 minutes or listening changed
                let isStale = library.cachedHomeUpdatedAt.map { Date().timeIntervalSince($0) > 1200 } ?? true
                if isStale {
                    await loadHome(silent: true)
                } else {
                    await refreshPersonalizedIfNeeded()
                }
            }
        }
        .background {
            SurAmbientPaletteBackground(palette: ambientPalette)
        }
        .task(id: player.currentTrack?.id ?? sections?.topPicks.first?.id) {
            let target = player.currentTrack ?? sections?.topPicks.first ?? library.cachedHomeSections?.topPicks.first
            ambientPalette = await SurArtworkPaletteCache.shared.palette(for: target)
        }
        .onChange(of: isActiveTab) { _, active in
            if !active {
                voiceRecognizer.stopListening()
            }
        }
        .onChange(of: library.recentlyPlayed.first?.id) { _, _ in
            Task { await refreshPersonalizedIfNeeded() }
        }
        .onChange(of: library.tracks.filter(\.isFavorite).count) { _, _ in
            Task { await refreshPersonalizedIfNeeded(force: true) }
        }
        .onDisappear {
            voiceRecognizer.stopListening()
        }
    }

    @ViewBuilder
    private func moodChipsBar() -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: SurTokens.Spacing.xs) {
                ForEach(homeMoods, id: \.self) { mood in
                    SurPillChip(
                        title: mood,
                        isSelected: selectedMood == mood
                    ) {
                        withAnimation(SurTokens.Motion.transition) {
                            selectedMood = mood
                        }
                        if mood == "All" {
                            moodTracks = []
                            isLoadingMood = false
                        } else {
                            Task { await loadMood(mood) }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func moodResultsSection() -> some View {
        if selectedMood != "All" {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HomeSectionHeader(
                        title: "\(selectedMood) Mix",
                        subtitle: "Curated tracks for your current vibe"
                    )
                    Spacer()
                    if !moodTracks.isEmpty {
                        Button {
                            player.playAll(tracks: moodTracks, shuffled: true)
                        } label: {
                            Label("Play \(selectedMood)", systemImage: "play.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if isLoadingMood && moodTracks.isEmpty {
                    HStack(spacing: 12) {
                        MusicWaveformBars(barCount: 4, width: 3, maxHeight: 16)
                        Text("Tuning \(selectedMood) tracks...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 90)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                } else if !moodTracks.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 16) {
                            ForEach(moodTracks) { track in
                                EditorialPickCard(
                                    track: track,
                                    contextTracks: moodTracks,
                                    badgeText: selectedMood.uppercased(),
                                    player: player,
                                    library: library
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func homeStatsStrip() -> some View {
        let totalPlays = library.tracks.reduce(0) { $0 + $1.playCount }
        HStack(spacing: 14) {
            Button {
                onOpenHistory?()
            } label: {
                Label("\(max(totalPlays, library.recentlyPlayed.count)) Plays", systemImage: "headphones")
            }
            .buttonStyle(.plain)

            Text("·").foregroundStyle(.tertiary)
            Label("\(library.tracks.count) Saved", systemImage: "music.note")
            Text("·").foregroundStyle(.tertiary)
            Label("\(library.followedArtists.count) Following", systemImage: "person.2.fill")
            Text("·").foregroundStyle(.tertiary)
            Label("\(library.playlists.count) Playlists", systemImage: "music.note.list")
            Spacer()
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func jumpBackInSection() -> some View {
        if !library.recentlyPlayed.isEmpty {
            let recent = Array(library.recentlyPlayed.prefix(12))
            VStack(alignment: .leading, spacing: 12) {
                SurSectionHeader(
                    title: "Jump Back In",
                    subtitle: "Pick up where you left off",
                    actionTitle: onOpenHistory != nil ? "See All" : nil,
                    onAction: onOpenHistory
                )

                SurHorizontalShelf(itemCount: recent.count, spacing: 14) {
                    ForEach(Array(recent.enumerated()), id: \.element.id) { idx, track in
                        EditorialPickCard(
                            track: track,
                            contextTracks: recent,
                            badgeText: nil,
                            player: player,
                            library: library
                        )
                        .id(idx)
                    }
                }
            }
        }
    }

    private func loadMood(_ mood: String) async {
        isLoadingMood = true
        let fetched = await LastWaveOnlineService.shared.fetchMoodTracks(mood: mood)
        if selectedMood == mood {
            moodTracks = fetched
        }
        isLoadingMood = false
    }

    @ViewBuilder
    private func followingArtistsSection() -> some View {
        if !library.followedArtists.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HomeSectionHeader(
                    title: "Following",
                    subtitle: "Artists you follow — shaping your recommendations"
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 18) {
                        ForEach(library.followedArtists) { artist in
                            ArtistCircleCard(artist: artist) {
                                onSelectArtist?(artist)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var homeArtworkBackdrop: some View {
        let seedTrack = player.currentTrack ?? personalizedFeed?.quickPicks.first ?? sections?.trending.first
        ZStack {
            if let seedTrack {
                ArtworkView(data: seedTrack.artworkData, artworkURL: seedTrack.artworkURL, cornerRadius: 0)
                    .scaleEffect(1.35)
                    .blur(radius: 95)
                    .saturation(1.35)
                    .opacity(0.32)
            }
            LinearGradient(
                colors: [
                    Color.appleMusicRed.opacity(0.10),
                    Color(nsColor: .windowBackgroundColor).opacity(0.58),
                    Color(nsColor: .windowBackgroundColor).opacity(0.76)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .clipped()
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.65), value: seedTrack?.id)
    }

    private func loadHome(silent: Bool = false) async {
        if !silent {
            isLoading = true
            errorMessage = nil
        }
        async let homeTask = LastWaveOnlineService.shared.fetchHomeSections()
        async let personalizedTask: Void = refreshPersonalizedIfNeeded(force: true)

        do {
            let fetched = try await homeTask
            sections = fetched
            library.cachedHomeSections = fetched
            library.cachedHomeUpdatedAt = Date()
            library.saveHomeCache()
            prefetchArtwork(for: fetched.topPicks + fetched.trending.prefix(12))
        } catch {
            if !silent && sections == nil {
                errorMessage = error.localizedDescription
            }
        }
        await personalizedTask
        isLoading = false
    }

    private func prefetchArtwork<C: Collection>(for tracks: C) where C.Element == Track {
        let urls = tracks.compactMap(\.artworkURL)
        ArtworkImageCache.shared.prefetch(urls: urls)
    }

    private func refreshPersonalizedIfNeeded(force: Bool = false) async {
        let favs = library.tracks.filter(\.isFavorite)
        let signature = (
            library.recentlyPlayed.prefix(3).map(\.title)
            + favs.prefix(3).map(\.title)
            + library.followedArtists.prefix(4).map(\.name)
        ).joined(separator: "|")
        guard !signature.isEmpty else { return }

        if !force,
           library.cachedPersonalizedSignature == signature,
           let cachedFeed = library.cachedPersonalizedFeed {
            if personalizedFeed == nil {
                personalizedFeed = cachedFeed
            }
            return
        }
        library.cachedPersonalizedSignature = signature

        let feed = await LastWaveOnlineService.shared.fetchPersonalizedHomeFeed(
            recentTracks: library.recentlyPlayed,
            favoriteTracks: favs,
            recentSearches: library.recentSearches,
            followedArtists: library.followedArtists
        )
        if feed.isPersonalized {
            personalizedFeed = feed
            library.cachedPersonalizedFeed = feed
            library.cachedPersonalizedSeedTitle = feed.primarySeedLabel
            library.cachedPersonalizedTracks = feed.becauseYouListened
            library.cachedHomeUpdatedAt = Date()
            library.saveHomeCache()
            prefetchArtwork(for: feed.quickPicks + feed.topPicksForYou + feed.becauseYouListened.prefix(8))
        }
    }

    private func performHomeSearch(recordHistory: Bool) async {
        let trimmed = homeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isSearchingHome = false
            return
        }
        homeSearchRequestID &+= 1
        let requestID = homeSearchRequestID
        if recordHistory {
            library.recordSearch(trimmed)
        }
        isSearchingHome = true
        do {
            let unified = try await LastWaveOnlineService.shared.searchAll(query: trimmed)
            guard !Task.isCancelled, requestID == homeSearchRequestID else { return }
            searchArtists = unified.artists
            searchSongs = unified.songs
            isSearchingHome = false
        } catch {
            guard requestID == homeSearchRequestID else { return }
            if error is CancellationError || (error as NSError).code == NSURLErrorCancelled { return }
            isSearchingHome = false
        }
    }
}

// MARK: - Home Section Header & Personalized Mix Card

private struct HomeSectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        SurSectionHeader(title: title, subtitle: subtitle, actionTitle: nil)
    }
}

private struct PersonalizedMixCard: View {
    let mix: LastWaveOnlineService.PersonalizedMix
    let paletteIndex: Int
    var isLoading: Bool = false
    let onPlay: () -> Void

    @State private var isHovered = false

    private static let palettes: [[Color]] = [
        [Color(red: 0.98, green: 0.14, blue: 0.28), Color(red: 0.56, green: 0.04, blue: 0.24)],
        [Color(red: 0.18, green: 0.52, blue: 0.95), Color(red: 0.12, green: 0.20, blue: 0.58)],
        [Color(red: 0.56, green: 0.30, blue: 0.90), Color(red: 0.22, green: 0.10, blue: 0.48)],
        [Color(red: 0.95, green: 0.44, blue: 0.14), Color(red: 0.66, green: 0.14, blue: 0.10)]
    ]

    private var colors: [Color] {
        Self.palettes[paletteIndex % Self.palettes.count]
    }

    var body: some View {
        Button(action: onPlay) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: 210, height: 152)
                    .overlay(alignment: .topTrailing) {
                        if let artURL = mix.tracks.first?.artworkURL {
                            ArtworkView(data: mix.tracks.first?.artworkData, artworkURL: artURL, cornerRadius: 12, shadowRadius: 8)
                                .frame(width: 64, height: 64)
                                .rotationEffect(.degrees(6))
                                .padding(12)
                                .opacity(0.9)
                        }
                    }
                    .overlay(
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.45)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(.white.opacity(0.26), lineWidth: 0.85)
                    )

                VStack(alignment: .leading, spacing: 6) {
                    Text(mix.tag)
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.18), in: Capsule())

                    Spacer()

                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mix.title)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(mix.subtitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                                .lineLimit(2)
                        }
                        Spacer(minLength: 6)
                        if isLoading {
                            MusicWaveformBars(barCount: 3, width: 2.5, maxHeight: 13, tint: .white)
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(.white.opacity(0.22), in: Circle())
                        }
                    }
                }
                .padding(14)
            }
            .frame(width: 210, height: 152)
            .scaleEffect(isHovered ? 1.02 : 1.0)
            .shadow(color: .black.opacity(isHovered ? 0.25 : 0.14), radius: isHovered ? 14 : 7, y: 5)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Editorial Hero Card (Apple Music Top Picks)

struct EditorialPickCard: View {
    let track: Track
    let contextTracks: [Track]
    var badgeText: String? = nil
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCurrent: Bool {
        player.currentTrack?.videoId != nil && player.currentTrack?.videoId == track.videoId
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Button {
                    player.play(track: track, in: contextTracks)
                } label: {
                    ZStack(alignment: .topLeading) {
                        ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: SurTokens.Radius.md, shadowRadius: 8)
                            .frame(width: 152, height: 152)

                        if let badgeText, !badgeText.isEmpty {
                            Text(badgeText)
                                .font(.system(size: 8.5, weight: .heavy))
                                .foregroundStyle(.white)
                                .tracking(0.8)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 0.6))
                                .padding(10)
                        }
                    }
                    .frame(width: 152, height: 152)
                    .contentShape(RoundedRectangle(cornerRadius: SurTokens.Radius.md, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    if isCurrent {
                        player.togglePlayPause()
                    } else {
                        player.play(track: track, in: contextTracks)
                    }
                } label: {
                    Image(systemName: (isCurrent && player.showsPauseIcon) ? "pause.fill" : "play.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .liquidGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.90))
                .padding(8)
                .opacity((isHovered || isCurrent) ? 1 : 0)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(SurTokens.TypeScale.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(SurTokens.TypeScale.rowSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 152, alignment: .leading)
        }
        .padding(10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), interactive: isHovered)
        .shadow(color: .black.opacity(isHovered ? 0.20 : 0.08), radius: isHovered ? 14 : 8, y: isHovered ? 6 : 3)
        .scaleEffect((isHovered && !reduceMotion) ? 1.02 : 1.0)
        .animation(reduceMotion ? nil : SurTokens.Motion.press, value: isHovered)
        .onHover { isHovered = $0 }
        .contextMenu {
            OnlineTrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
        }
    }
}

// MARK: - Quick Pick Compact Row

struct QuickPickRow: View {
    let track: Track
    let contextTracks: [Track]
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var isHovered = false

    private var isCurrent: Bool {
        player.currentTrack?.videoId != nil && player.currentTrack?.videoId == track.videoId
    }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 7)
                    .frame(width: 48, height: 48)

                if isHovered || isCurrent {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(.black.opacity(0.45))
                        .frame(width: 48, height: 48)
                    Image(systemName: (isCurrent && player.isPlaying) ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 13, weight: isCurrent ? .bold : .semibold))
                    .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture {
            if isCurrent {
                player.togglePlayPause()
            } else {
                player.play(track: track, in: contextTracks)
            }
        }
        .contextMenu {
            OnlineTrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
        }
    }
}

// MARK: - Radio View

struct OnlineRadioView: View {
    @Bindable var player: AudioPlayerEngine
    @State private var activeStation: String?

    private let stations: [(title: String, tag: String, desc: String, query: String, colors: [Color])] = [
        ("Sur Music 1", "LIVE", "The new music that matters. Streaming worldwide.", "new music 2026 hits", [Color(red: 0.98, green: 0.14, blue: 0.24), Color(red: 0.55, green: 0.04, blue: 0.20)]),
        ("Sur Hits", "POP", "Today's biggest chart-toppers and viral favorites.", "billboard hot 100 hits", [Color(red: 0.18, green: 0.52, blue: 0.96), Color(red: 0.10, green: 0.22, blue: 0.62)]),
        ("Hip-Hop & R&B", "BEATS", "Heavy 808s, smooth vocals, and fresh drops.", "hip hop rnb 2025 2026", [Color(red: 0.88, green: 0.36, blue: 0.12), Color(red: 0.45, green: 0.10, blue: 0.08)]),
        ("Chill & Lo-Fi", "FOCUS", "Warm synth textures, acoustic gems, and lo-fi.", "lofi chill beats", [Color(red: 0.46, green: 0.28, blue: 0.86), Color(red: 0.18, green: 0.10, blue: 0.42)]),
        ("Electronic & Dance", "CLUB", "House, melodic techno, and festival anthems.", "electronic dance house music", [Color(red: 0.10, green: 0.68, blue: 0.64), Color(red: 0.05, green: 0.28, blue: 0.36)]),
        ("Classical & Ambient", "CALM", "Timeless orchestral pieces and modern piano.", "classical piano ambient", [Color(red: 0.28, green: 0.30, blue: 0.38), Color(red: 0.12, green: 0.13, blue: 0.18)])
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SurPageHeader(kicker: "Live Stations", title: "Radio", subtitle: "Curated mixes & live streams")

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 270, maximum: 360), spacing: 18)],
                    spacing: 18
                ) {
                    ForEach(stations, id: \.title) { station in
                        Button {
                            Task {
                                activeStation = station.title
                                if let tracks = try? await LastWaveOnlineService.shared.searchSongs(query: station.query, limit: 25),
                                   !tracks.isEmpty {
                                    player.playAll(tracks: tracks, shuffled: true)
                                }
                                activeStation = nil
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(station.tag)
                                        .font(.system(size: 10, weight: .heavy))
                                        .tracking(1)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(.white.opacity(0.22), in: Capsule())
                                        .foregroundStyle(.white)
                                    Spacer()
                                    if activeStation == station.title {
                                        MusicWaveformBars(barCount: 3, width: 2.5, maxHeight: 13, tint: .white)
                                    } else {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                }

                                Spacer()

                                Text(station.title)
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(station.desc)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.82))
                                    .lineLimit(2)
                            }
                            .padding(18)
                            .frame(height: 156)
                            .background(
                                LinearGradient(colors: station.colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(.white.opacity(0.2), lineWidth: 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(24)
        }
    }
}

// MARK: - Search Online View

struct OnlineSearchView: View {
    enum SearchScope: String, CaseIterable {
        case top = "Top Results"
        case artists = "Artists"
        case songs = "Songs"
        case albums = "Albums"
        case videos = "Videos"
        case playlists = "Playlists"
    }

    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onSelectArtist: (LastWaveOnlineService.OnlineArtist) -> Void

    @State private var query = ""
    @State private var searchFocusID: Int = 0
    @State private var artists: [LastWaveOnlineService.OnlineArtist] = []
    @State private var results: [Track] = []
    @State private var albums: [LastWaveOnlineService.OnlineAlbum] = []
    @State private var videos: [Track] = []
    @State private var playlists: [LastWaveOnlineService.OnlinePlaylist] = []
    @State private var scope: SearchScope = .top
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var searchDebounceTask: Task<Void, Never>?
    @State private var activeSearchTask: Task<Void, Never>?
    @State private var searchRequestID: Int = 0
    @State private var voiceRecognizer = VoiceSearchRecognizer()
    @State private var selectedMood: String = "All"
    @State private var moodTracks: [Track] = []
    @State private var isLoadingMood = false
    @State private var ambientPalette: SurArtworkPalette = .fallback

    private let homeMoods: [String] = ["All", "Energize", "Relax", "Workout", "Focus", "Feel Good", "Party", "Commute"]

    private let quickCategories: [(name: String, query: String, color: Color)] = [
        ("Pop", "pop hits", .pink),
        ("Hip-Hop", "hip hop rap", .orange),
        ("Chill", "chill vibes", .blue),
        ("Electronic", "electronic dance", .teal),
        ("Rock", "rock classics", .red),
        ("R&B", "rnb soul", .purple),
        ("Lo-Fi", "lofi beats", .indigo),
        ("Indie", "indie alternative", .mint)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                SurPageHeader(kicker: "Discover", title: "Search")

                LiquidSearchBar(
                    text: $query,
                    placeholder: "Search artists, songs, lyrics, or speak...",
                    fontSize: 14,
                    voiceRecognizer: voiceRecognizer,
                    showSearchButton: true,
                    isSearching: isSearching,
                    focusRequestID: $searchFocusID,
                    onSubmit: {
                        searchDebounceTask?.cancel()
                        activeSearchTask?.cancel()
                        activeSearchTask = Task { await performSearch(recordHistory: true) }
                    },
                    onClear: {
                        searchDebounceTask?.cancel()
                        activeSearchTask?.cancel()
                        searchRequestID &+= 1
                        query = ""
                        artists = []
                        results = []
                        library.lastSearchQuery = ""
                        library.lastSearchArtists = []
                        library.lastSearchSongs = []
                        errorMessage = nil
                        isSearching = false
                    }
                )
                .onChange(of: query) { _, newValue in
                    searchDebounceTask?.cancel()
                    activeSearchTask?.cancel()
                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    library.lastSearchQuery = newValue
                    if trimmed.isEmpty {
                        searchRequestID &+= 1
                        artists = []
                        results = []
                        library.lastSearchArtists = []
                        library.lastSearchSongs = []
                        errorMessage = nil
                        isSearching = false
                        return
                    }
                    isSearching = true
                    errorMessage = nil
                    searchDebounceTask = Task {
                        try? await Task.sleep(nanoseconds: 280_000_000)
                        guard !Task.isCancelled else { return }
                        activeSearchTask = Task {
                            await performSearch(recordHistory: false)
                        }
                    }
                }

                VoiceSearchStatusBanner(
                    voiceRecognizer: voiceRecognizer,
                    onUseSystemDictation: {
                        searchFocusID &+= 1
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil)
                        }
                    }
                )

                    if !artists.isEmpty || !results.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(SearchScope.allCases, id: \.self) { tab in
                                SurPillChip(title: tab.rawValue, isSelected: scope == tab) {
                                    withAnimation(SurTokens.Motion.press) {
                                        scope = tab
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(24)

                if isSearching && results.isEmpty && artists.isEmpty {
                    TrackListSkeletonView(rowCount: 8)
                        .padding(24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else if let errorMessage, results.isEmpty && artists.isEmpty {
                    SurEmptyState(
                        icon: "exclamationmark.triangle",
                        title: "Search Failed",
                        message: errorMessage
                    )
                    .padding(24)
                } else if results.isEmpty && artists.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            if !library.recentSearches.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Text("Recent Searches")
                                            .font(.title3.bold())
                                        Spacer()
                                        Button("Clear") {
                                            library.clearRecentSearches()
                                        }
                                        .buttonStyle(.link)
                                        .font(.caption)
                                        .foregroundStyle(Color.appleMusicRed)
                                    }

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(library.recentSearches, id: \.self) { recent in
                                                Button {
                                                    query = recent
                                                    Task { await performSearch(recordHistory: true) }
                                                } label: {
                                                    HStack(spacing: 6) {
                                                        Image(systemName: "clock.arrow.circlepath")
                                                            .font(.system(size: 11))
                                                            .foregroundStyle(Color.appleMusicRed)
                                                        Text(recent)
                                                            .font(.system(size: 12, weight: .medium))
                                                    }
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 7)
                                                    .liquidGlass(in: Capsule(), interactive: true)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 14) {
                                Text("Browse Categories")
                                    .font(.title3.bold())

                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 170, maximum: 220), spacing: 14)],
                                    spacing: 14
                                ) {
                                    ForEach(quickCategories, id: \.name) { cat in
                                        Button {
                                            query = cat.query
                                            Task { await performSearch(recordHistory: true) }
                                        } label: {
                                            ZStack(alignment: .bottomLeading) {
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .fill(cat.color.gradient)
                                                    .frame(height: 92)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                            .strokeBorder(.white.opacity(0.22), lineWidth: 0.75)
                                                    )
                                                Text(cat.name)
                                                    .font(.system(size: 16, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .padding(14)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            // Top Result Hero Card (Artist if close match, otherwise Top Song)
                            if scope == .top {
                                topResultSection
                            }

                            // Artists Carousel or Grid
                            if !artists.isEmpty && (scope == .top || scope == .artists) {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Artists")
                                        .font(.title3.bold())
                                        .padding(.horizontal, 24)

                                    if scope == .artists {
                                        LazyVGrid(
                                            columns: [GridItem(.adaptive(minimum: 140, maximum: 170), spacing: 18)],
                                            spacing: 22
                                        ) {
                                            ForEach(artists) { artist in
                                                ArtistCircleCard(artist: artist) {
                                                    onSelectArtist(artist)
                                                }
                                            }
                                        }
                                        .padding(.horizontal, 24)
                                    } else {
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 18) {
                                                ForEach(artists) { artist in
                                                    ArtistCircleCard(artist: artist) {
                                                        onSelectArtist(artist)
                                                    }
                                                }
                                            }
                                            .padding(.horizontal, 24)
                                        }
                                    }
                                }
                            }

                            // Songs List
                            if !results.isEmpty && (scope == .top || scope == .songs) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Songs")
                                        .font(.title3.bold())
                                        .padding(.horizontal, 24)

                                    LazyVStack(spacing: 2) {
                                        ForEach(results) { track in
                                            OnlineTrackRow(
                                                track: track,
                                                contextTracks: results,
                                                player: player,
                                                library: library
                                            )
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }

                            // Albums
                            if !albums.isEmpty && (scope == .top || scope == .albums) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Albums")
                                        .font(.title3.bold())
                                        .padding(.horizontal, 24)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 14) {
                                            ForEach(albums) { album in
                                                Button {
                                                    Task {
                                                        let tracks = await LastWaveOnlineService.shared.fetchAlbumTracks(album: album, artistName: album.subtitle)
                                                        if let first = tracks.first {
                                                            player.play(track: first, in: tracks)
                                                        }
                                                    }
                                                } label: {
                                                    VStack(alignment: .leading, spacing: 6) {
                                                        ArtworkView(data: nil, artworkURL: album.artworkURL, cornerRadius: 12, shadowRadius: 6)
                                                            .frame(width: 140, height: 140)
                                                        Text(album.title)
                                                            .font(.system(size: 13, weight: .semibold))
                                                            .lineLimit(1)
                                                        Text(album.subtitle)
                                                            .font(.caption)
                                                            .foregroundStyle(.secondary)
                                                            .lineLimit(1)
                                                    }
                                                    .frame(width: 140, alignment: .leading)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.horizontal, 24)
                                    }
                                }
                            }

                            // Videos
                            if !videos.isEmpty && (scope == .top || scope == .videos) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Videos")
                                        .font(.title3.bold())
                                        .padding(.horizontal, 24)

                                    LazyVStack(spacing: 2) {
                                        ForEach(videos) { track in
                                            OnlineTrackRow(
                                                track: track,
                                                contextTracks: videos,
                                                player: player,
                                                library: library
                                            )
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }

                            // Playlists
                            if !playlists.isEmpty && (scope == .top || scope == .playlists) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Playlists")
                                        .font(.title3.bold())
                                        .padding(.horizontal, 24)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 14) {
                                            ForEach(playlists) { pl in
                                                Button {
                                                    Task {
                                                        let tracks = await LastWaveOnlineService.shared.fetchPlaylistTracks(playlistId: pl.id)
                                                        if let first = tracks.first {
                                                            player.play(track: first, in: tracks)
                                                        }
                                                    }
                                                } label: {
                                                    VStack(alignment: .leading, spacing: 6) {
                                                        ArtworkView(data: nil, artworkURL: pl.artworkURL, cornerRadius: 12, shadowRadius: 6)
                                                            .frame(width: 140, height: 140)
                                                        Text(pl.title)
                                                            .font(.system(size: 13, weight: .semibold))
                                                            .lineLimit(1)
                                                        Text(pl.subtitle)
                                                            .font(.caption)
                                                            .foregroundStyle(.secondary)
                                                            .lineLimit(1)
                                                    }
                                                    .frame(width: 140, alignment: .leading)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.horizontal, 24)
                                    }
                                }
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
        }
        .onAppear {
            if query.isEmpty && !library.lastSearchQuery.isEmpty {
                query = library.lastSearchQuery
                artists = library.lastSearchArtists
                results = library.lastSearchSongs
            } else if query.isEmpty {
                searchFocusID &+= 1
            }
        }
        .onDisappear {
            voiceRecognizer.stopListening()
        }
    }

    @ViewBuilder
    private var topResultSection: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matchingArtist = artists.first {
            $0.name.lowercased().contains(trimmed) || trimmed.contains($0.name.lowercased())
        } ?? artists.first

        if let artist = matchingArtist,
           (artist.name.lowercased().contains(trimmed) || trimmed.count >= 3 && results.first?.artist.lowercased() == artist.name.lowercased()) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Top Result")
                    .font(.title3.bold())

                HStack(spacing: 18) {
                    Button {
                        onSelectArtist(artist)
                    } label: {
                        ArtworkView(data: nil, artworkURL: artist.artworkURL, cornerRadius: 42, shadowRadius: 8)
                            .frame(width: 84, height: 84)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 5) {
                        Button {
                            onSelectArtist(artist)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("ARTIST")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color.appleMusicRed)
                                    .tracking(0.8)
                                Text(artist.name)
                                    .font(.system(size: 20, weight: .bold))
                                    .lineLimit(1)
                                Text(artist.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 10) {
                            Button {
                                onSelectArtist(artist)
                            } label: {
                                Label("Open Artist", systemImage: "music.mic")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task {
                                    let songs = await LastWaveOnlineService.shared.fetchArtistTopSongs(artist: artist)
                                    if !songs.isEmpty {
                                        player.playAll(tracks: songs)
                                    }
                                }
                            } label: {
                                Label("Play Top Songs", systemImage: "play.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 2)
                    }

                    Spacer()
                }
                .padding(18)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(.horizontal, 24)
        } else if let top = results.first {
            VStack(alignment: .leading, spacing: 10) {
                Text("Top Result")
                    .font(.title3.bold())

                HStack(spacing: 16) {
                    Button {
                        player.play(track: top, in: results)
                    } label: {
                        ArtworkView(data: top.artworkData, artworkURL: top.artworkURL, cornerRadius: 12, shadowRadius: 8)
                            .frame(width: 78, height: 78)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            player.play(track: top, in: results)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(top.title)
                                    .font(.system(size: 18, weight: .bold))
                                    .lineLimit(1)
                                Text("\(top.artist) · \(top.album)")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 10) {
                            Button {
                                player.play(track: top, in: results)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task { await library.downloadTrack(top) }
                            } label: {
                                Label("Download", systemImage: "arrow.down.circle")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 4)
                    }

                    Spacer()
                }
                .padding(16)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 24)
        }
    }

    private func performSearch(recordHistory: Bool = false) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isSearching = false
            return
        }
        searchRequestID &+= 1
        let requestID = searchRequestID
        if recordHistory {
            library.recordSearch(trimmed)
        }
        isSearching = true
        errorMessage = nil
        do {
            async let unifiedTask = LastWaveOnlineService.shared.searchAll(query: trimmed)
            async let albumsTask = LastWaveOnlineService.shared.searchAlbums(query: trimmed, limit: 10)
            async let videosTask = LastWaveOnlineService.shared.searchVideos(query: trimmed, limit: 12)
            async let playlistsTask = LastWaveOnlineService.shared.searchPlaylists(query: trimmed, limit: 10)

            let unified = try await unifiedTask
            let (fetchedAlbums, fetchedVideos, fetchedPlaylists) = await (albumsTask, videosTask, playlistsTask)
            guard !Task.isCancelled, requestID == searchRequestID else { return }
            artists = unified.artists
            results = unified.songs
            albums = fetchedAlbums
            videos = fetchedVideos
            playlists = fetchedPlaylists
            library.lastSearchQuery = query
            library.lastSearchArtists = unified.artists
            library.lastSearchSongs = unified.songs
            isSearching = false
        } catch {
            guard requestID == searchRequestID else { return }
            if error is CancellationError || (error as NSError).code == NSURLErrorCancelled { return }
            errorMessage = error.localizedDescription
            isSearching = false
        }
    }
}

// MARK: - Circular Artist Card & Artist Detail Page

struct ArtistCircleCard: View {
    let artist: LastWaveOnlineService.OnlineArtist
    let onTap: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                ArtworkView(data: nil, artworkURL: artist.artworkURL, cornerRadius: 58, shadowRadius: isHovered ? 12 : 4)
                    .frame(width: 116, height: 116)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.75))
                    .scaleEffect(isHovered ? 1.04 : 1.0)

                Text(artist.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text("Artist")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 128)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }
}

struct OnlineArtistDetailView: View {
    let artist: LastWaveOnlineService.OnlineArtist
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onBack: () -> Void
    var onSelectArtist: (LastWaveOnlineService.OnlineArtist) -> Void

    @State private var pageData: LastWaveOnlineService.ArtistPageData?
    @State private var artistCanvas: CanvasService.CanvasAsset?
    @State private var isLoading = true
    @State private var showAllSongs = false
    @State private var loadingAlbumID: String?

    private var topSongs: [Track] { pageData?.topSongs ?? [] }
    private var albums: [LastWaveOnlineService.OnlineAlbum] { pageData?.albums ?? [] }
    private var relatedArtists: [LastWaveOnlineService.OnlineArtist] { pageData?.relatedArtists ?? [] }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Subtle full-page ambient artist color backdrop strictly bounded to pane width/height
                ArtworkView(data: nil, artworkURL: artist.artworkURL, cornerRadius: 0)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: 90)
                    .saturation(1.6)
                    .opacity(0.22)
                    .clipped()
                    .allowsHitTesting(false)
                    .drawingGroup()

                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        // Giant Full-Bleed Immersive Artist Hero (390pt tall, strictly bounded to geo.size.width)
                        ZStack(alignment: .bottomLeading) {
                            ZStack {
                                ArtworkView(data: nil, artworkURL: artist.artworkURL, cornerRadius: 0)

                                if AppPreferences.shared.animatedCanvasEnabled,
                                   let motionURL = artistCanvas?.wideURL ?? artistCanvas?.primaryURL {
                                    CanvasMotionView(url: motionURL, isPlaying: true, cornerRadius: 0)
                                }
                            }
                            .frame(width: geo.size.width, height: 390)
                            .clipped()
                                .overlay(
                                    LinearGradient(
                                        stops: [
                                            .init(color: .black.opacity(0.24), location: 0.0),
                                            .init(color: .black.opacity(0.36), location: 0.45),
                                            .init(color: .black.opacity(0.88), location: 0.92),
                                            .init(color: .black.opacity(0.95), location: 1.0)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay(
                                    RadialGradient(
                                        colors: [Color.appleMusicRed.opacity(0.18), .clear],
                                        center: .bottomLeading,
                                        startRadius: 20,
                                        endRadius: 420
                                    )
                                )
                                .allowsHitTesting(false)

                            VStack(alignment: .leading, spacing: 0) {
                                // Top-left floating Liquid Glass Back pill (offset slightly when sidebar is collapsed)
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

                                HStack(alignment: .bottom, spacing: 24) {
                                    ArtworkView(data: nil, artworkURL: artist.artworkURL, cornerRadius: 70, shadowRadius: 24)
                                        .frame(width: 140, height: 140)
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle()
                                                .strokeBorder(
                                                    LinearGradient(
                                                        colors: [.white.opacity(0.68), .white.opacity(0.14)],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    ),
                                                    lineWidth: 1.6
                                                )
                                        )

                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "checkmark.seal.fill")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Color.appleMusicRed)
                                            Text("VERIFIED ARTIST")
                                                .font(.system(size: 10, weight: .heavy))
                                                .tracking(1.2)
                                                .foregroundStyle(.white.opacity(0.92))
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 4)
                                        .liquidGlass(in: Capsule())

                                        Text(artist.name)
                                            .font(.system(size: 44, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)

                                        Text(artist.subtitle)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.white.opacity(0.80))

                                        HStack(spacing: 12) {
                                            Button {
                                                if !topSongs.isEmpty {
                                                    player.playAll(tracks: topSongs, shuffled: false)
                                                }
                                            } label: {
                                                Label("Play", systemImage: "play.fill")
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 22)
                                                    .padding(.vertical, 10)
                                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                                                    .shadow(color: Color.appleMusicRed.opacity(0.45), radius: 10, y: 4)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(topSongs.isEmpty)

                                            Button {
                                                if !topSongs.isEmpty {
                                                    player.playAll(tracks: topSongs, shuffled: true)
                                                }
                                            } label: {
                                                Label("Shuffle", systemImage: "shuffle")
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 18)
                                                    .padding(.vertical, 10)
                                                    .liquidGlass(in: Capsule(), interactive: true)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(topSongs.isEmpty)

                                            Button {
                                                Task {
                                                    if let first = topSongs.first, let vid = first.videoId {
                                                        let radio = await LastWaveOnlineService.shared.fetchRelatedTracks(
                                                            videoId: vid,
                                                            artist: artist.name,
                                                            title: first.title
                                                        )
                                                        let combined = [first] + radio
                                                        player.playAll(tracks: combined, shuffled: false)
                                                    }
                                                }
                                            } label: {
                                                Label("Artist Radio", systemImage: "dot.radiowaves.left.and.right")
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 16)
                                                    .padding(.vertical, 10)
                                                    .liquidGlass(in: Capsule(), interactive: true)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(topSongs.isEmpty)

                                            let isFollowing = library.isFollowingArtist(artist)
                                            Button {
                                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                                    library.toggleFollowArtist(artist)
                                                }
                                            } label: {
                                                Label(
                                                    isFollowing ? "Following" : "Follow",
                                                    systemImage: isFollowing ? "checkmark" : "plus"
                                                )
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 10)
                                                .background(
                                                    Group {
                                                        if isFollowing {
                                                            Capsule().fill(Color.appleMusicRed.gradient)
                                                        } else {
                                                            Capsule().fill(.ultraThinMaterial)
                                                        }
                                                    }
                                                )
                                                .overlay(
                                                    Capsule()
                                                        .stroke(.white.opacity(isFollowing ? 0.35 : 0.22), lineWidth: 1)
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.top, 4)
                                    }
                                }
                            }
                            .padding(24)
                            .frame(width: geo.size.width, height: 390, alignment: .bottomLeading)
                        }
                        .frame(width: geo.size.width, height: 390)
                        .clipped()

                // Inner content sections with horizontal padding
                VStack(alignment: .leading, spacing: 28) {
                // Latest & Top Pick Spotlight Card
                if let featured = topSongs.first {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Latest & Top Pick")
                            .font(.title3.bold())

                        HStack(spacing: 16) {
                            ArtworkView(data: featured.artworkData, artworkURL: featured.artworkURL, cornerRadius: 12, shadowRadius: 8)
                                .frame(width: 78, height: 78)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("FEATURED TRACK")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color.appleMusicRed)
                                    .tracking(0.8)
                                Text(featured.title)
                                    .font(.system(size: 17, weight: .bold))
                                    .lineLimit(1)
                                Text(featured.album)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                player.play(track: featured, in: topSongs)
                            } label: {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 38, height: 38)
                                    .background(Color.appleMusicRed.gradient, in: Circle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                Task { await library.downloadTrack(featured) }
                            } label: {
                                Image(systemName: "arrow.down.circle")
                                    .font(.system(size: 16, weight: .semibold))
                                    .frame(width: 38, height: 38)
                                    .liquidGlass(in: Circle(), interactive: true)
                            }
                            .buttonStyle(.plain)
                            .help("Download")
                        }
                        .padding(16)
                        .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }

                // Top Songs inside Liquid Glass Container
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Top Songs")
                            .font(.title2.bold())
                        Spacer()
                        if topSongs.count > 8 {
                            Button(showAllSongs ? "Show Less" : "See All (\(topSongs.count))") {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    showAllSongs.toggle()
                                }
                            }
                            .buttonStyle(.link)
                            .foregroundStyle(Color.appleMusicRed)
                        }
                    }

                    if isLoading {
                        TrackListSkeletonView(rowCount: 6)
                        .padding(.vertical, 24)
                    } else if topSongs.isEmpty {
                        ContentUnavailableView("No Songs Found", systemImage: "music.note")
                    } else {
                        let visibleSongs = showAllSongs ? topSongs : Array(topSongs.prefix(8))
                        LazyVStack(spacing: 4) {
                            ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, track in
                                HStack(spacing: 8) {
                                    Text("\(index + 1)")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24, alignment: .trailing)

                                    OnlineTrackRow(
                                        track: track,
                                        contextTracks: topSongs,
                                        player: player,
                                        library: library
                                    )
                                }
                            }
                        }
                        .padding(12)
                        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }

                // Albums & Singles Carousel
                if !albums.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Albums & Singles")
                            .font(.title2.bold())

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 16) {
                                ForEach(albums) { album in
                                    OnlineAlbumCard(
                                        album: album,
                                        isLoading: loadingAlbumID == album.id
                                    ) {
                                        Task {
                                            loadingAlbumID = album.id
                                            let tracks = await LastWaveOnlineService.shared.fetchAlbumTracks(
                                                album: album,
                                                artistName: artist.name
                                            )
                                            if !tracks.isEmpty {
                                                player.playAll(tracks: tracks, shuffled: false)
                                            }
                                            loadingAlbumID = nil
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Similar Artists Carousel
                if !relatedArtists.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Similar Artists")
                            .font(.title2.bold())

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 18) {
                                ForEach(relatedArtists) { rel in
                                    ArtistCircleCard(artist: rel) {
                                        onSelectArtist(rel)
                                    }
                                }
                            }
                        }
                    }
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
        .task(id: artist.id) {
            isLoading = true
            showAllSongs = false
            artistCanvas = nil
            async let pageTask = LastWaveOnlineService.shared.fetchArtistPage(artist: artist)
            async let canvasTask: CanvasService.CanvasAsset? = AppPreferences.shared.animatedCanvasEnabled
                ? CanvasService.shared.fetchArtistCanvas(artist: artist.name)
                : nil

            let fetched = await pageTask
            pageData = fetched
            isLoading = false
            artistCanvas = await canvasTask
            let urls = (fetched.topSongs.compactMap(\.artworkURL) + fetched.albums.compactMap(\.artworkURL))
            ArtworkImageCache.shared.prefetch(urls: urls)
        }
    }
}

struct OnlineAlbumCard: View {
    let album: LastWaveOnlineService.OnlineAlbum
    var isLoading: Bool = false
    let onPlay: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    ArtworkView(data: nil, artworkURL: album.artworkURL, cornerRadius: 12, shadowRadius: isHovered ? 10 : 4)
                        .frame(width: 164, height: 164)

                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                            .frame(width: 34, height: 34)
                            .liquidGlass(in: Circle())
                            .padding(10)
                    } else if isHovered {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.appleMusicRed.gradient, in: Circle())
                            .shadow(radius: 6)
                            .padding(10)
                    }
                }

                Text(album.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(album.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 164, alignment: .leading)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Cards & Rows

struct OnlineTrackCard: View {
    let track: Track
    var rank: Int? = nil
    let contextTracks: [Track]
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var isHovered = false

    private var isCurrent: Bool {
        player.currentTrack?.videoId != nil && player.currentTrack?.videoId == track.videoId
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Button {
                    player.play(track: track, in: contextTracks)
                } label: {
                    ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 12, shadowRadius: isHovered ? 10 : 4)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay(alignment: .topLeading) {
                            if let rank {
                                Text("#\(rank)")
                                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(.black.opacity(0.6), in: Capsule())
                                    .padding(8)
                            }
                        }
                }
                .buttonStyle(.plain)

                if isHovered || isCurrent {
                    Button {
                        if isCurrent {
                            player.togglePlayPause()
                        } else {
                            player.play(track: track, in: contextTracks)
                        }
                    } label: {
                        Image(systemName: (isCurrent && player.isPlaying) ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.appleMusicRed.gradient, in: Circle())
                            .shadow(radius: 6)
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                }
            }
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isHovered = hovering
                }
            }
            .contextMenu {
                OnlineTrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
            }

            Button {
                player.play(track: track, in: contextTracks)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                        .lineLimit(1)
                    Text(track.artist)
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

struct OnlineTrackRow: View {
    let track: Track
    let contextTracks: [Track]
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore

    @State private var isHovered = false

    private var isCurrent: Bool {
        player.currentTrack?.videoId != nil && player.currentTrack?.videoId == track.videoId
    }

    private var isSaved: Bool {
        guard let vid = track.videoId else { return false }
        return library.tracks.contains { $0.videoId == vid }
    }

    var body: some View {
        HStack(spacing: 12) {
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
                            .font(.system(size: 13, weight: isCurrent ? .bold : .medium))
                            .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                            .lineLimit(1)
                        Text("\(track.artist) · \(track.album)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let vid = track.videoId {
                let isDownloading = library.activeDownloads.contains(vid)
                let isDownloaded = library.tracks.first(where: { $0.videoId == vid })?.isDownloaded ?? track.isDownloaded

                Button {
                    if !isDownloaded && !isDownloading {
                        Task { await library.downloadTrack(track) }
                    }
                } label: {
                    if isDownloading {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: isDownloaded ? "arrow.down.circle.fill" : "arrow.down.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(isDownloaded ? Color.appleMusicRed : .secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                }
                .buttonStyle(.plain)
                .help(isDownloaded ? "Downloaded" : "Download")
            }

            Button {
                _ = library.addOnlineTrack(track)
            } label: {
                Image(systemName: isSaved ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isSaved ? Color.appleMusicRed : .secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(isSaved ? "In Library" : "Add to Library")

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
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
        )
        .onHover { isHovered = $0 }
        .contextMenu {
            OnlineTrackContextMenu(track: track, contextTracks: contextTracks, player: player, library: library)
        }
    }
}

struct OnlineTrackContextMenu: View {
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
            _ = library.addOnlineTrack(track)
        } label: {
            Label("Add to Library", systemImage: "plus.circle")
        }

        Button {
            Task { await library.downloadTrack(track) }
        } label: {
            Label("Download", systemImage: "arrow.down.circle")
        }

        Button {
            _ = library.addOnlineTrack(track, favorite: true)
        } label: {
            Label("Favorite", systemImage: "heart")
        }

        Menu {
            ForEach(library.playlists) { playlist in
                Button(playlist.name) {
                    let saved = library.addOnlineTrack(track)
                    library.addTrack(saved.id, toPlaylist: playlist.id)
                }
            }
            if !library.playlists.isEmpty {
                Divider()
            }
            Button("New Playlist with Song") {
                let saved = library.addOnlineTrack(track)
                library.createPlaylist(name: saved.title, initialTrackIDs: [saved.id])
            }
        } label: {
            Label("Add to Playlist", systemImage: "plus.rectangle.on.folder")
        }
    }
}
