# Sur Music — Product & Architecture Context

## 1. Product Vision
**Sur Music** is a native macOS music player built in Swift & SwiftUI (`macOS 14+` deployment target, native Apple Liquid Glass `.glassEffect` on `macOS 26+` / `iOS 26/27` design language) featuring Apple Music's `#FA243C` (`KeyColor`) aesthetic, Spotify-style 3-zone Now Playing ergonomics, and full online music streaming + local audio library playback.

---

## 2. Flagship Music App Feature Matrix

| Category | Feature | Implementation Status | Source |
| :--- | :--- | :--- | :--- |
| **Playback & Audio Engine** | Online HTTP/HTTPS `audio/mp4` streaming via `AVPlayer` with client headers | Implemented | `Services/AudioPlayerEngine.swift` |
| | Local & downloaded offline playback via `AVAudioPlayer` | Implemented | `Services/AudioPlayerEngine.swift` |
| | Transport controls (Play/Pause, Next, Previous, Seek/Scrub, Volume, Mute) | Implemented | `Services/AudioPlayerEngine.swift`, `Views/NowPlayingBar.swift` |
| | Shuffle & Repeat modes (`off`, `all`, `one`) | Implemented | `Services/AudioPlayerEngine.swift` |
| | Playback speed selector (`0.75×`, `1.0×`, `1.25×`, `1.5×`) | Implemented | `Services/AudioPlayerEngine.swift`, `Views/NowPlayingBar.swift`, `Views/SettingsView.swift` |
| | Sleep timer (15m, 30m, 45m, 60m, End of Track, live countdown) | Implemented | `Services/AudioPlayerEngine.swift`, `Views/NowPlayingBar.swift` |
| | Autoplay Related Radio (`RDAMVM<videoId>` + toggle) | Implemented | `Services/LastWaveOnlineService.swift`, `Services/AudioPlayerEngine.swift` |
| | macOS Hardware Media Keys & Control Center (`MPNowPlayingInfoCenter`, `MPRemoteCommandCenter`) | Implemented | `Services/AudioPlayerEngine.swift` |
| **Personalized Home** | **Recently Played ("Jump Back In")** persisted listening history | Implemented | `Services/MusicLibraryStore.swift`, `Views/OnlineMusicViews.swift` |
| | **Because You Listened To `<Artist>`** dynamic recommendations | Implemented | `Services/LastWaveOnlineService.swift`, `Views/OnlineMusicViews.swift` |
| | Top Picks editorial cards, Quick Picks glass grid, Mood Stations, Trending Charts, Chill & Focus | Implemented | `Views/OnlineMusicViews.swift` |
| | In-memory Home section & recommendation cache across tab switches | Implemented | `Services/MusicLibraryStore.swift` |
| **Discovery, Search & Artist Page** | Live 400ms debounced search-as-you-type | Implemented | `Views/OnlineMusicViews.swift` |
| | Unified **Top Results**, **Artists**, and **Songs** scopes | Implemented | `Services/LastWaveOnlineService.swift`, `Views/OnlineMusicViews.swift` |
| | Modern **Artist Page** (immersive hero, Play/Shuffle/Artist Radio, Latest & Top Pick spotlight, Top Songs with See All, Albums & Singles carousel, Similar Artists carousel) | Implemented | `Services/LastWaveOnlineService.swift`, `Views/OnlineMusicViews.swift` |
| | Recent Searches chips & Browse Categories + direct track ID or URL lookup | Implemented | `Services/LastWaveOnlineService.swift`, `Services/MusicLibraryStore.swift`, `Views/OnlineMusicViews.swift` |
| **Fast Time-Synced Lyrics** | Parallel LRCLIB exact + search fetch with inflight deduplication & background prefetch on play | Implemented | `Services/LyricsService.swift`, `Services/AudioPlayerEngine.swift` |
| | Auto-scrolling active line highlight (toggleable), adjustable font size (`Compact`, `Standard`, `Large`), click-to-seek, Retry button | Implemented | `Views/LyricsSidePanel.swift`, `Services/AppPreferences.swift` |
| | Docked Lyrics Side Panel & Expanded Now Playing Lyrics/Up Next switcher | Implemented | `Views/ContentView.swift`, `Views/ExpandedNowPlayingView.swift` |
| **Playlists & Custom Covers** | Custom playlist cover photo upload (resized 600×600 JPEG) + hover camera overlay + Remove Photo | Implemented | `Services/MusicLibraryStore.swift`, `Views/LibraryViews.swift`, `Views/ArtworkView.swift` |
| | Edit playlist name & description, add/remove tracks, sidebar custom photo thumbnails | Implemented | `Services/MusicLibraryStore.swift`, `Views/LibraryViews.swift`, `Views/ContentView.swift` |
| **Offline Downloads & Library** | Offline `.m4a` download manager + artwork caching + storage inspector | Implemented | `Services/MusicLibraryStore.swift`, `Views/SettingsView.swift` |
| | Local folder, file, `.m3u`/`.m3u8` playlist import & drag-and-drop (`AVURLAsset` metadata) | Implemented | `Services/MusicLibraryStore.swift`, `Views/ContentView.swift` |
| | Library views: Recently Added, Artists, Albums, Songs Table, Favorites, Downloaded, Custom Playlists | Implemented | `Views/LibraryViews.swift`, `Views/ContentView.swift` |
| **Settings & Navigation** | Custom 2-column Liquid Glass navigation (`Discover`: Home, Radio, Search; `Library`; `Playlists`; bottom-pinned `Settings`) ensuring Now Playing opens cleanly from every tab | Implemented | `Views/ContentView.swift`, `Views/SettingsView.swift`, `AppleMusicCloneApp.swift` |
| | Native `.glassEffect(.regular, in:)` on macOS 26+ with `.ultraThinMaterial` fallback & custom `AppIcon.icns` | Implemented | `Views/ArtworkView.swift`, `generate_icon.swift`, `Resources/AppIcon.icns` |

