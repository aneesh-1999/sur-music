import SwiftUI

/// Modern Liquid Glass Favorites view matching Sur Music's visual design language.
struct FavoritesView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    var onOpenArtist: ((Track) -> Void)? = nil

    @State private var filterText = ""
    @State private var hoveredTrackID: UUID?

    private var allFavorites: [Track] {
        library.tracks.filter(\.isFavorite)
    }

    private var filteredFavorites: [Track] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allFavorites }
        return allFavorites.filter {
            $0.title.lowercased().contains(q)
            || $0.artist.lowercased().contains(q)
            || $0.album.lowercased().contains(q)
        }
    }

    private var totalDurationText: String {
        let secs = allFavorites.reduce(0.0) { $0 + max($1.duration, 0) }
        let mins = Int((secs / 60).rounded())
        let hrs = mins / 60
        let rem = mins % 60
        if hrs > 0 { return "\(hrs)h \(rem)m" }
        return "\(mins)m"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Hero Liquid Glass Header
                heroBanner

                if allFavorites.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "heart.slash")
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundStyle(Color.appleMusicRed.opacity(0.85))
                        Text("No Favorite Songs Yet")
                            .font(.title3.bold())
                        Text("Tap the heart icon on any song in Home, Search, Artist pages, or Now Playing to save it here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    }
                    .frame(maxWidth: .infinity, minHeight: 280)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else if filteredFavorites.isEmpty {
                    ContentUnavailableView.search(text: filterText)
                        .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    // Track List inside Liquid Glass Container
                    LazyVStack(spacing: 4) {
                        ForEach(Array(filteredFavorites.enumerated()), id: \.element.id) { index, track in
                            favoriteRow(index: index, track: track)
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
    }

    private var heroBanner: some View {
        ZStack(alignment: .leading) {
            if let lead = allFavorites.first {
                ArtworkView(data: lead.artworkData, artworkURL: lead.artworkURL, cornerRadius: 0)
                    .frame(height: 204)
                    .blur(radius: 52)
                    .saturation(1.55)
                    .scaleEffect(1.18)
                    .overlay(
                        LinearGradient(
                            colors: [.black.opacity(0.32), .black.opacity(0.76)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            } else {
                LinearGradient(
                    colors: [Color.appleMusicRed.opacity(0.45), Color.black.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(height: 204)
            }

            HStack(spacing: 22) {
                // Hero Artwork / Heart Emblem
                ZStack(alignment: .bottomTrailing) {
                    if let lead = allFavorites.first {
                        ArtworkView(data: lead.artworkData, artworkURL: lead.artworkURL, cornerRadius: 18, shadowRadius: 14)
                            .frame(width: 140, height: 140)
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.appleMusicRed.gradient)
                            .frame(width: 140, height: 140)
                            .overlay(
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 52, weight: .bold))
                                    .foregroundStyle(.white)
                            )
                    }

                    if !allFavorites.isEmpty {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Color.appleMusicRed.gradient, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                            .offset(x: 6, y: 6)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("COLLECTION")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.78))
                        .tracking(1.1)

                    Text("Favorite Songs")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(allFavorites.isEmpty
                         ? "Your personal favorites playlist"
                         : "\(allFavorites.count) \(allFavorites.count == 1 ? "song" : "songs") · \(totalDurationText)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.78))

                    HStack(spacing: 10) {
                        Button {
                            if !filteredFavorites.isEmpty {
                                player.playAll(tracks: filteredFavorites, shuffled: false)
                            }
                        } label: {
                            Label("Play All", systemImage: "play.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 8)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(filteredFavorites.isEmpty)

                        Button {
                            if !filteredFavorites.isEmpty {
                                player.playAll(tracks: filteredFavorites, shuffled: true)
                            }
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .liquidGlass(in: Capsule(), interactive: true)
                        }
                        .buttonStyle(.plain)
                        .disabled(filteredFavorites.isEmpty)

                        if !allFavorites.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.7))
                                TextField("Filter favorites...", text: $filterText)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.white)
                                    .frame(width: 150)
                                if !filterText.isEmpty {
                                    Button {
                                        filterText = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.white.opacity(0.65))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .liquidGlass(in: Capsule())
                        }
                    }
                    .padding(.top, 4)
                }

                Spacer(minLength: 0)
            }
            .padding(24)
        }
        .frame(height: 204)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
    }

    private func favoriteRow(index: Int, track: Track) -> some View {
        let isCurrent = player.currentTrack?.id == track.id
            || (player.currentTrack?.videoId != nil && player.currentTrack?.videoId == track.videoId)
        let isHovered = hoveredTrackID == track.id
        let isDownloading = track.videoId.map { library.activeDownloads.contains($0) } ?? false

        return HStack(spacing: 14) {
            Group {
                if isCurrent && player.isPlaying {
                    MusicWaveformBars(barCount: 3, width: 2.5, maxHeight: 14)
                } else {
                    Text("\(index + 1)")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isCurrent ? Color.appleMusicRed : .secondary)
                }
            }
            .frame(width: 24, alignment: .center)

            ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 9, shadowRadius: 4)
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 13.5, weight: isCurrent ? .bold : .semibold))
                    .foregroundStyle(isCurrent ? Color.appleMusicRed : .primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Button {
                        onOpenArtist?(track)
                    } label: {
                        Text(track.artist)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)

                    if !track.album.isEmpty && track.album != "Sur Music" && track.album != "Unknown Album" {
                        Text("· \(track.album)")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

            if track.isOnline {
                Button {
                    Task { await library.downloadTrack(track) }
                } label: {
                    if isDownloading {
                        MusicWaveformBars(barCount: 3, width: 2, maxHeight: 12)
                            .frame(width: 22)
                    } else {
                        Image(systemName: track.isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                            .font(.system(size: 14))
                            .foregroundStyle(track.isDownloaded ? Color.appleMusicRed : .secondary)
                    }
                }
                .buttonStyle(.plain)
                .help(track.isDownloaded ? "Downloaded" : "Download for Offline")
            }

            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                    library.toggleFavorite(trackID: track.id)
                }
            } label: {
                Image(systemName: "heart.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.appleMusicRed)
            }
            .buttonStyle(.plain)
            .help("Remove from Favorites")

            Text(track.formattedDuration)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isCurrent ? Color.appleMusicRed.opacity(0.12) : (isHovered ? Color.primary.opacity(0.06) : Color.clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { hoveredTrackID = $0 ? track.id : (hoveredTrackID == track.id ? nil : hoveredTrackID) }
        .onTapGesture {
            player.play(track: track, in: filteredFavorites)
        }
        .contextMenu {
            OnlineTrackContextMenu(track: track, contextTracks: filteredFavorites, player: player, library: library)
        }
    }
}
