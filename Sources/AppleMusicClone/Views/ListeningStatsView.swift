import Charts
import SwiftUI

/// Last.fm-inspired Listening Statistics dashboard rendered in Sur Music's Liquid Glass + Apple Music Red design language.
struct ListeningStatsView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onSelectArtist: ((LastWaveOnlineService.OnlineArtist) -> Void)? = nil

    enum StatsScope: String, CaseIterable, Identifiable {
        case allTime = "All Time"
        case recent = "Recent"
        case favorites = "Favorites"
        var id: String { rawValue }
    }

    @State private var scope: StatsScope = .allTime
    @State private var ambientPalette: SurArtworkPalette = .fallback

    private var sourceTracks: [Track] {
        switch scope {
        case .allTime:
            var seen = Set<String>()
            var combined: [Track] = []
            for track in library.tracks + library.recentlyPlayed {
                let key = track.videoId ?? track.url.absoluteString
                if seen.insert(key).inserted {
                    combined.append(track)
                }
            }
            return combined
        case .recent:
            return library.recentlyPlayed
        case .favorites:
            return library.tracks.filter(\.isFavorite)
        }
    }

    private var totalPlays: Int {
        let countSum = sourceTracks.reduce(0) { $0 + max($1.playCount, scope == .recent ? 1 : 0) }
        return max(countSum, scope == .recent ? library.recentlyPlayed.count : 0)
    }

    private var totalListeningSeconds: TimeInterval {
        sourceTracks.reduce(0) { acc, track in
            let plays = max(track.playCount, scope == .recent ? 1 : 0)
            let dur = track.duration > 0 ? track.duration : 210
            return acc + (Double(plays) * dur)
        }
    }

    private var formattedListeningTime: String {
        let totalMinutes = Int((totalListeningSeconds / 60).rounded())
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours > 0 {
            return "\(hours)h \(mins)m"
        }
        return "\(mins)m"
    }

    private struct RankedArtist: Identifiable {
        let id: String
        let name: String
        let plays: Int
        let artworkURL: URL?
        let artworkData: Data?
    }

    private var topArtists: [RankedArtist] {
        var counts: [String: (name: String, plays: Int, artworkURL: URL?, artworkData: Data?)] = [:]
        for track in sourceTracks {
            let name = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name != "Unknown Artist", name != "Sur Music" else { continue }
            let plays = max(track.playCount, 1)
            let key = name.lowercased()
            if var existing = counts[key] {
                existing.plays += plays
                if existing.artworkURL == nil { existing.artworkURL = track.artworkURL }
                if existing.artworkData == nil { existing.artworkData = track.artworkData }
                counts[key] = existing
            } else {
                counts[key] = (name, plays, track.artworkURL, track.artworkData)
            }
        }
        return counts.map { key, val in
            RankedArtist(id: key, name: val.name, plays: val.plays, artworkURL: val.artworkURL, artworkData: val.artworkData)
        }
        .sorted { $0.plays > $1.plays }
    }

    private var topTracks: [Track] {
        sourceTracks
            .filter { $0.playCount > 0 || scope == .recent || scope == .favorites }
            .sorted {
                if $0.playCount != $1.playCount { return $0.playCount > $1.playCount }
                return ($0.lastPlayedAt ?? .distantPast) > ($1.lastPlayedAt ?? .distantPast)
            }
    }

    private struct RankedAlbum: Identifiable {
        let id: String
        let title: String
        let artist: String
        let plays: Int
        let artworkURL: URL?
        let artworkData: Data?
        let tracks: [Track]
    }

    private var topAlbums: [RankedAlbum] {
        var groups: [String: (title: String, artist: String, plays: Int, artworkURL: URL?, artworkData: Data?, tracks: [Track])] = [:]
        for track in sourceTracks {
            let album = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !album.isEmpty, album != "Sur Music", album != "Unknown Album" else { continue }
            let key = "\(album.lowercased())::\(track.artist.lowercased())"
            let plays = max(track.playCount, 1)
            if var existing = groups[key] {
                existing.plays += plays
                existing.tracks.append(track)
                groups[key] = existing
            } else {
                groups[key] = (album, track.artist, plays, track.artworkURL, track.artworkData, [track])
            }
        }
        return groups.map { key, val in
            RankedAlbum(id: key, title: val.title, artist: val.artist, plays: val.plays, artworkURL: val.artworkURL, artworkData: val.artworkData, tracks: val.tracks)
        }
        .sorted { $0.plays > $1.plays }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // Header + Scope Filter
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Listening Statistics")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                        Text("Your personal music profile across Sur Music")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    HStack(spacing: SurTokens.Spacing.xs) {
                        ForEach(StatsScope.allCases) { item in
                            SurPillChip(title: item.rawValue, isSelected: scope == item) {
                                withAnimation(SurTokens.Motion.transition) {
                                    scope = item
                                }
                            }
                        }
                    }
                }

                // Wrapped Summary Hero Card
                if !sourceTracks.isEmpty {
                    SurSurfaceCard(cornerRadius: SurTokens.Radius.hero, tint: ambientPalette.primary, padding: 20) {
                        HStack(spacing: 24) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("SUR WRAPPED · \(scope.rawValue.uppercased())")
                                    .font(SurTokens.TypeScale.badge)
                                    .tracking(1.0)
                                    .foregroundStyle(Color.appleMusicRed)
                                Text(formattedListeningTime)
                                    .font(.system(size: 38, weight: .bold, design: .rounded))
                                Text("Across \(totalPlays) plays and \(topArtists.count) artists")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if let leadArtist = topArtists.first {
                                HStack(spacing: 12) {
                                    ArtworkView(data: leadArtist.artworkData, artworkURL: leadArtist.artworkURL, cornerRadius: 24)
                                        .frame(width: 48, height: 48)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("#1 TOP ARTIST")
                                            .font(SurTokens.TypeScale.badge)
                                            .foregroundStyle(Color.appleMusicRed)
                                        Text(leadArtist.name)
                                            .font(.headline.weight(.bold))
                                            .lineLimit(1)
                                        Text("\(leadArtist.plays) plays")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(12)
                                .background(SurTokens.Colors.surfaceSubtle(.dark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                        }
                    }
                }

                // KPI Summary Cards
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4),
                    spacing: 14
                ) {
                    kpiCard(title: "Total Plays", value: "\(totalPlays)", icon: "headphones", accent: Color.appleMusicRed)
                    kpiCard(title: "Listening Time", value: formattedListeningTime, icon: "clock.fill", accent: .blue)
                    kpiCard(title: "Unique Artists", value: "\(topArtists.count)", icon: "person.2.fill", accent: .purple)
                    kpiCard(title: "Following", value: "\(library.followedArtists.count)", icon: "heart.fill", accent: .pink)
                }

                if sourceTracks.isEmpty {
                    SurEmptyState(
                        icon: "chart.bar.xaxis",
                        title: "No Listening Data Yet",
                        message: "Play songs in Sur Music to build your personal charts, top artists, and listening time."
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    if !topArtists.isEmpty {
                        SurSurfaceCard(cornerRadius: SurTokens.Radius.card, padding: 18) {
                            VStack(alignment: .leading, spacing: 12) {
                                SurSectionHeader(
                                    title: "Listening Breakdown",
                                    subtitle: "Top artists by play count",
                                    actionTitle: nil
                                )
                                Chart(topArtists.prefix(7)) { artist in
                                    BarMark(
                                        x: .value("Artist", artist.name),
                                        y: .value("Plays", artist.plays)
                                    )
                                    .foregroundStyle(Color.appleMusicRed.gradient)
                                    .cornerRadius(6)
                                }
                                .frame(height: 170)
                            }
                        }
                    }

                    // Two-column Top Artists & Top Tracks
                    HStack(alignment: .top, spacing: 20) {
                        topArtistsCard
                            .frame(maxWidth: .infinity)
                        topTracksCard
                            .frame(maxWidth: .infinity)
                    }

                    // Top Albums Carousel
                    if !topAlbums.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Albums")
                                .font(.title2.bold())

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(topAlbums.prefix(12)) { album in
                                        Button {
                                            if !album.tracks.isEmpty {
                                                player.playAll(tracks: album.tracks)
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 7) {
                                                ArtworkView(
                                                    data: album.artworkData,
                                                    artworkURL: album.artworkURL,
                                                    cornerRadius: 14,
                                                    shadowRadius: 8
                                                )
                                                .frame(width: 146, height: 146)

                                                Text(album.title)
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .lineLimit(1)

                                                Text("\(album.artist) · \(album.plays) plays")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: 146, alignment: .leading)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .padding(.bottom, 110)
        }
        .background {
            SurAmbientPaletteBackground(palette: ambientPalette)
        }
        .task(id: topTracks.first?.id) {
            ambientPalette = await SurArtworkPaletteCache.shared.palette(for: topTracks.first ?? player.currentTrack)
        }
    }

    private func kpiCard(title: String, value: String, icon: String, accent: Color) -> some View {
        ZStack(alignment: .topTrailing) {
            Circle()
                .fill(accent.opacity(0.18))
                .frame(width: 64, height: 64)
                .blur(radius: 18)
                .offset(x: 12, y: -12)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 32, height: 32)
                        .background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(accent.opacity(0.30), lineWidth: 0.7)
                        )
                    Spacer()
                }
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    private var topArtistsCard: some View {
        let maxPlays = max(1, topArtists.first?.plays ?? 1)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Top Artists", systemImage: "music.mic")
                    .font(.headline)
                Spacer()
                Text("\(topArtists.count) artists")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if topArtists.isEmpty {
                Text("Play songs to rank your favorite artists.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 12) {
                    ForEach(Array(topArtists.prefix(8).enumerated()), id: \.element.id) { idx, item in
                        Button {
                            let onlineArtist = library.followedArtists.first(where: {
                                $0.name.caseInsensitiveCompare(item.name) == .orderedSame
                            }) ?? LastWaveOnlineService.OnlineArtist(
                                id: item.name,
                                name: item.name,
                                subtitle: "Artist",
                                artworkURL: item.artworkURL
                            )
                            onSelectArtist?(onlineArtist)
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(idx < 3 ? Color.appleMusicRed : .secondary)
                                    .frame(width: 20, alignment: .trailing)

                                ArtworkView(
                                    data: item.artworkData,
                                    artworkURL: item.artworkURL,
                                    cornerRadius: 19,
                                    shadowRadius: 4
                                )
                                .frame(width: 38, height: 38)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(item.name)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(item.plays) plays")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }

                                    GeometryReader { barGeo in
                                        let ratio = CGFloat(item.plays) / CGFloat(maxPlays)
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.primary.opacity(0.08))
                                            Capsule()
                                                .fill(Color.appleMusicRed.gradient)
                                                .frame(width: max(8, barGeo.size.width * ratio))
                                        }
                                    }
                                    .frame(height: 5)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var topTracksCard: some View {
        let maxPlays = max(1, topTracks.first.map { max($0.playCount, 1) } ?? 1)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Top Tracks", systemImage: "flame.fill")
                    .font(.headline)
                Spacer()
                if !topTracks.isEmpty {
                    Button("Play Top") {
                        player.playAll(tracks: Array(topTracks.prefix(20)))
                    }
                    .buttonStyle(.link)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.appleMusicRed)
                }
            }

            if topTracks.isEmpty {
                Text("Play songs to rank your top tracks.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 12) {
                    ForEach(Array(topTracks.prefix(8).enumerated()), id: \.element.id) { idx, track in
                        let plays = max(track.playCount, 1)
                        Button {
                            player.play(track: track, in: topTracks)
                        } label: {
                            HStack(spacing: 12) {
                                Text("\(idx + 1)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(idx < 3 ? Color.appleMusicRed : .secondary)
                                    .frame(width: 20, alignment: .trailing)

                                ArtworkView(
                                    data: track.artworkData,
                                    artworkURL: track.artworkURL,
                                    cornerRadius: 8,
                                    shadowRadius: 4
                                )
                                .frame(width: 38, height: 38)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(track.title)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(plays) plays")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }

                                    HStack(spacing: 8) {
                                        Text(track.artist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .frame(maxWidth: 110, alignment: .leading)

                                        GeometryReader { barGeo in
                                            let ratio = CGFloat(plays) / CGFloat(maxPlays)
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(Color.primary.opacity(0.08))
                                                Capsule()
                                                    .fill(Color.appleMusicRed.gradient)
                                                    .frame(width: max(8, barGeo.size.width * ratio))
                                            }
                                        }
                                        .frame(height: 5)
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