---

## 3. Codebase Architecture Map

- **Entry Point**: `Sources/AppleMusicClone/AppleMusicCloneApp.swift` — App lifecycle, main window (`Sur Music`, hidden titlebar), `Sur Music MiniPlayer` window, `Settings` scene (`⌘,`), and keyboard shortcuts (`Space`, `⌘→`, `⌘←`, `⌘↑`, `⌘↓`, `⌘O`, `⌘N`, `⌘R`).
- **Models**: `Sources/AppleMusicClone/Models/MusicModels.swift` — `Track`, `Album`, `Artist`, `Playlist` (with `customArtworkData`), `SidebarItem` (without `onlineNew`, with `settings`), `RepeatMode`, `ArtworkCache`.
- **Services**:
  - `Sources/AppleMusicClone/Services/AppPreferences.swift` — Persistent `UserDefaults` preferences (`lyricsAutoScroll`, `lyricsFontSize`).
  - `Sources/AppleMusicClone/Services/LastWaveOnlineService.swift` — InnerTube `WEB_REMIX` search/browse/next + direct-URL `PlayerClient` stream resolution + `fetchArtistPage`, `fetchAlbumTracks`, and `fetchPersonalizedRecommendations`.
  - `Sources/AppleMusicClone/Services/AudioPlayerEngine.swift` — Unified `AVPlayer` + `AVAudioPlayer` playback, lyrics prefetch on start, queue management, playback speed, sleep timer, Autoplay Related Radio, and `MPNowPlayingInfoCenter`.
  - `Sources/AppleMusicClone/Services/MusicLibraryStore.swift` — Library persistence, playlist photo upload/resizing, downloads + storage summary, listening/search history, and in-memory Home/Search session caches.
  - `Sources/AppleMusicClone/Services/LyricsService.swift` — Parallel LRCLIB synced & plain lyrics actor with inflight deduplication and cache clearing.
- **Views**:
  - `Sources/AppleMusicClone/Views/ContentView.swift` — Custom 2-column Liquid Glass layout, explicit `activeOnlineArtist` / `activeLibraryAlbum` navigation state, `mainContentArea` conditional swap for `ExpandedNowPlayingView`, docked `LyricsSidePanel`, and floating `NowPlayingBar`.
  - `Sources/AppleMusicClone/Views/SettingsView.swift` — Playback, Lyrics, Downloads & Storage, Library & History, and About Sur Music.
  - `Sources/AppleMusicClone/Views/ArtworkView.swift` — `Color.appleMusicRed`, `liquidGlass(in:interactive:)`, `ArtworkView`, `PlaylistArtworkView` (custom photo or 2×2 collage).
  - `Sources/AppleMusicClone/Views/NowPlayingBar.swift` — 3-zone Liquid Glass bottom bar, `GlassProgressBar`, `GlassVolumeBar`, `PlaybackOptionsPopover`, `QueuePopoverView`.
  - `Sources/AppleMusicClone/Views/ExpandedNowPlayingView.swift` — Immersive Now Playing view with animated artwork backdrop and **Lyrics** / **Up Next** switcher.
  - `Sources/AppleMusicClone/Views/LyricsSidePanel.swift` — Synced lyrics renderer with font scaling, auto-scroll setting, tap-to-seek, and Retry.
  - `Sources/AppleMusicClone/Views/OnlineMusicViews.swift` — `OnlineBrowseView` (Home), `OnlineRadioView`, `OnlineSearchView`, `OnlineArtistDetailView`, `OnlineAlbumCard`.
  - `Sources/AppleMusicClone/Views/LibraryViews.swift` — `RecentlyAddedView`, `AlbumsGridView`, `AlbumDetailView`, `ArtistsSplitView`, `SongsTableView`, `PlaylistDetailView` (with custom photo upload & edit sheet), `EmptyLibraryView`.
  - `Sources/AppleMusicClone/Views/MiniPlayerView.swift` — Floating compact MiniPlayer.

---

## 4. Persistence & Build / Install Commands

- **Library & History JSON**: `~/Library/Application Support/SurMusic/library.json`
- **Offline Audio Downloads**: `~/Library/Application Support/SurMusic/Downloads/<videoId>.m4a`
- **Build & Package `.app`**:
  ```bash
  /Users/anildallakoti/music/AppleMusicClone/build_app.sh
  ```
- **Install to `/Applications` & Launch**:
  ```bash
  killall SurMusic 2>/dev/null || true
  rm -rf "/Applications/Sur Music.app"
  cp -R "/Users/anildallakoti/music/AppleMusicClone/Sur Music.app" "/Applications/Sur Music.app"
  touch "/Applications/Sur Music.app"
  open "/Applications/Sur Music.app"
  ```
