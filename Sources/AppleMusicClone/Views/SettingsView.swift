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
    @State private var updater = AppUpdaterService.shared
    @State private var accountSync = AccountSyncService.shared
    @State private var loginProvider: AccountSyncService.Provider?
    @State private var audioOutput = CoreAudioOutputManager.shared
    @State private var ambientPalette: SurArtworkPalette = .fallback
    @State private var searchQuery = ""

    private func matchesSearch(_ keywords: String) -> Bool {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return true }
        return keywords.localizedCaseInsensitiveContains(q)
    }

    private let speeds: [Float] = [0.75, 1.0, 1.25, 1.5]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 14) {
                    SurPageHeader(kicker: "Account & Preferences", title: "Settings")
                    Spacer()
                    TextField("Search settings...", text: $searchQuery)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 240)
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

                // Account & Library Summary Hero Card
                SurSurfaceCard(cornerRadius: SurTokens.Radius.hero, tint: ambientPalette.primary, padding: 20) {
                    HStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(Color.appleMusicRed.gradient)
                                .frame(width: 56, height: 56)
                            Text(String((preferences.userDisplayName.isEmpty ? "S" : preferences.userDisplayName).prefix(1)).uppercased())
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(preferences.userDisplayName.isEmpty ? "Sur Music Listener" : preferences.userDisplayName)
                                .font(.title3.weight(.bold))
                            Text("macOS · \(preferences.surfaceStyle.rawValue) · \(preferences.accentTheme.rawValue)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        HStack(spacing: 12) {
                            StatPill(label: "Songs", value: "\(library.tracks.count)")
                            StatPill(label: "Playlists", value: "\(library.playlists.count)")
                            StatPill(label: "Favorites", value: "\(library.tracks.filter(\.isFavorite).count)")
                        }
                    }
                }

                // 0. Appearance & Themes
                if matchesSearch("appearance background theme accent color zoom ui scale mini player") {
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
                                            Text(style.displayName)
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
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("App Icon")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("Updates the Dock icon while Sur Music is running. Apply to the app file to persist in Finder after quitting.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }

                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 76, maximum: 92), spacing: 12)],
                                spacing: 12
                            ) {
                                ForEach(MacAppIcon.allCases) { icon in
                                    let isSelected = preferences.selectedAppIcon == icon
                                    Button {
                                        preferences.selectedAppIcon = icon
                                        showBanner("Dock icon set to \(icon.displayName)")
                                    } label: {
                                        VStack(spacing: 6) {
                                            ZStack(alignment: .topTrailing) {
                                                if let nsImage = preferences.appIconImage(for: icon) {
                                                    Image(nsImage: nsImage)
                                                        .resizable()
                                                        .aspectRatio(contentMode: .fit)
                                                        .frame(width: 56, height: 56)
                                                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                                } else {
                                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                        .fill(Color.primary.opacity(0.1))
                                                        .frame(width: 56, height: 56)
                                                }

                                                if isSelected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.system(size: 14, weight: .bold))
                                                        .foregroundStyle(.white, Color.appleMusicRed)
                                                        .offset(x: 4, y: -4)
                                                }
                                            }
                                            Text(icon.displayName)
                                                .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                                                .foregroundStyle(isSelected ? .primary : .secondary)
                                                .lineLimit(1)
                                        }
                                        .padding(6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .fill(isSelected ? Color.appleMusicRed.opacity(0.12) : .clear)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .strokeBorder(isSelected ? Color.appleMusicRed.opacity(0.6) : .clear, lineWidth: 1.2)
                                                )
                                        )
                                    }
                                    .buttonStyle(SurPressScaleButtonStyle())
                                }
                            }

                            HStack(spacing: 10) {
                                Button("Apply to App File") {
                                    let ok = preferences.applyIconToAppBundle(preferences.selectedAppIcon)
                                    showBanner(ok ? "Applied icon to Sur Music.app" : "Run from Sur Music.app to apply file icon")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button("Reset to Default") {
                                    let ok = preferences.resetAppBundleIcon()
                                    showBanner(ok ? "Reset app icon to Black & White default" : "Dock icon reset to Black & White")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        Divider().opacity(0.4)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("App Accent Color")
                                .font(.system(size: 14, weight: .semibold))
                            ScrollView(.horizontal, showsIndicators: false) {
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

                        Divider().opacity(0.4)

                        Toggle(isOn: $preferences.artworkThemingEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Artwork-Based Theming")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Tint window backgrounds from the active track's artwork")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(Color.appleMusicRed)

                        Divider().opacity(0.4)

                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("UI Zoom & Scaling (\(Int((preferences.uiScale * 100).rounded()))%)")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Scale the entire Sur Music interface from 85% to 125%")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Slider(value: $preferences.uiScale, in: 0.85...1.25, step: 0.05)
                                .tint(Color.appleMusicRed)
                                .frame(width: 170)
                            if abs(preferences.uiScale - 1.0) > 0.01 {
                                Button("Reset") {
                                    preferences.uiScale = 1.0
                                }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.plain)
                                .foregroundStyle(Color.appleMusicRed)
                            }
                        }

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Mini-Player Layout")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Switch between Full Bar, Compact pill, or Artwork-only mode")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                ForEach(MiniPlayerLayout.allCases) { layout in
                                    let selected = preferences.miniPlayerLayout == layout
                                    Button(layout.rawValue) {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                            preferences.miniPlayerLayout = layout
                                        }
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(selected ? .white : .primary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(selected ? Color.appleMusicRed : Color.primary.opacity(0.08))
                                    )
                                    .contentShape(Capsule())
                                    .buttonStyle(.plain)
                                }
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

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pitch Shift (\(player.pitchSemitones == 0 ? "0" : String(format: "%+.0f", player.pitchSemitones)) st)")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Independent pitch control for local and downloaded tracks (AVAudioUnitTimePitch)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Slider(value: $player.pitchSemitones, in: -6...6, step: 1)
                                .frame(width: 160)
                                .tint(Color.appleMusicRed)
                            if abs(player.pitchSemitones) > 0.1 {
                                Button("Reset") { player.pitchSemitones = 0 }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.appleMusicRed)
                                    .buttonStyle(.plain)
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

                        Toggle(isOn: $preferences.normalizeVolume) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Loudness Normalization")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Balance volume levels across 320k AAC and YouTube streams in real time")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)
                        .onChange(of: preferences.normalizeVolume) { _, newValue in
                            EqualizerEngine.shared.normalizeEnabled = newValue
                        }

                        Divider().opacity(0.4)

                        Toggle(isOn: $preferences.skipSilenceEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Skip Silence")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Automatically skip silent track intros and trailing silence")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Playback Diagnostics")
                                    .font(.system(size: 14, weight: .semibold))
                                let reportCount = PlaybackDiagnosticsStore.shared.recentReports.count
                                Text(reportCount == 0
                                     ? "Per-song stream attempt logs will appear here once you play a track"
                                     : "\(reportCount) recent track attempt log\(reportCount == 1 ? "" : "s") recorded (no cookies or tokens included)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                let text = PlaybackDiagnosticsStore.shared.formattedReport(platform: "macOS")
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(text, forType: .string)
                                withAnimation {
                                    statusBanner = "Playback diagnostics copied"
                                }
                                Task { @MainActor in
                                    try? await Task.sleep(nanoseconds: 2_200_000_000)
                                    withAnimation { statusBanner = nil }
                                }
                            } label: {
                                Label("Copy playback diagnostics", systemImage: "doc.on.doc")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.appleMusicRed, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Divider().opacity(0.4)

                        Toggle(isOn: $preferences.discordPresenceEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Discord Rich Presence")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Display your currently playing song and artwork on Discord")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)
                        .onChange(of: preferences.discordPresenceEnabled) { _, newValue in
                            if !newValue {
                                DiscordRPCService.shared.clear()
                            } else {
                                DiscordRPCService.shared.update(
                                    track: player.currentTrack,
                                    isPlaying: player.isPlaying,
                                    currentTime: player.currentTime,
                                    duration: player.duration
                                )
                            }
                        }

                        if preferences.discordPresenceEnabled {
                            HStack(spacing: 10) {
                                Text("Discord App ID")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                TextField("Optional: paste your 'Sur Music' App ID", text: $preferences.discordClientID)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12, design: .monospaced))
                                    .frame(maxWidth: 260)
                                    .onSubmit {
                                        DiscordRPCService.shared.update(
                                            track: player.currentTrack,
                                            isPlaying: player.isPlaying,
                                            currentTime: player.currentTime,
                                            duration: player.duration
                                        )
                                    }
                                Link("Create App", destination: URL(string: "https://discord.com/developers/applications")!)
                                    .font(.caption.weight(.semibold))
                            }
                        }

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

                        Toggle(isOn: $preferences.jiosaavnEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("JioSaavn 320 kbps Streaming")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Play songs from JioSaavn at 320 kbps before falling back to YouTube Music")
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

                        Divider().opacity(0.4)

                        Toggle(isOn: $preferences.automixEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Smart Automix")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Monitor outro energy and blend smoothly with an S-curve dual-player transition")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)
                    }
                }

                // 2. Equalizer & Headphone AutoEQ
                SettingsCard(title: "Equalizer & Headphone AutoEQ", icon: "slider.vertical.3") {
                    VStack(alignment: .leading, spacing: 18) {
                        EqualizerView(compact: false)

                        Divider().opacity(0.4)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Output Device & Sample Rate (CoreAudio)")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("Select hardware DAC output and nominal sample rate for near bit-perfect playback")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Refresh") {
                                    audioOutput.refresh()
                                }
                                .buttonStyle(.link)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.appleMusicRed)
                            }

                            if !audioOutput.devices.isEmpty {
                                HStack(spacing: 12) {
                                    Picker("Output Device", selection: Binding(
                                        get: { audioOutput.defaultDeviceID },
                                        set: { audioOutput.selectOutputDevice($0) }
                                    )) {
                                        ForEach(audioOutput.devices) { dev in
                                            Text(dev.name).tag(dev.id)
                                        }
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: 280)

                                    if let active = audioOutput.currentDevice {
                                        Picker("Sample Rate", selection: Binding(
                                            get: { active.currentSampleRate },
                                            set: { audioOutput.setSampleRate($0, for: active.id) }
                                        )) {
                                            ForEach(active.supportedSampleRates, id: \.self) { rate in
                                                Text(audioOutput.formatRate(rate)).tag(rate)
                                            }
                                        }
                                        .labelsHidden()
                                        .frame(width: 120)
                                    }
                                }
                            }

                            if let msg = audioOutput.statusMessage {
                                Text(msg)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                // 3. Lyrics
                SettingsCard(title: "Lyrics", icon: "quote.bubble.fill") {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Global Timing Correction")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Default look-ahead offset applied to synced lyrics (default +180 ms)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Stepper(
                                "\(Int(preferences.lyricsBaseCorrectionMs.rounded())) ms",
                                value: $preferences.lyricsBaseCorrectionMs,
                                in: -1000...1000,
                                step: 20
                            )
                            .frame(width: 170)
                        }

                        Divider().opacity(0.4)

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

                        Toggle(isOn: $preferences.lyricsWordByWord) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Word-by-Word Karaoke")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Highlight each word progressively as the line is sung")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .tint(Color.appleMusicRed)

                        Divider().opacity(0.4)

                        Toggle(isOn: $preferences.lyricsRomanizeEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Romanize Non-Latin Lyrics")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Show Latin pronunciation under Hindi, Japanese, Korean, and Arabic lyrics")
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

                            Button {
                                URLCache.shared.removeAllCachedResponses()
                                showBanner("Artwork & network cache cleared")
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

                // 3.5 Connected Accounts & Bidirectional Sync
                SettingsCard(title: "Connected Accounts & Sync", icon: "person.2.wave.2.fill") {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("YouTube Music (Optional)")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(accountSync.ytMusicConnected
                                     ? "Connected · Cookies stored in Apple Keychain; unlocks age-restricted & Premium audio plus library sync"
                                     : "Optional sign-in for age-restricted songs, Premium audio, and library sync. Cookies are stored only in Apple Keychain (never UserDefaults) and sent solely to youtube.com / music.youtube.com.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if accountSync.ytMusicConnected {
                                Button("Sync Now") {
                                    Task { await accountSync.syncYouTubeMusic(into: library) }
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                .contentShape(Capsule())
                                .buttonStyle(.plain)
                                .disabled(accountSync.isSyncing)

                                Button("Sign Out") {
                                    accountSync.signOut(provider: .youtubeMusic)
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .liquidGlass(in: Capsule(), interactive: true)
                                .contentShape(Capsule())
                                .buttonStyle(.plain)
                            } else {
                                Button("Sign In") {
                                    loginProvider = .youtubeMusic
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                .contentShape(Capsule())
                                .buttonStyle(.plain)
                            }
                        }

                        Divider().opacity(0.4)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Spotify")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(accountSync.spotifyConnected
                                     ? "Connected\(accountSync.spotifyAccountLabel.isEmpty ? "" : " (\(accountSync.spotifyAccountLabel))") · Syncs Liked Songs"
                                     : "Sign in to import & sync your Spotify Liked Songs")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if accountSync.spotifyConnected {
                                Button("Sync Liked") {
                                    Task { await accountSync.syncSpotifyLikedSongs(into: library) }
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                .contentShape(Capsule())
                                .buttonStyle(.plain)
                                .disabled(accountSync.isSyncing)

                                Button("Sign Out") {
                                    accountSync.signOut(provider: .spotify)
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .liquidGlass(in: Capsule(), interactive: true)
                                .contentShape(Capsule())
                                .buttonStyle(.plain)
                            } else {
                                Button("Sign In") {
                                    loginProvider = .spotify
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.appleMusicRed.gradient, in: Capsule())
                                .contentShape(Capsule())
                                .buttonStyle(.plain)
                            }
                        }

                        if let syncMsg = accountSync.syncStatusMessage {
                            HStack(spacing: 8) {
                                if accountSync.isSyncing {
                                    ProgressView().controlSize(.small)
                                }
                                Text(syncMsg)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(accountSync.isSyncing ? Color.secondary : Color.appleMusicRed)
                            }
                        }
                    }
                }
                .sheet(item: $loginProvider) { provider in
                    AccountLoginSheet(provider: provider)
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

                // 6. About Sur Music, Developer & Updates
                SettingsCard(title: "About Sur Music", icon: "sparkles") {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 14) {
                            SurMusicLogoMark(size: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Sur Music for macOS")
                                    .font(.system(size: 16, weight: .bold))
                                Text("Version \(updater.currentVersion) · Open Source SwiftUI & Liquid Glass")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            Link(destination: AppUpdaterService.officialWebsiteURL) {
                                Label("Official Website", systemImage: "safari.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 7)
                                    .liquidGlass(in: Capsule(), interactive: true)
                            }

                            updateActionButton
                        }

                        updateStatusBanner

                        Divider().opacity(0.4)

                        VStack(alignment: .leading, spacing: 14) {
                            Text("Developer")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)

                            HStack(spacing: 14) {
                                AsyncImage(url: URL(string: "https://github.com/Anishddc.png")) { phase in
                                    switch phase {
                                    case .success(let image):
                                        image
                                            .resizable()
                                            .scaledToFill()
                                    default:
                                        ZStack {
                                            Circle().fill(Color.appleMusicRed.gradient)
                                            Text("AD")
                                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                }
                                .frame(width: 54, height: 54)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(.white.opacity(0.28), lineWidth: 1))
                                .shadow(color: Color.appleMusicRed.opacity(0.28), radius: 8, y: 3)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Aneesh Dallakoti")
                                        .font(.system(size: 15.5, weight: .bold))
                                    Text("Developer from Nepal · Modifying code, crafting native apps & solving everyday problems")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                            }

                            HStack(spacing: 8) {
                                if let siteURL = URL(string: "https://anishdallakoti.com.np") {
                                    Link(destination: siteURL) {
                                        Label("anishdallakoti.com.np", systemImage: "globe")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.appleMusicRed.gradient, in: Capsule())
                                    }
                                }

                                if let ghProfileURL = URL(string: "https://github.com/Anishddc") {
                                    Link(destination: ghProfileURL) {
                                        Label("GitHub @Anishddc", systemImage: "person.crop.square")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .liquidGlass(in: Capsule(), interactive: true)
                                    }
                                }

                                Link(destination: AppUpdaterService.githubRepoURL) {
                                    Label("Sur Music Repo", systemImage: "chevron.left.forwardslash.chevron.right")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .liquidGlass(in: Capsule(), interactive: true)
                                }

                                if let igURL = URL(string: "https://instagram.com/iam_aneesh.d") {
                                    Link(destination: igURL) {
                                        Label("@iam_aneesh.d", systemImage: "camera.aperture")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .liquidGlass(in: Capsule(), interactive: true)
                                    }
                                }

                                if let mailURL = URL(string: "mailto:hello@anishdallakoti.com.np") {
                                    Link(destination: mailURL) {
                                        Label("Email", systemImage: "envelope.fill")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(.primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .liquidGlass(in: Capsule(), interactive: true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 108)
        }
        .onAppear {
            storageSummary = library.downloadedStorageSummary()
        }
        .background {
            SurAmbientPaletteBackground(palette: ambientPalette)
        }
        .task(id: player.currentTrack?.id) {
            ambientPalette = await SurArtworkPaletteCache.shared.palette(for: player.currentTrack)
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

    @ViewBuilder
    private var updateActionButton: some View {
        if updater.isChecking || updater.isDownloading {
            HStack(spacing: 8) {
                MusicWaveformBars(barCount: 3, width: 2.5, maxHeight: 12)
                Text(updater.isDownloading ? "Updating \(Int(updater.downloadProgress * 100))%..." : "Checking...")
                    .font(.system(size: 12, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .liquidGlass(in: Capsule())
        } else if let release = updater.availableUpdate {
            Button {
                Task { await updater.installAvailableUpdate() }
            } label: {
                Label("Update to v\(release.version)", systemImage: "arrow.down.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.appleMusicRed.gradient, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        } else {
            Button {
                Task { await updater.checkForUpdates() }
            } label: {
                Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.appleMusicRed.gradient, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var updateStatusBanner: some View {
        if updater.isDownloading {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: updater.downloadProgress)
                    .tint(Color.appleMusicRed)
                if let msg = updater.statusMessage {
                    Text(msg)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        } else if let release = updater.availableUpdate {
            HStack {
                Label("New version v\(release.version) is available on GitHub.", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.appleMusicRed)
                Spacer()
                Link("Release Notes", destination: release.htmlURL)
                    .font(.caption.weight(.semibold))
            }
        } else if let msg = updater.statusMessage {
            Label(msg, systemImage: msg.localizedCaseInsensitiveContains("failed") || msg.localizedCaseInsensitiveContains("no ") ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(msg.localizedCaseInsensitiveContains("failed") ? .red : .green)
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
        SurSurfaceCard(cornerRadius: SurTokens.Radius.card, padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.appleMusicRed)
                        .frame(width: 28, height: 28)
                        .background(Color.appleMusicRed.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text(title)
                        .font(.title3.bold())
                }

                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
