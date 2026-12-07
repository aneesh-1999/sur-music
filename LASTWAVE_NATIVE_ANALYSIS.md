# LastWave-native (Android) — Codebase Analysis & Feature Comparison with Sur Music

> **Analyzed Repository**: `https://github.com/Clash-Projects/LastWave-native` (cloned at `/tmp/LastWave-native`, v5.2.1)  
> **Target App**: **Sur Music** (`/Users/anildallakoti/music/AppleMusicClone`, macOS SwiftUI)

---

## 1. Repository Architecture Overview

`LastWave-native` is a native Android YouTube Music client written in **Kotlin + Jetpack Compose** with a C++20/JNI audio DSP engine:

| Module / Layer | Key Technologies & Responsibilities |
|---|---|
| **`:app`** | Jetpack Compose + Material 3 + Liquid Glass (`kyant-backdrop`, `kyant-shapes`), Hilt DI, Room (`AppDatabase` v15), DataStore, Glance home-screen widgets, Android Auto (`MediaBrowserServiceCompat`). |
| **`:core`** | Shared domain models, utilities, and base networking/storage abstractions. |
| **`:wear`** | Companion Wear OS app module. |
| **`:audio:decent-usb-audio-driver`** | C++/CMake USB audio driver (`com.decent.usbaudio`) for Bit-Perfect exclusive USB DAC output. |
| **`app/src/main/cpp/`** | C++20 JNI engine + Google Oboe `1.10.0` + `libsoxr` (`DspProcessor`, `ParametricEq`, `DirectOutputStream`, `automix/`). |
| **`data/music/`** | InnerTube API + `NewPipeExtractor` + `InnerTubeX` (reflection) + `BotGuardTokenGenerator` (PoToken) + `ChunkedRangeDataSource` (`<= 512 KB` byte-range fetches). |
| **`ui/player/`** | `FullPlayer`, `SyncedVideoPlayer`, `CanvasVideoPlayer`, `ModernLyricsView` (karaoke/letter-wave/blur), `QueuePanel`, `SignalPathDialog`. |

---

## 2. How Video Playback Works in `LastWave-native` (and Why It Can Be Added Safely to Sur Music)

In `LastWave-native`, video is split into **two distinct, lightweight systems**:

### A. Synced Music Video (`SyncedVideoViewModel.kt` + `SyncedVideoPlayer.kt`)
- **Dual-Clock Architecture (Zero Audio Interruption)**:
  - The main audio player (`MusicPlayer`) continues playing the high-quality audio stream uninterrupted.
  - A **separate muted video player** (`ExoPlayer` with `volume = 0f` and `C.TRACK_TYPE_AUDIO` disabled) renders the video frames and stays synced to the audio clock (`alignJob`), compensating for music-video intro skits via `introOffsetMs` (SponsorBlock / alignment).
- **Codec Ranking (`VideoStreamSelection.kt`)**:
  - Ranks **AVC (`h264`)** highest (`rank = 3`) over VP9 (`2`) and other codecs (`0`) because AVC has universal hardware decoding on phones and Macs.
  - Supports quality selection from `144p` up to `2160p (4K)` plus a local DASH MPD manifest (`buildAdaptiveVideoManifest`) for `Auto` quality.
- **Bounded Chunked Streaming (`ChunkedRangeDataSource`)**:
  - Fetches `googlevideo.com` media in `256 KB – 512 KB` byte ranges with the minting client's `User-Agent` to prevent mid-stream `403` errors and stalls.

### B. Animated Canvas / Motion Artwork (`CanvasVideoPlayer.kt` + `data/canvas/`)
- Fetches short, looping muted MP4/HLS motion clips from **Spotify Canvas** (`SpotifyCanvas.kt`), **Apple Music Motion Artwork** (`AppleMusicCanvas.kt`), and **Tidal Canvas** (`TidalCanvas.kt`), cached locally in `CanvasCache`.
- Plays behind Now Playing controls with a subtle dark gradient scrim and caps resolution at `2048x2048`.

### Why Video Crashed Earlier in Sur Music — and How to Add It Cleanly
- Earlier, Sur Music used `AVKit.VideoPlayer` sharing/rebuilding views on un-muted or VP9/unbounded streams.
- On macOS, **Sur Music can add `LastWave-native`-style Music Video cleanly** by:
  1. Using a lightweight `AVPlayerLayer` (`NSViewRepresentable`) instead of heavy `AVPlayerView` controls.
  2. Filtering strictly to **H.264/AVC (`avc1`) `video/mp4`** streams (`<= 1080p`) from `adaptiveFormats` (native Apple Silicon hardware decode).
  3. Keeping the **video `AVPlayer` muted** (`isMuted = true`) and synced to `AudioPlayerEngine`'s clock (`seek` / `rate` / `play` / `pause`), with a toggleable **"Music Video"** mode inside Expanded Now Playing + a **Video Picker / Quality selector** (`360p / 720p / 1080p`).

---

## 3. Feature Comparison: What `LastWave-native` Has vs What Sur Music Has

