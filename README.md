<p align="center">
  <img src="Resources/logo.png" alt="Sur Music Logo" width="128" height="128" />
</p>

<h1 align="center">Sur Music</h1>

<p align="center">
  A native <strong>macOS</strong> music player and streaming client built in <strong>Swift + SwiftUI</strong> with an iOS 27-inspired Liquid Glass interface, Electric Violet (<code>#7C5CFF</code>) accent, 10-band spatial EQ, time-synced lyrics, and lightweight backup/restore.
</p>

<p align="center">
  <a href="https://aneesh-1999.github.io/sur-music/">
    <img src="https://img.shields.io/badge/Website-Live%20Showcase-1C1E26?style=for-the-badge" alt="Live Website" />
  </a>
  <a href="https://github.com/aneesh-1999/sur-music/releases/latest/download/Sur-Music-macOS.dmg">
    <img src="https://img.shields.io/badge/Download-macOS%20DMG-7C5CFF?style=for-the-badge&logo=apple&logoColor=white" alt="Download macOS DMG" />
  </a>
  <a href="https://github.com/aneesh-1999/sur-music/releases">
    <img src="https://img.shields.io/github/v/release/aneesh-1999/sur-music?style=for-the-badge&color=222530" alt="Latest Release" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-1C1E26?style=for-the-badge" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5.9+" />
</p>

<p align="center">
  <a href="#install-macos-drag-to-install">Install</a>
  &nbsp;&middot;&nbsp;
  <a href="#screenshots">Screenshots</a>
  &nbsp;&middot;&nbsp;
  <a href="#key-features">Features</a>
  &nbsp;&middot;&nbsp;
  <a href="#build-from-source">Build</a>
  &nbsp;&middot;&nbsp;
  <a href="#credits--acknowledgements">Credits</a>
</p>

---

## Install (macOS Drag-to-Install)

1. Download **[Sur-Music-macOS.dmg](https://github.com/aneesh-1999/sur-music/releases/latest/download/Sur-Music-macOS.dmg)** (or **[Sur-Music-macOS.zip](https://github.com/aneesh-1999/sur-music/releases/latest/download/Sur-Music-macOS.zip)**) from the latest release.
2. Double-click `Sur-Music-macOS.dmg` and drag **`Sur Music.app`** onto the **Applications** folder icon.
3. Open **Sur Music** from Applications.

### If macOS Blocks the App (Gatekeeper / Privacy)

Because Sur Music is independently signed without a paid Apple Developer ID, macOS may show *"Sur Music cannot be opened"*:

- **Option 1 (System Settings)**: Try opening **Sur Music** once, then open **System Settings -> Privacy & Security**, scroll to **Security**, and click **Open Anyway**.
- **Option 2 (Terminal)**: Run this command after dragging `Sur Music.app` into `/Applications`:
  ```bash
  xattr -cr "/Applications/Sur Music.app"
  ```

---

## Screenshots

<table>
  <tr>
    <td align="center"><strong>Home</strong><br/><img src="App%20Screen/Home.png" alt="Home" width="420"/></td>
    <td align="center"><strong>Home Full View</strong><br/><img src="App%20Screen/Home%20Full.png" alt="Home Full View" width="420"/></td>
  </tr>
  <tr>
    <td align="center"><strong>Now Playing</strong><br/><img src="App%20Screen/Now%20Playing.png" alt="Now Playing" width="420"/></td>
    <td align="center"><strong>Synced Lyrics</strong><br/><img src="App%20Screen/Lyrics.png" alt="Synced Lyrics" width="420"/></td>
  </tr>
  <tr>
    <td align="center"><strong>Synced Music Video</strong><br/><img src="App%20Screen/Video%20Player.png" alt="Synced Music Video" width="420"/></td>
    <td align="center"><strong>10-Band Parametric EQ</strong><br/><img src="App%20Screen/Equalizer.png" alt="Equalizer" width="420"/></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><strong>Listening Statistics</strong><br/><img src="App%20Screen/Stats.png" alt="Listening Statistics" width="540"/></td>
  </tr>
</table>

---

## Key Features

| Area | Highlights |
|---|---|
| **Playback & Audio** | Online streaming + local audio (`MP3`, `M4A`, `AAC`, `WAV`, `AIFF`, `FLAC`, `ALAC`, `CAF`), 10-band `AVAudioUnitEQ` + AutoEQ headphone presets, equal-power crossfade (`Off / 2s / 3s / 5s / 8s`), playback speed (`0.75x - 1.5x`), sleep timer, media keys, system volume sync, and last-track session resume |
| **Liquid Glass & Themes** | 5 surface modes (**System**, **Dark**, **Plain Black**, **Midnight Glass**, **Light**), 5 live accent colors (**Electric Violet**, **Aurora Teal**, **Sunset Coral**, **Cobalt Blue**, **Crimson**), iOS 27 Liquid Glass sidebar icons, and shimmer skeleton loaders |
| **Lyrics & Visuals** | LRCLIB time-synced & 60fps word-by-word karaoke lyrics with depth-of-field blur, click-to-seek, per-track timing offset (`+/- 250ms`), 1-4 line **Shareable Lyric Quote Card PNG** export, optimized synced video playback, and animated Motion Canvas backgrounds |
| **Playback & Continuity** | Exact timeline save & resume across app restarts, 10-band parametric EQ, crossfade, and built-in GitHub Releases app updater |
| **Discovery & Stats** | `FEmusic_home` & `FEmusic_charts` feeds, Mood Filter Chips, **Jump Back In**, **Follow Artists** (shaping recommendations), Artist Radio, Public Playlist Importer (**Spotify**, **Apple Music**, **CSV/TXT/M3U**), and **Listening Statistics** |
| **Library & Backup** | Offline `.m4a` downloads, first-install onboarding (*"What should we call you?"*), and lightweight `.surmusicbackup` export/restore (favorites, followed artists, playlists, stats & settings without audio blobs, with 1-tap re-download) |

---

## Project Structure

```text
AppleMusicClone/
├── Package.swift
├── build_app.sh                 # Builds release binary, bundles Resources & Info.plist, codesigns Sur Music.app
├── build_dmg.sh                 # Packages Sur Music.app + Applications symlink into Sur-Music-macOS.dmg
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
    │   ├── AppUpdaterService.swift      # Built-in GitHub Releases version checker & DMG updater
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
        ├── SettingsView.swift           # Appearance, Playback, EQ, Lyrics, Updater, About & Developer
        ├── SurMusicLoaderView.swift     # Logo-free orbital Liquid Glass loader & skeleton views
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

---

## Credits & Acknowledgements

- **[LastWave-native](https://github.com/Clash-Projects/LastWave-native)** by **Clash-Projects** — Sur Music uses and adapts architecture, InnerTube streaming/artist/home resolution patterns, dual-clock synced video concepts, Motion Canvas ideas, AutoEQ presets, and listening statistics inspiration from `LastWave-native` into a native macOS SwiftUI experience.
- **[LRCLIB](https://lrclib.net/)** — Provides time-synced LRC and plain lyrics lookup.
