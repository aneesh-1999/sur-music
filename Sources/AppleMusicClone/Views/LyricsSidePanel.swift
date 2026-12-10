import SwiftUI

/// Apple Music-style Time-Synced Lyrics panel with smooth distance falloff, glow, and click-to-seek.
struct LyricsSidePanel: View {
    @Bindable var player: AudioPlayerEngine
    var preferences: AppPreferences = .shared
    var showOwnBackdrop: Bool = true

    @State private var result: LyricsResult?
    @State private var isLoading = false
    @State private var loadedTrackID: UUID?
    @State private var hoveredLineID: Int?
    @State private var isSelectingQuote = false
    @State private var selectedLineIDs: Set<Int> = []
    @State private var isToolbarVisible = false
    @State private var isPanelHovered = false
    @State private var toolbarHideTask: Task<Void, Never>?
    @State private var translatedLines: [Int: String] = [:]
    @State private var isTranslating = false

    private let translationLanguages: [(code: String, label: String)] = [
        ("", "Off"),
        ("en", "English"),
        ("hi", "Hindi"),
        ("es", "Spanish"),
        ("fr", "French"),
        ("de", "German"),
        ("ja", "Japanese"),
        ("ko", "Korean")
    ]

    private var currentOffsetMs: Double {
        guard let track = player.currentTrack else { return 0 }
        return preferences.lyricsOffsetMs(for: track)
    }

    private var effectiveOffsetSeconds: TimeInterval {
        preferences.effectiveLyricsOffsetMs(for: player.currentTrack) / 1000.0
    }