### Playback & Audio Engine
| Feature | LastWave-native (Android) | Sur Music (macOS) | Status |
|---|---|---|---|
| Online YouTube Music streaming (multi-client InnerTube) | Yes (+ InnerTubeX + PoToken) | Yes (parallel client racing + HLS fallback) | **Have** (PoToken missing) |
| Local audio file playback (MP3/M4A/FLAC/WAV/AIFF) | Yes | Yes | **Have** |
| Pre-buffered Next track & Queue management | Yes | Yes (`preloadedItems`) | **Have** |
| Mac/OS System Volume & Media Keys sync | Yes (`MediaSession`) | Yes (`CoreAudio` + `MPRemoteCommandCenter`) | **Have** |
| Playback Speed & Sleep Timer | Yes | Yes | **Have** |
| **Synced Music Video playback (muted video synced to audio + quality picker)** | **Yes** | **No** (removed earlier) | **Missing** |
| **Animated Canvas / Motion Artwork (Spotify / Apple Music / Tidal)** | **Yes** | **No** | **Missing** |
| **15-band Parametric Equalizer & AutoEQ headphone presets** | **Yes** | **No** | **Missing** |
| **Automix transitions & Crossfade** | **Yes** | **No** | **Missing** |
| **Skip Silence & ReplayGain / LUFS Normalization** | **Yes** | **No** | **Missing** |
| **Pitch control (separate from tempo)** | **Yes** | **No** | **Missing** |
| **Lossless FLAC Addon / Bit-Perfect USB DAC exclusive mode** | **Yes** | **No** | **Missing** |
| **Chunked `<= 512 KB` range proxy (`ChunkedRangeDataSource`)** | **Yes** | **No** (uses direct `AVURLAsset`) | **Missing** |
| **PoToken / BotGuard generation & Cipher deciphering (`faraday`)** | **Yes** | **No** | **Missing** |

### Lyrics & Visuals
| Feature | LastWave-native (Android) | Sur Music (macOS) | Status |
|---|---|---|---|
| Time-synced lyrics (LRCLIB) + click-to-seek | Yes | Yes | **Have** |
| Apple Music depth-of-field blur + 2-line focus | Yes | Yes | **Have** |
| **Multi-provider lyrics (YouLyPlus, Unison, YouTube TTML, Musixmatch/Karaoke word-by-word)** | **Yes** | **No** (LRCLIB only) | **Missing** |
| **Lyrics Romanization (Japanese/Korean/etc.) & Translation** | **Yes** | **No** | **Missing** |
| **Lyrics Timing Offset adjuster (+/- ms)** | **Yes** | **No** | **Missing** |
| **Share Lyrics as Aesthetic Quote Card** | **Yes** | **No** | **Missing** |
| **Theme Palettes / AMOLED / Dynamic Artwork Color Extraction** | **Yes** (19 palettes + Monet) | **Partial** (blurred art + `#FA243C`) | **Partial** |

### Discovery, Library, Accounts & Social
| Feature | LastWave-native (Android) | Sur Music (macOS) | Status |
|---|---|---|---|
| Personalized Home, Quick Picks, Top Picks, Mixes | Yes | Yes | **Have** |
| Unified Search (Artists + Songs) + Voice Search | Yes | Yes | **Have** |
| Artist Detail Page (Top Songs, Albums, Similar Artists) | Yes | Yes | **Have** |
| Offline Downloads (`.m4a`) & Playlists w/ custom cover | Yes | Yes | **Have** |
| Listening History | Yes | Yes | **Have** |
| **Podcasts & Episodes browsing/playback** | **Yes** | **No** | **Missing** |
| **Public Playlist Importers (Spotify, Apple Music, CSV, ListenBrainz)** | **Yes** | **No** | **Missing** |
| **YouTube Music / Spotify Account Login & Bidirectional Sync** | **Yes** | **No** | **Missing** |
| **Embedded ID3/MP4 Tags & `.lrc` File Export on Download** | **Yes** | **No** | **Missing** |
| **Audio Tag Editor (edit title/artist/album/cover on local files)** | **Yes** | **No** | **Missing** |
| **Listen Together (`jam` rooms with friends)** | **Yes** | **No** | **Missing** |
| **Last.fm Scrobbler & Discord Rich Presence** | **Yes** | **No** | **Missing** |
| **Backup & Restore (JSON/DB export)** | **Yes** | **Partial** (`library.json` auto-saved) | **Partial** |

---

## 4. Recommended Additions for Sur Music (Best Fit for macOS)

If you want to bring features from `LastWave-native` into **Sur Music**, the highest-value, cleanest additions are:
1. **Safe Synced Music Video (`AVPlayerLayer` + H.264/AVC `<= 1080p` + Muted Clock Sync)** — lets users watch official music videos inside Now Playing with a quality selector (`360p / 720p / 1080p`) without interrupting audio or crashing.
2. **Spotify / Apple Music Animated Canvas** — subtle looping motion backgrounds in Now Playing & Artist pages.
3. **10/15-Band Equalizer + AutoEQ Presets** (`AVAudioEngine` + `AVAudioUnitEQ`) — native macOS CoreAudio EQ with headphone presets.
4. **Playlist Importer (Spotify / Apple Music URLs & CSV)** + **Backup/Export** — easy migration into Sur Music playlists.
5. **Lyrics Offset (`+/- ms`) & Multi-Source Fallback (TTML / YouTube Captions)** + **Shareable Lyric Card PNG export**.
6. **Discord Rich Presence & Last.fm Scrobbling** — popular desktop music player integrations.
