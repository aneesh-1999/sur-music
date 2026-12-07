import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Sur Music Settings view styled in iOS 26/27 Liquid Glass cards.
struct SettingsView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    @Bindable var preferences: AppPreferences

    @State private var storageSummary: (count: Int, formattedSize: String) = (0, "0 KB")
    @State private var showClearDownloadsAlert = false
    @State private var statusBanner: String?

    private let speeds: [Float] = [0.75, 1.0, 1.25, 1.5]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text("Settings")
                        .font(.system(size: 32, weight: .bold))
                    Spacer()
                    if let statusBanner {
                        Text(statusBanner)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.appleMusicRed)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .liquidGlass(in: Capsule())
                            .transition(.opacity)
                    }
                }

                // 0. Appearance & Themes
                SettingsCard(title: "Appearance", icon: "paintbrush.fill") {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Background & Theme")
                                .font(.system(size: 14, weight: .semibold))
                            HStack(spacing: 8) {
                                ForEach(AppSurfaceStyle.allCases) { style in
                                    let isSelected = preferences.surfaceStyle == style
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            preferences.surfaceStyle = style
                                        }
                                    } label: {
                                        HStack(spacing: 7) {
                                            Circle()
                                                .fill(style.previewColor)
                                                .frame(width: 14, height: 14)
                                                .overlay(
                                                    Circle().stroke(.white.opacity(0.35), lineWidth: 0.8)
                                                )
                                            Text(style.rawValue)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(isSelected ? .white : .primary)
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().opacity(0.4)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("App Accent Color")
                                .font(.system(size: 14, weight: .semibold))
                            HStack(spacing: 10) {
                                ForEach(AccentTheme.allCases) { theme in
                                    let isSelected = preferences.accentTheme == theme
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            preferences.accentTheme = theme
                                        }
                                    } label: {
                                        HStack(spacing: 7) {
                                            Circle()
                                                .fill(theme.color.gradient)
                                                .frame(width: 14, height: 14)
                                                .overlay(
                                                    Circle().stroke(.white.opacity(0.45), lineWidth: 0.8)
                                                )
                                            Text(theme.rawValue)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(isSelected ? .white : .primary)
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? theme.color : Color.primary.opacity(0.08))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // 1. Playback
                SettingsCard(title: "Playback", icon: "play.circle.fill") {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Playback Speed")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Adjust audio playback tempo for songs and mixes")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach(speeds, id: \.self) { speed in
                                    let selected = abs(player.playbackRate - speed) < 0.01
                                    Button {
                                        player.playbackRate = speed
                                    } label: {
                                        Text(String(format: "%.2g×", speed))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(selected ? .white : .primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(
                                                Capsule()
                                                    .fill(selected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().opacity(0.4)

                        Toggle(isOn: $player.autoPlayRelated) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Autoplay Similar Songs")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Automatically queue related tracks when your queue ends")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)

                        Divider().opacity(0.4)

                        Toggle(isOn: $preferences.animatedCanvasEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Animated Canvas & Motion Artwork")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Looping motion album and artist artwork in Now Playing & Artist pages")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Music Video Quality")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Default resolution when watching synced music videos")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach(VideoQualityPreference.allCases, id: \.self) { quality in
                                    let selected = preferences.preferredVideoQuality == quality
                                    Button {
                                        preferences.preferredVideoQuality = quality
                                    } label: {
                                        Text(quality.rawValue)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(selected ? .white : .primary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(
                                                Capsule()
                                                    .fill(selected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Crossfade")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Smoothly overlap track endings into the next song")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach([0.0, 2.0, 3.0, 5.0, 8.0], id: \.self) { secs in
                                    let selected = abs(preferences.crossfadeSeconds - secs) < 0.1
                                    Button {
                                        preferences.crossfadeSeconds = secs
                                    } label: {
                                        Text(secs == 0 ? "Off" : "\(Int(secs))s")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(selected ? .white : .primary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(
                                                Capsule()
                                                    .fill(selected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // 2. Equalizer & Headphone AutoEQ
                SettingsCard(title: "Equalizer & Headphone AutoEQ", icon: "slider.vertical.3") {
                    EqualizerView(compact: false)
                }

                // 3. Lyrics
                SettingsCard(title: "Lyrics", icon: "quote.bubble.fill") {
                    VStack(alignment: .leading, spacing: 16) {
                        Toggle(isOn: $preferences.lyricsAutoScroll) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Auto-Scroll Synced Lyrics")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Keep the active lyric line centered during playback")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Lyric Text Size")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Scale synced lyrics typography in the panel and Now Playing")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach(LyricsFontScale.allCases, id: \.self) { scale in
                                    let selected = preferences.lyricsFontSize == scale
                                    Button {
                                        preferences.lyricsFontSize = scale
                                    } label: {
                                        Text(scale.rawValue)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(selected ? .white : .primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(
                                                Capsule()
                                                    .fill(selected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Lyrics Cache")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Clear cached lyrics to re-fetch fresh synced timestamps")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                Task {
                                    await LyricsService.shared.clearCache()
                                    showBanner("Lyrics cache cleared")
                                }
                            } label: {
                                Text("Clear Cache")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 3. Downloads & Storage
                SettingsCard(title: "Downloads & Storage", icon: "arrow.down.circle.fill") {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Offline Music Storage")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("\(storageSummary.count) \(storageSummary.count == 1 ? "song" : "songs") downloaded · \(storageSummary.formattedSize)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                library.openDownloadsFolder()
                            } label: {
                                Label("Open Folder", systemImage: "folder")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)

                            Button {
                                showClearDownloadsAlert = true
                            } label: {
                                Text("Clear Downloads")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(storageSummary.count == 0)
                        }
                    }
                }

                // 4. Library & History
                SettingsCard(title: "Library & History", icon: "music.note.house.fill") {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            StatPill(label: "Tracks", value: "\(library.tracks.count)")
                            StatPill(label: "Albums", value: "\(library.albums.count)")
                            StatPill(label: "Playlists", value: "\(library.playlists.count)")
                            StatPill(label: "Recently Played", value: "\(library.recentlyPlayed.count)")
                        }

                        Divider().opacity(0.4)

                        HStack(spacing: 10) {
                            Button {
                                library.promptAndImportFolder()
                            } label: {
                                Label("Add Music Folder...", systemImage: "folder.badge.plus")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.appleMusicRed.gradient, in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                library.clearRecentlyPlayed()
                                showBanner("Recently Played cleared")
                            } label: {
                                Text("Clear Recently Played")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(library.recentlyPlayed.isEmpty)

                            Button {
                                library.clearRecentSearches()
                                showBanner("Search history cleared")
                            } label: {
                                Text("Clear Search History")
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(library.recentSearches.isEmpty)
                        }
                    }
                }

                // 5. Profile, Backup & Restore
                SettingsCard(title: "Profile & Backup", icon: "externaldrive.fill.badge.icloud") {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Display Name")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Used to personalize your Home greeting")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            TextField("What should we call you?", text: $preferences.userDisplayName)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 210)
                        }

                        Divider().opacity(0.4)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Backup includes favorites, followed artists, playlists, listening stats & settings — without downloaded audio files.")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button {
                                    exportBackup()
                                } label: {
                                    Label("Export Backup…", systemImage: "square.and.arrow.up")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(Color.appleMusicRed.gradient, in: Capsule())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    restoreBackup()
                                } label: {
                                    Label("Restore Backup…", systemImage: "arrow.down.doc")
                                        .font(.system(size: 12, weight: .semibold))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .liquidGlass(in: Capsule(), interactive: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // 6. About Sur Music
                SettingsCard(title: "About Sur Music", icon: "sparkles") {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.appleMusicRed.gradient)
                                .frame(width: 48, height: 48)
                            Image(systemName: "music.note")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Sur Music for macOS")
                                .font(.system(size: 15, weight: .bold))
                            Text("Version 1.0 · Native SwiftUI & Liquid Glass Audio Player")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
            }
            .padding(28)
        }
        .onAppear {
            storageSummary = library.downloadedStorageSummary()
        }
        .alert("Clear All Downloads?", isPresented: $showClearDownloadsAlert) {
            Button("Clear", role: .destructive) {
                library.clearAllDownloads()
                storageSummary = library.downloadedStorageSummary()
                showBanner("Offline downloads cleared")
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This removes downloaded M4A files from your Mac. You can re-download them anytime.")
        }
    }

    private func exportBackup() {
        do {
            let data = try library.exportBackupData(preferences: preferences)
            let panel = NSSavePanel()
            panel.title = "Export Sur Music Backup"
            panel.allowedContentTypes = [.json, UTType(filenameExtension: "surmusicbackup") ?? .json]
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd"
            panel.nameFieldStringValue = "SurMusic-Backup-\(formatter.string(from: Date())).surmusicbackup"
            panel.begin { response in
                guard response == .OK, let dest = panel.url else { return }
                Task { @MainActor in
                    do {
                        try data.write(to: dest, options: .atomic)
                        showBanner("Backup exported!")
                    } catch {
                        showBanner("Export failed: \(error.localizedDescription)")
                    }
                }
            }
        } catch {
            showBanner("Export failed: \(error.localizedDescription)")
        }
    }

    private func restoreBackup() {
        let panel = NSOpenPanel()
        panel.title = "Restore Sur Music Backup"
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
                    showBanner("Restored \(summary.trackCount) songs, \(summary.followedArtistCount) followed artists")
                } catch {
                    showBanner("Restore failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func showBanner(_ message: String) {
        withAnimation { statusBanner = message }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            await MainActor.run {
                withAnimation { statusBanner = nil }
            }
        }
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.appleMusicRed)
                Text(title)
                    .font(.title3.bold())
            }

            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct StatPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