    var body: some View {
        ZStack {
            if showOwnBackdrop {
                if let track = player.currentTrack {
                    ArtworkView(data: track.artworkData, artworkURL: track.artworkURL, cornerRadius: 0)
                        .blur(radius: 56)
                        .saturation(1.4)
                        .overlay(Color.black.opacity(0.56))
                        .ignoresSafeArea()
                } else {
                    Color.black.opacity(0.75).ignoresSafeArea()
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                if showOwnBackdrop {
                    HStack {
                        Text("Lyrics")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        if let source = result?.source {
                            Text(source)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.55))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(.white.opacity(0.1), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)

                    Divider()
                        .overlay(.white.opacity(0.12))
                }

                if player.currentTrack == nil {
                    ContentUnavailableView(
                        "No Track Playing",
                        systemImage: "quote.bubble",
                        description: Text("Play a song to view synced lyrics.")
                    )
                    .foregroundStyle(.white.opacity(0.75))
                } else if isLoading {
                    SurMusicBrandLoader(message: "Loading synced lyrics...", lightForeground: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let result, !result.lines.isEmpty {
                    if let track = player.currentTrack {
                        lyricsToolbar(result: result, track: track)
                            .padding(.top, 4)
                            .padding(.bottom, 6)
                    }

                    SyncedLyricsListView(
                        result: result,
                        player: player,
                        preferences: preferences,
                        effectiveOffsetSeconds: effectiveOffsetSeconds,
                        currentOffsetMs: currentOffsetMs,
                        hoveredLineID: $hoveredLineID,
                        isSelectingQuote: isSelectingQuote,
                        selectedLineIDs: selectedLineIDs,
                        isPanelHovered: $isPanelHovered,
                        translatedLines: translatedLines,
                        onToggleQuoteLine: { toggleQuoteLineSelection($0) }
                    )
                } else {
                    ContentUnavailableView {
                        Label("Lyrics Unavailable", systemImage: "text.quote")
                    } description: {
                        Text("No synced lyrics were found for this track.")
                    } actions: {
                        Button {
                            loadedTrackID = nil
                            Task { await loadLyricsForCurrentTrack() }
                        } label: {
                            Label("Retry", systemImage: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 7)
                                .liquidGlass(in: Capsule(), interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                    .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .frame(minWidth: 340)
        .onContinuousHover { phase in
            switch phase {
            case .active:
                revealToolbarTemporarily()
            case .ended:
                scheduleToolbarHide(delaySeconds: 1.5)
            }
        }
        .task(id: player.currentTrack?.id) {
            isSelectingQuote = false
            selectedLineIDs.removeAll()
            isToolbarVisible = true
            toolbarHideTask?.cancel()
            await loadLyricsForCurrentTrack()
        }
        .task(id: preferences.lyricsTranslationLanguage) {
            await refreshTranslations()
        }
    }

    private func revealToolbarTemporarily() {
        if !isToolbarVisible {
            withAnimation(.easeInOut(duration: 0.2)) {
                isToolbarVisible = true
            }
        }
        scheduleToolbarHide(delaySeconds: 3.5)
    }

    private func scheduleToolbarHide(delaySeconds: Double) {
        toolbarHideTask?.cancel()
        toolbarHideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard !Task.isCancelled, !isSelectingQuote else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                isToolbarVisible = false
            }
        }
    }

    @ViewBuilder
    private func lyricsToolbar(result: LyricsResult, track: Track) -> some View {
        HStack(spacing: 8) {
            if result.isSynced {
                HStack(spacing: 4) {
                    Button {
                        preferences.setLyricsOffsetMs(currentOffsetMs - 250, for: track)
                        revealToolbarTemporarily()
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("Delay lyrics by 250ms")

                    Button {
                        preferences.setLyricsOffsetMs(0, for: track)
                        revealToolbarTemporarily()
                    } label: {
                        let ms = Int(currentOffsetMs.rounded())
                        Text(ms == 0 ? "Sync 0ms" : (ms > 0 ? "+\(ms)ms" : "\(ms)ms"))
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(ms == 0 ? .white.opacity(0.75) : Color.appleMusicRed)
                    }
                    .buttonStyle(.plain)
                    .help("Reset lyrics timing offset")

                    Button {
                        preferences.setLyricsOffsetMs(currentOffsetMs + 250, for: track)
                        revealToolbarTemporarily()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("Advance lyrics by 250ms")

                    Button {
                        autoSyncLyrics(result: result, track: track)
                        revealToolbarTemporarily()
                    } label: {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help("Auto-check lyrics timing against track duration")
                }
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.white.opacity(0.10), in: Capsule())
            }

            Spacer()

            if isSelectingQuote {
                if !selectedLineIDs.isEmpty {
                    Button {
                        let chosen = result.lines
                            .filter { selectedLineIDs.contains($0.id) }
                            .map(\.text)
                        if !chosen.isEmpty {
                            LyricQuoteWindowController.shared.show(track: track, lines: chosen)
                            isSelectingQuote = false
                            selectedLineIDs.removeAll()
                        }
                    } label: {
                        Text("Create Card (\(selectedLineIDs.count))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.appleMusicRed, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button("Cancel") {
                    isSelectingQuote = false
                    selectedLineIDs.removeAll()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .buttonStyle(.plain)
            } else {
                Button {
                    preferences.lyricsRomanizeEnabled.toggle()
                    revealToolbarTemporarily()
                } label: {
                    Text("Aa")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(preferences.lyricsRomanizeEnabled ? .white : .white.opacity(0.82))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(preferences.lyricsRomanizeEnabled ? Color.appleMusicRed : .white.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Romanize non-Latin lyrics")

                Menu {
                    ForEach(translationLanguages, id: \.code) { lang in
                        Button {
                            preferences.lyricsTranslationLanguage = lang.code
                            Task { await refreshTranslations() }
                            revealToolbarTemporarily()
                        } label: {
                            HStack {
                                Text(lang.label)
                                if preferences.lyricsTranslationLanguage == lang.code {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isTranslating {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.65)
                        } else {
                            Image(systemName: "globe")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(preferences.lyricsTranslationLanguage.isEmpty ? "Translate" : preferences.lyricsTranslationLanguage.uppercased())
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(preferences.lyricsTranslationLanguage.isEmpty ? .white.opacity(0.88) : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(preferences.lyricsTranslationLanguage.isEmpty ? .white.opacity(0.12) : Color.appleMusicRed, in: Capsule())
                    .contentShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .help("Translate lyrics")

                Button {
                    isSelectingQuote = true
                    selectedLineIDs.removeAll()
                } label: {
                    Label("Share Quote", systemImage: "square.and.arrow.up")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Select 1–4 lyric lines to export as a shareable PNG card")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private func toggleQuoteLineSelection(_ id: Int) {
        if selectedLineIDs.contains(id) {
            selectedLineIDs.remove(id)
        } else if selectedLineIDs.count < 4 {
            selectedLineIDs.insert(id)
        }
    }

    private func loadLyricsForCurrentTrack() async {
        guard let track = player.currentTrack else {
            result = nil
            translatedLines = [:]
            loadedTrackID = nil
            return
        }
        guard loadedTrackID != track.id else { return }
        loadedTrackID = track.id
        translatedLines = [:]
        isLoading = true
        let dur = player.duration > 0 ? player.duration : track.duration
        result = await LyricsService.shared.fetchLyrics(
            title: track.title,
            artist: track.artist,
            duration: dur
        )
        isLoading = false
        if let res = result {
            let audioSrc = AppPreferences.AudioSourceKind.detect(from: track).rawValue
            let firstStr = res.firstLineTime.map { String(format: "%.2fs", $0) } ?? "n/a"
            let mismatchStr = res.durationMismatch(for: dur).map { String(format: "%+.2fs", $0) } ?? "n/a"
            print("[LyricsSync] Track='\(track.title)' audioSource=\(audioSrc) lyricsSource='\(res.source)' lines=\(res.lines.count) firstLine=\(firstStr) durMismatch=\(mismatchStr) effectiveOffsetMs=\(Int(preferences.effectiveLyricsOffsetMs(for: track).rounded()))")
        }
        await refreshTranslations()
    }

    private func autoSyncLyrics(result: LyricsResult, track: Track) {
        let dur = player.duration > 0 ? player.duration : track.duration
        guard result.isSynced, dur > 0, let mismatch = result.durationMismatch(for: dur) else { return }
        // If lyrics end after the audio (e.g., music video intro offset), advance lyrics by the excess (clamped).
        if abs(mismatch) > 0.4 {
            let suggestedMs = max(-5000, min(5000, mismatch * 1000.0))
            preferences.setLyricsOffsetMs(suggestedMs, for: track)
            print("[LyricsSync] Auto-sync applied \(Int(suggestedMs.rounded()))ms for '\(track.title)' (durMismatch=\(String(format: "%+.2fs", mismatch)))")
        } else {
            preferences.setLyricsOffsetMs(0, for: track)
            print("[LyricsSync] Auto-sync: '\(track.title)' is already within ±0.4s")
        }
    }

    private func refreshTranslations() async {
        let lang = preferences.lyricsTranslationLanguage
        guard !lang.isEmpty, let lines = result?.lines, !lines.isEmpty else {
            translatedLines = [:]
            return
        }
        isTranslating = true
        let map = await LyricsService.shared.translate(lines: lines, targetLanguage: lang)
        if preferences.lyricsTranslationLanguage == lang {
            translatedLines = map
        }
        isTranslating = false
    }
}

/// Isolated live-clock lyrics list so only the lyrics view updates on playback ticks.
private struct SyncedLyricsListView: View {
    let result: LyricsResult
    @Bindable var player: AudioPlayerEngine
    var preferences: AppPreferences
    let effectiveOffsetSeconds: TimeInterval
    let currentOffsetMs: Double
    @Binding var hoveredLineID: Int?
    let isSelectingQuote: Bool
    let selectedLineIDs: Set<Int>
    @Binding var isPanelHovered: Bool
    let translatedLines: [Int: String]
    let onToggleQuoteLine: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func activeIndex(at t: TimeInterval) -> Int? {
        guard result.isSynced else { return nil }
        var currentIdx: Int?
        for (idx, line) in result.lines.enumerated() {
            if let lineTime = line.time, lineTime <= t {
                currentIdx = idx
            } else {
                break
            }
        }
        return currentIdx
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !player.isPlaying)) { _ in
            let liveTime = player.livePlaybackTime + effectiveOffsetSeconds
            let currentActiveIdx = activeIndex(at: liveTime)

            GeometryReader { geo in
                let bottomPad = max(180, geo.size.height * 0.55)
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 24) {
                            Spacer().frame(height: 18)

                            if result.isSynced,
                               let firstTime = result.firstLineTime,
                               firstTime > 4.0,
                               liveTime < firstTime {
                                InstrumentalDotsView()
                            }

                            ForEach(Array(result.lines.enumerated()), id: \.element.id) { idx, line in
                                let isActive = idx == currentActiveIdx
                                let isNextLine = currentActiveIdx.map { idx == $0 + 1 } ?? false
                                let isHovered = hoveredLineID == line.id
                                let distance = currentActiveIdx.map { abs(idx - $0) } ?? 0
                                let opacity: Double = {
                                    if !result.isSynced { return 0.92 }
                                    if isActive { return 1.0 }
                                    if isHovered { return 0.94 }
                                    if isNextLine { return 0.72 }
                                    switch distance {
                                    case 1: return 0.50
                                    case 2: return 0.34
                                    default: return 0.22
                                    }
                                }()
                                let blurRadius: CGFloat = {
                                    guard result.isSynced, !isActive, !isNextLine, !isHovered, !isPanelHovered else { return 0 }
                                    switch distance {
                                    case 1: return 0.5
                                    case 2: return 1.1
                                    default: return 2.0
                                    }
                                }()

                                let isSelectedForQuote = selectedLineIDs.contains(line.id)

                                VStack(alignment: .leading, spacing: 14) {
                                    HStack(alignment: .center, spacing: 10) {
                                        if isSelectingQuote {
                                            Image(systemName: isSelectedForQuote ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(isSelectedForQuote ? Color.appleMusicRed : .white.opacity(0.45))
                                        }

                                        VStack(alignment: .leading, spacing: 5) {
                                            Group {
                                                if isActive && !isSelectingQuote && preferences.lyricsWordByWord && !line.words.isEmpty {
                                                    KaraokeActiveLineView(
                                                        line: line,
                                                        liveTime: liveTime,
                                                        fontSize: preferences.lyricsFontSize.activeFontSize
                                                    )
                                                } else {
                                                    Text(line.text)
                                                        .font(.system(
                                                            size: isActive ? preferences.lyricsFontSize.activeFontSize : preferences.lyricsFontSize.inactiveFontSize,
                                                            weight: isActive ? .bold : .semibold,
                                                            design: .rounded
                                                        ))
                                                        .foregroundStyle(.white.opacity(isSelectingQuote ? (isSelectedForQuote ? 1.0 : 0.55) : opacity))
                                                }
                                            }
                                            .shadow(color: isActive ? .white.opacity(0.30) : .clear, radius: isActive ? 10 : 0)
                                            .blur(radius: isSelectingQuote ? 0 : blurRadius)
                                            .scaleEffect((isActive && !isSelectingQuote && !reduceMotion) ? 1.03 : 1.0, anchor: .leading)

                                            if preferences.lyricsRomanizeEnabled,
                                               let romanized = LyricsService.romanize(line.text) {
                                                Text(romanized)
                                                    .font(.system(
                                                        size: max(13, (isActive ? preferences.lyricsFontSize.activeFontSize : preferences.lyricsFontSize.inactiveFontSize) * 0.56),
                                                        weight: .medium,
                                                        design: .rounded
                                                    ))
                                                    .foregroundStyle(.white.opacity(isActive ? 0.80 : max(0.28, opacity * 0.72)))
                                                    .blur(radius: isSelectingQuote ? 0 : blurRadius * 0.7)
                                            }

                                            if let translated = translatedLines[line.id] {
                                                Text(translated)
                                                    .font(.system(
                                                        size: max(13, (isActive ? preferences.lyricsFontSize.activeFontSize : preferences.lyricsFontSize.inactiveFontSize) * 0.58),
                                                        weight: .medium,
                                                        design: .rounded
                                                    ))
                                                    .foregroundStyle(Color.appleMusicRed.opacity(isActive ? 0.95 : max(0.40, opacity * 0.85)))
                                                    .blur(radius: isSelectingQuote ? 0 : blurRadius * 0.7)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                        if !isSelectingQuote && isHovered {
                                            Button {
                                                if let track = player.currentTrack {
                                                    LyricQuoteWindowController.shared.show(track: track, lines: [line.text])
                                                }
                                            } label: {
                                                Image(systemName: "quote.opening")
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(.white.opacity(0.85))
                                                    .padding(7)
                                                    .background(.white.opacity(0.14), in: Circle())
                                            }
                                            .buttonStyle(.plain)
                                            .help("Share this lyric line as a card")
                                            .transition(.opacity)
                                        }
                                    }

                                    // 3-dot instrumental gap indicator when pause between lines > 4.5s
                                    if isActive,
                                       idx + 1 < result.lines.count,
                                       let curT = line.time,
                                       let nextT = result.lines[idx + 1].time,
                                       (nextT - curT) > 4.5,
                                       liveTime > curT + 2.0 {
                                        InstrumentalDotsView()
                                    }
                                }
                                .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.84), value: currentActiveIdx)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isHovered)
                                .id(line.id)
                                .contentShape(Rectangle())
                                .onHover { hovering in
                                    hoveredLineID = hovering ? line.id : (hoveredLineID == line.id ? nil : hoveredLineID)
                                }
                                .onTapGesture {
                                    if isSelectingQuote {
                                        onToggleQuoteLine(line.id)
                                    } else if let time = line.time {
                                        player.seek(to: max(0, time - (currentOffsetMs / 1000.0)))
                                    }
                                }
                            }

                            Spacer().frame(height: bottomPad)
                        }
                        .padding(.horizontal, 26)
                    }
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.05),
                                .init(color: .black, location: 0.90),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .onAppear {
                        if let idx = currentActiveIdx, result.lines.indices.contains(idx) {
                            proxy.scrollTo(result.lines[idx].id, anchor: UnitPoint(x: 0.5, y: 0.34))
                        }
                    }
                    .onChange(of: currentActiveIdx) { _, newIdx in
                        guard preferences.lyricsAutoScroll,
                              let newIdx,
                              result.lines.indices.contains(newIdx) else { return }
                        let targetID = result.lines[newIdx].id
                        withAnimation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.88)) {
                            proxy.scrollTo(targetID, anchor: UnitPoint(x: 0.5, y: 0.34))
                        }
                    }
                }
            }
            .onHover { hovering in
                isPanelHovered = hovering
            }
        }
    }
}

private struct InstrumentalDotsView: View {
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(.white.opacity(pulse ? 0.85 : 0.35))
                    .frame(width: 8, height: 8)
                    .scaleEffect(pulse ? 1.15 : 0.9)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever(autoreverses: true).delay(Double(i) * 0.18),
                        value: pulse
                    )
            }
        }
        .padding(.vertical, 4)
        .onAppear {
            guard !reduceMotion else { return }
            pulse = true
        }
    }
}

/// Renders only the currently active lyric line using the exact same live clock as `SyncedLyricsListView`.
private struct KaraokeActiveLineView: View {
    let line: LyricLine
    let liveTime: TimeInterval
    let fontSize: CGFloat

    var body: some View {
        Text(attributedWords(at: liveTime))
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
    }

    private func attributedWords(at t: TimeInterval) -> AttributedString {
        var result = AttributedString()
        for (idx, word) in line.words.enumerated() {
            var part = AttributedString(idx == 0 ? word.text : " \(word.text)")
            let wordOpacity: Double
            if t >= word.endTime {
                wordOpacity = 1.0
            } else if t >= word.time {
                let span = max(0.05, word.endTime - word.time)
                let progress = min(1.0, max(0.0, (t - word.time) / span))
                wordOpacity = 0.42 + 0.58 * progress
            } else {
                wordOpacity = 0.36
            }
            part.foregroundColor = .white.opacity(wordOpacity)
            result.append(part)
        }
        return result
    }
}
