import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// First-install welcome screen asking what to call the user and whether to start fresh or restore from a backup.
struct OnboardingOverlayView: View {
    @Bindable var library: MusicLibraryStore
    @Bindable var preferences: AppPreferences

    @State private var nameInput: String = ""
    @State private var errorMessage: String?
    @State private var restoredSummary: MusicLibraryStore.RestoreSummary?

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.45))
                .ignoresSafeArea()

            VStack(spacing: 22) {
                SurMusicLogoMark(size: 62)

                VStack(spacing: 6) {
                    Text("Welcome to Sur Music")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("Your personal macOS music player with synced lyrics, spatial EQ, and animated canvas.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("What should we call you?")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    TextField("Enter your name (optional)", text: $nameInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 14))
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                if let summary = restoredSummary {
                    VStack(spacing: 10) {
                        Label("Backup Restored!", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.green)
                        Text("\(summary.trackCount) songs · \(summary.playlistCount) playlists · \(summary.followedArtistCount) followed artists")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if summary.pendingDownloadCount > 0 {
                            Text("\(summary.pendingDownloadCount) previously downloaded songs are ready for 1-tap download in Downloaded.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }

                        Button {
                            completeOnboarding()
                        } label: {
                            Text("Continue to Sur Music")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    HStack(spacing: 12) {
                        Button {
                            restoreFromBackup()
                        } label: {
                            Label("Restore Backup…", systemImage: "arrow.down.doc.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            completeOnboarding()
                        } label: {
                            Label("Start Fresh", systemImage: "sparkles")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.appleMusicRed.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(28)
            .frame(width: 440)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.42), radius: 32, y: 14)
        }
        .onAppear {
            nameInput = preferences.userDisplayName
        }
    }

    private func completeOnboarding() {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            preferences.userDisplayName = trimmed
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            preferences.hasCompletedOnboarding = true
        }
    }

    private func restoreFromBackup() {
        let panel = NSOpenPanel()
        panel.title = "Select Sur Music Backup"
        panel.allowedContentTypes = [.json, UTType(filenameExtension: "surmusicbackup") ?? .json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let data = try Data(contentsOf: url)
                    let summary = try library.restoreBackupData(data, preferences: preferences)
                    if nameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       !summary.restoredUserName.isEmpty {
                        nameInput = summary.restoredUserName
                    }
                    errorMessage = nil
                    restoredSummary = summary
                } catch {
                    errorMessage = "Could not restore backup: \(error.localizedDescription)"
                }
            }
        }
    }
}

/// Downloaded tab combining locally downloaded songs and restored tracks ready for 1-tap re-download, styled in Liquid Glass.
struct DownloadedLibraryView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    @Binding var searchText: String

    @State private var hoveredTrackID: UUID?

    private var downloaded: [Track] {
        library.filteredTracks(query: searchText).filter { $0.isOnline && $0.isDownloaded }
    }

    private var pendingRedownload: [Track] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = library.pendingRedownloadTracks
        guard !query.isEmpty else { return list }
        return list.filter {
            $0.title.lowercased().contains(query) || $0.artist.lowercased().contains(query)
        }
    }

    private var storageText: String {
        let summary = library.downloadedStorageSummary()
        return summary.count > 0 ? summary.formattedSize : "0 MB"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                downloadedHeroBanner

                if !pendingRedownload.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Restored — Tap to Download")
                                    .font(.title3.bold())
                                Text("Songs from your backup ready to re-download for offline listening")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                let toFetch = pendingRedownload
                                Task {
                                    for track in toFetch {
                                        await library.downloadTrack(track)
                                    }
                                }
                            } label: {
                                Label("Download All (\(pendingRedownload.count))", systemImage: "arrow.down.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        LazyVStack(spacing: 4) {
                            ForEach(pendingRedownload) { track in
                                let isDownloading = track.videoId.map { library.activeDownloads.contains($0) } ?? false
                                HStack(spacing: 12) {
                                    ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 9, shadowRadius: 4)
                                        .frame(width: 44, height: 44)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(track.title)
                                            .font(.system(size: 13.5, weight: .semibold))
                                            .lineLimit(1)
                                        Text(track.artist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    Button {
                                        Task { await library.downloadTrack(track) }
                                    } label: {
                                        if isDownloading {
                                            MusicWaveformBars(barCount: 3, width: 2.5, maxHeight: 14)
                                                .frame(width: 82)
                                        } else {
                                            Label("Download", systemImage: "arrow.down.circle.fill")
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(Color.appleMusicRed)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(Color.appleMusicRed.opacity(0.14), in: Capsule())
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isDownloading)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if !isDownloading {
                                        Task { await library.downloadTrack(track) }
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                }

                if downloaded.isEmpty && pendingRedownload.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 38, weight: .semibold))
                            .foregroundStyle(Color.appleMusicRed.opacity(0.85))
                        Text("No Downloaded Songs")
                            .font(.title3.bold())
                        Text("Download songs from Home, Search, Favorites, or Artist pages for offline playback.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else if !downloaded.isEmpty {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(downloaded.enumerated()), id: \.element.id) { index, track in
                            downloadedRow(index: index, track: track)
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

    private var downloadedHeroBanner: some View {
        ZStack(alignment: .leading) {
            if let lead = downloaded.first ?? pendingRedownload.first {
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
                    colors: [Color.appleMusicRed.opacity(0.42), Color.black.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(height: 204)
            }

            HStack(spacing: 22) {
                ZStack(alignment: .bottomTrailing) {
                    if let lead = downloaded.first ?? pendingRedownload.first {
                        ArtworkView(data: lead.artworkData, artworkURL: lead.artworkURL, cornerRadius: 18, shadowRadius: 14)
                            .frame(width: 140, height: 140)
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.appleMusicRed.gradient)
                            .frame(width: 140, height: 140)
                            .overlay(
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 52, weight: .bold))
                                    .foregroundStyle(.white)
                            )
                    }

                    if !(downloaded.isEmpty && pendingRedownload.isEmpty) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Color.appleMusicRed.gradient, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                            .offset(x: 6, y: 6)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("OFFLINE LIBRARY")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white.opacity(0.78))
                        .tracking(1.1)

                    Text("Downloaded")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text("\(downloaded.count) \(downloaded.count == 1 ? "song" : "songs") offline · \(storageText)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.78))

                    HStack(spacing: 10) {
                        Button {
                            if !downloaded.isEmpty {
                                player.playAll(tracks: downloaded, shuffled: false)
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
                        .disabled(downloaded.isEmpty)

                        Button {
                            if !downloaded.isEmpty {
                                player.playAll(tracks: downloaded, shuffled: true)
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
                        .disabled(downloaded.isEmpty)

                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.7))
                            TextField("Filter downloads...", text: $searchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white)
                                .frame(width: 150)
                            if !searchText.isEmpty {
                                Button {
                                    searchText = ""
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

    private func downloadedRow(index: Int, track: Track) -> some View {
        let isCurrent = player.currentTrack?.id == track.id
            || (player.currentTrack?.videoId != nil && player.currentTrack?.videoId == track.videoId)
        let isHovered = hoveredTrackID == track.id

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
                Text(track.artist)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                library.toggleFavorite(trackID: track.id)
            } label: {
                Image(systemName: track.isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 14))
                    .foregroundStyle(track.isFavorite ? Color.appleMusicRed : .secondary)
            }
            .buttonStyle(.plain)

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
            player.play(track: track, in: downloaded)
        }
        .contextMenu {
            OnlineTrackContextMenu(track: track, contextTracks: downloaded, player: player, library: library)
        }
    }
}
