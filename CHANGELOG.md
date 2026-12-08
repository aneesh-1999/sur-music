# Changelog

All notable releases of **Sur Music** for macOS are documented in this file.

## v1.3.0 — Latest

- **Hybrid 1080p–4K Synced Music Video**: Plays native H.264 HLS (`AVPlayer`) when available, switches seamlessly to a clean, muted, clock-synced YouTube IFrame `WKWebView` (`1080p` / `1440p` / `4K` with controls hidden & mouse pass-through), supports pasting any custom YouTube video link, and falls back to `360p` if embeds are restricted.
- **LastWave Word-Synced Lyrics, Romanization & Translation**: Integrates LastWave's word-level karaoke timestamps alongside LRCLIB, Apple Music-style upper-middle centering with gentle depth-of-field blur, offline Romanization (`Aa`), and multi-fallback Lyrics Translation.
- **Parallel Stream Racing & Startup Optimization**: Races 320k AAC and YouTube streams in parallel (~1s preference + miss cache), pre-warms client config and resumed tracks on launch, and downsamples artwork off the main thread with `ImageIO`.
- **macOS 26+ Native Liquid Glass, UI Zoom & Mini-Player Layouts**: Uses native SwiftUI `.glassEffect` on macOS 26+, adds an artwork-tinted Home backdrop, UI scaling (`85%`–`125%`), and switchable Mini-Player modes (`Full Bar`, `Compact`, `Artwork`).
- **Audio DSP, Discord Rich Presence & Account Sync**: Peak-safe Loudness Normalization, Skip Silence, Discord Rich Presence (`Sur Music`), and YouTube Music / Spotify account login & library sync.

## v1.2.0

- **320k High-Quality Audio Streaming**: Added 320kbps AAC/M4A streaming with strict title & artist match verification and automatic YouTube Music fallback when a track doesn't match.
- **Floating Mini-Player Quality Badge**: Displays live stream quality (`320k`, `160k`, `AAC`) cleanly in the floating mini-player bar.
- **Performance & Button Responsiveness**: Fixed click/tap hit-testing issues across Liquid Glass buttons and optimized macOS UI responsiveness.
- **In-App Updater & Notifications**: Checks GitHub releases on launch, sends native macOS update notifications, and supports one-click in-app update & relaunch.

## v1.1.0

- **Word-by-Word Karaoke Lyrics**: Smooth 60fps word-by-word highlighting powered by LRCLIB synced timestamps.
- **Optimized Now Playing Video**: Eliminated seek-thrashing and buffering stalls for smooth synced video playback.
- **Timeline Save & Resume**: Remembers your exact playback timestamp across app restarts so you can pick up right where you left off.
- **Built-in GitHub App Updater**: Check for new releases (`aneesh-1999/sur-music`) and download updates directly from Settings.
- **Logo-Free Orbital Liquid Glass Loader**: New sonic ring & 5-bar equalizer loader with shimmer skeleton placeholders.
- **Cleaner Sidebar & Redesigned Settings**: Removed sidebar `+` clutter, refreshed Liquid Glass Settings, and added the About Sur Music & Developer card.

## v1.0.0 — Initial Public Release

- **10-Band Parametric Equalizer**: `AVAudioUnitEQ` engine with genre & headphone AutoEQ presets.
- **Equal-Power Crossfade**: Smooth `cos/sin` transitions (`Off / 2s / 3s / 5s / 8s`) with pre-buffered queue playback.
- **Liquid Glass & Themes**: 5 surface themes (System, Dark, Plain Black OLED, Midnight Glass, Light) and 5 live accent colors.
- **Time-Synced Lyrics & Quote Cards**: LRCLIB synced lyrics with per-track `+/- 250ms` timing offset, click-to-seek, and 3x PNG Share Lyric Card export.
- **Discovery, Artists & Importer**: Follow Artists, full channel song catalog, Artist Radio, Mood Filter Chips, and Public Playlist Importer (Spotify, Apple Music, CSV/TXT/M3U).
- **Listening Stats, Onboarding & Backup**: Listening Statistics dashboard, first-install welcome flow, and lightweight `.surmusicbackup` export/restore with 1-tap re-download.
