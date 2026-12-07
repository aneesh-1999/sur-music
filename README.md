<p align="center">
  <img src="Resources/logo.png" alt="Sur Music Logo" width="128" height="128" />
</p>

<h1 align="center">Sur Music</h1>

<p align="center">
  A native <strong>macOS</strong> music player and streaming client built in <strong>Swift + SwiftUI</strong> with an iOS 27-inspired Liquid Glass interface, Electric Violet (<code>#7C5CFF</code>) accent, 10-band spatial EQ, time-synced lyrics, and lightweight backup/restore.
</p>

<p align="center">
  <a href="https://github.com/aneesh-1999/sur-music/releases/latest/download/Sur-Music-macOS.dmg"><strong>Download Sur Music v1.0.0 (.dmg Drag-to-Install)</strong></a>
  &nbsp;&middot;&nbsp;
  <a href="https://github.com/aneesh-1999/sur-music/releases/latest/download/Sur-Music-macOS.zip">ZIP</a>
  &nbsp;&middot;&nbsp;
  <a href="https://github.com/aneesh-1999/sur-music/releases">All Releases</a>
</p>

---

## Install (macOS Drag-to-Install)

1. Download **[Sur-Music-macOS.dmg](https://github.com/aneesh-1999/sur-music/releases/latest/download/Sur-Music-macOS.dmg)** from the latest release.
2. Double-click `Sur-Music-macOS.dmg` and drag **`Sur Music.app`** onto the **Applications** folder icon.
3. Open **Sur Music** from Applications (if macOS Gatekeeper asks on first launch, right-click `Sur Music.app` and choose **Open**).

---

## Screenshots

<table>
  <tr>
    <td align="center"><strong>Home</strong><br/><img src="App%20Screen/Home.png" alt="Home" width="420"/></td>
    <td align="center"><strong>Now Playing</strong><br/><img src="App%20Screen/Now%20Playing.png" alt="Now Playing" width="420"/></td>
  </tr>
  <tr>
    <td align="center"><strong>Synced Lyrics</strong><br/><img src="App%20Screen/Lyrics.png" alt="Synced Lyrics" width="420"/></td>
    <td align="center"><strong>Synced Music Video</strong><br/><img src="App%20Screen/Video%20Player.png" alt="Synced Music Video" width="420"/></td>
  </tr>
  <tr>
    <td align="center"><strong>10-Band Parametric EQ</strong><br/><img src="App%20Screen/Equalizer.png" alt="Equalizer" width="420"/></td>
    <td align="center"><strong>Listening Statistics</strong><br/><img src="App%20Screen/Stats.png" alt="Listening Statistics" width="420"/></td>
  </tr>
</table>

---

## Key Features

### Playback & Audio Engine
- **Online Streaming & Local Library**: Stream songs seamlessly or import local audio (`MP3`, `M4A`, `AAC`, `WAV`, `AIFF`, `FLAC`, `ALAC`, `CAF`) via folder/file picker or drag-and-drop.
- **10-Band Parametric Equalizer & AutoEQ Presets**: Built-in `AVAudioUnitEQ` engine (`32 Hz` to `16 kHz`) with genre presets and headphone AutoEQ profiles (AirPods Pro, Sony WH-1000XM5, Sennheiser HD 650, and more).
- **Smooth Equal-Power Crossfade**: Configurable `Off / 2s / 3s / 5s / 8s` overlapping `cos`/`sin` crossfade between tracks.
- **Pre-Buffered Queue & Playback Controls**: Pre-warms upcoming tracks for instant transitions, supports **Shuffle**, **Repeat (Off / All / One)**, **Playback Speed** (`0.75x - 1.5x`), **Sleep Timer**, **macOS Media Keys** (`MPRemoteCommandCenter`), and **System Volume Sync**.
- **Session Resume**: Automatically restores your last played track into the bottom Now Playing bar on relaunch.

### Modern Liquid Glass UI & Themes
- **5 Surface Themes**: Switch live in **Settings -> Appearance** between **System**, **Dark**, **Plain Black** (`#000000` OLED), **Midnight Glass**, and **Light**.
- **5 Accent Colors**: **Electric Violet (`#7C5CFF`)**, **Aurora Teal (`#00D2B8`)**, **Sunset Coral (`#FF6B35`)**, **Cobalt Blue (`#3B82F6`)**, and **Crimson (`#FA243C`)**.
- **Liquid Glass Skeleton Loaders & Sidebar**: Shimmering glass placeholders while loading Home, Search, and Artist pages, plus rounded-squircle Liquid Glass sidebar icons.
- **Animated Motion Canvas**: Displays looping motion artwork clips (Apple Music / Spotify / Tidal) behind Now Playing when available, with an animated blurred artwork backdrop.

### Time-Synced Lyrics & Shareable Quote Cards
- **LRCLIB Time-Synced Lyrics**: Depth-of-field blur, active-line glow, auto-scroll, and click-to-seek.
- **Per-Track Timing Offset (+/- 250ms)**: Fine-tune lyric sync per song from the hover-revealed toolbar (auto-hides after 3.5s).
- **Shareable Lyric Quote Card PNG**: Select 1-4 lyric lines (or quick-share any hovered line) to export a high-resolution `3x` PNG or copy directly to the macOS clipboard across 4 themes (**Artwork**, **Midnight**, **Crimson**, **Light**).

### Discovery, Artists, Playlists & Stats
- **Personalized Home**: `FEmusic_home` & `FEmusic_charts` feeds, **Mood Filter Chips** (`All`, `Energize`, `Relax`, `Workout`, `Focus`, `Feel Good`, `Party`, `Commute`), **Jump Back In**, **Following** artists, **Made for You** mixes, **Quick Picks**, and **Listening Stats** strip.
- **Artist Pages**: Full artist catalog resolution (`UC...` channel browse + "Show all" songs endpoint), **Follow / Following** toggle that shapes Home recommendations, **Artist Radio**, **Albums & Singles**, and **Similar Artists**.
- **Public Playlist Importer**: Import public **Spotify** playlists, **Apple Music** playlists, or **CSV / TXT / M3U** track lists directly into Sur Music playlists.
- **Listening Statistics**: Ranked **Top Artists**, **Top Tracks**, **Top Albums**, **Total Plays**, and **Listening Time** across **All Time**, **Recent**, and **Favorites**.

### Offline Downloads, Onboarding & Backup/Restore
- **Offline `.m4a` Downloads**: Download online tracks for offline listening in the **Downloaded** tab.
- **First-Install Onboarding**: Prompts for your display name (*"What should we call you?"*) and lets you **Start Fresh** or **Restore Backup...**.
- **Lightweight Backup & Restore**: Export/restore `.surmusicbackup` JSON containing favorites, followed artists, playlists, listening stats/history, searches, display name, and preferences — without bundling downloaded audio files. Restored offline songs appear in **Downloaded** for 1-tap re-download.

---

## Project Structure

```text
AppleMusicClone/
├── Package.swift
├── build_app.sh                 # Builds release binary, bundles Resources & Info.plist, codesigns Sur Music.app
├── generate_icon.swift          # Generates macOS AppIcon.icns
├── Resources/
│   ├── AppIcon.icns
│   └── logo.png
└── Sources/AppleMusicClone/
    ├── AppleMusicCloneApp.swift # App entry point & menu commands
    ├── Models/
    │   └── MusicModels.swift    # Track, Album, Artist, Playlist, SidebarItem, RepeatMode
    ├── Services/
    │   ├── AppPreferences.swift         # Persisted settings, AccentTheme, AppSurfaceStyle, offsets
    │   ├── AudioPlayerEngine.swift      # AVPlayer/AVAudioPlayer playback, crossfade, media keys
    │   ├── CanvasService.swift          # Motion artwork fetcher
    │   ├── EqualizerEngine.swift        # 10-band AVAudioUnitEQ + AutoEQ presets
    │   ├── LastWaveOnlineService.swift  # InnerTube browse/search/artist/stream resolver
    │   ├── LyricsService.swift          # LRCLIB synced & plain lyrics fetcher
    │   ├── MusicLibraryStore.swift      # Library persistence, downloads, backup & restore
    │   ├── PlaylistImportService.swift  # Spotify / Apple Music / CSV playlist parser
    │   └── VoiceSearchRecognizer.swift  # macOS speech search support
    └── Views/
        ├── ArtworkView.swift            # Liquid Glass modifier, AccentTheme color, cached artwork
        ├── CanvasMotionView.swift       # Looping AVPlayerLayer canvas renderer
        ├── ContentView.swift            # Main shell, Liquid Glass sidebar, surface themes
        ├── EqualizerView.swift          # 10-band EQ & preset controls
        ├── ExpandedNowPlayingView.swift # Full-screen Now Playing (Artwork / Video / Lyrics / Up Next)
        ├── FavoritesView.swift          # Liquid Glass Favorites collection
        ├── LibraryViews.swift           # Albums, Artists, Playlists, Listening History
        ├── ListeningStatsView.swift     # Listening Statistics dashboard
        ├── LyricQuoteCardSheet.swift    # Standalone Share Lyric Card PNG exporter
        ├── LyricsSidePanel.swift        # Synced lyrics view + hover sync/quote toolbar
        ├── MiniPlayerView.swift         # Compact mini player
        ├── NowPlayingBar.swift          # Floating Liquid Glass bottom player bar
        ├── OnboardingView.swift         # First-install welcome & Downloaded 1-tap re-download view
        ├── OnlineMusicViews.swift       # Home, Search, Radio, Artist Detail
        ├── PlaylistImporterView.swift   # Public playlist importer window
        ├── SettingsView.swift           # Appearance, Playback, EQ, Lyrics, Backup & Storage
        ├── SurMusicLoaderView.swift     # SurMusicLogoMark, MusicWaveformBars & Skeleton Loaders
        └── SyncedVideoPlayerView.swift  # Muted AVPlayerLayer synced video view
```

---

## Build from Source

### Requirements
- **macOS 14.0+** (Sonoma or newer)
- **Xcode 15+** / **Swift 5.9+**

### Commands
```bash
# Build release binary
swift build -c release

# Package & codesign Sur Music.app
./build_app.sh

# Create drag-to-install macOS DMG
./build_dmg.sh

cp -R "Sur Music.app" "/Applications/Sur Music.app"
open "/Applications/Sur Music.app"
```
