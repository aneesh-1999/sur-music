import AppKit
import Foundation
import Observation
import SwiftUI

enum AccentTheme: String, CaseIterable, Identifiable, Sendable {
    case electricViolet = "Electric Violet"
    case auroraTeal = "Aurora Teal"
    case sunsetCoral = "Sunset Coral"
    case cobaltBlue = "Cobalt Blue"
    case crimson = "Crimson"
    case emeraldMint = "Emerald Mint"
    case amberGold = "Amber Gold"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .electricViolet: return Color(red: 124 / 255, green: 92 / 255, blue: 255 / 255)
        case .auroraTeal: return Color(red: 0 / 255, green: 210 / 255, blue: 184 / 255)
        case .sunsetCoral: return Color(red: 255 / 255, green: 107 / 255, blue: 53 / 255)
        case .cobaltBlue: return Color(red: 59 / 255, green: 130 / 255, blue: 246 / 255)
        case .crimson: return Color(red: 250 / 255, green: 36 / 255, blue: 60 / 255)
        case .emeraldMint: return Color(red: 16 / 255, green: 185 / 255, blue: 129 / 255)
        case .amberGold: return Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255)
        }
    }
}

enum AppSurfaceStyle: String, CaseIterable, Identifiable, Sendable {
    case system = "System"
    case dark = "Dark"
    case plainBlack = "Plain Black"
    case midnightGlass = "Midnight Glass"
    case light = "Light"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .plainBlack: return "Pure Black"
        default: return rawValue
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark, .plainBlack, .midnightGlass: return .dark
        }
    }

    var previewColor: Color {
        switch self {
        case .system: return Color.gray.opacity(0.45)
        case .dark: return Color(white: 0.14)
        case .plainBlack: return .black
        case .midnightGlass: return Color(red: 0.05, green: 0.06, blue: 0.14)
        case .light: return Color(white: 0.94)
        }
    }
}

enum LyricsFontScale: String, CaseIterable, Sendable {
    case compact = "Compact"
    case standard = "Standard"
    case large = "Large"

    var activeFontSize: CGFloat {
        switch self {
        case .compact: return 26
        case .standard: return 31
        case .large: return 36
        }
    }

    var inactiveFontSize: CGFloat {
        switch self {
        case .compact: return 20
        case .standard: return 23
        case .large: return 27
        }
    }
}

enum VideoQualityPreference: String, CaseIterable, Sendable {
    case highest = "Highest (4K)"
    case p2160 = "4K UHD"
    case p1440 = "1440p QHD"
    case p1080 = "1080p HD"
    case p720 = "720p HD"
    case p480 = "480p"
    case p360 = "360p"

    var targetHeight: Int? {
        switch self {
        case .highest: return nil
        case .p2160: return 2160
        case .p1440: return 1440
        case .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        case .p360: return 360
        }
    }
}

enum MacAppIcon: String, CaseIterable, Identifiable, Sendable {
    case obsidianBlack = "obsidian_black"
    case pureWhite = "pure_white"
    case electricViolet = "electric_violet"
    case midnightBlue = "midnight_blue"
    case graphite = "graphite"
    case crimson = "crimson"
    case emerald = "emerald"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .obsidianBlack: return "Black & White"
        case .pureWhite: return "Light"
        case .electricViolet: return "Violet"
        case .midnightBlue: return "Midnight Blue"
        case .graphite: return "Graphite"
        case .crimson: return "Red"
        case .emerald: return "Green"
        }
    }
}

enum MiniPlayerLayout: String, CaseIterable, Identifiable, Sendable {
    case standard = "Full Bar"
    case compact = "Compact"
    case artworkOnly = "Artwork"

    var id: String { rawValue }
}

/// Persistent user preferences for Sur Music.
@MainActor
@Observable
final class AppPreferences {
    static let shared = AppPreferences()

    private enum Keys {
        static let lyricsAutoScroll = "surmusic.lyricsAutoScroll"
        static let lyricsFontSize = "surmusic.lyricsFontSize"
        static let preferredVideoQuality = "surmusic.preferredVideoQuality"
        static let videoPlaybackMode = "surmusic.videoPlaybackMode"
        static let isSidebarCollapsed = "surmusic.isSidebarCollapsed"
        static let miniPlayerLarge = "surmusic.miniPlayerLarge"
        static let selectedAppIcon = "surmusic.selectedAppIcon"
        static let animatedCanvasEnabled = "surmusic.animatedCanvasEnabled"
        static let crossfadeSeconds = "surmusic.crossfadeSeconds"
        static let automixEnabled = "surmusic.automixEnabled"
        static let lyricsOffsetsMs = "surmusic.lyricsOffsetsMs"
        static let lyricsBaseCorrectionMs = "surmusic.lyricsBaseCorrectionMs"
        static let hasCompletedOnboarding = "surmusic.hasCompletedOnboarding"
        static let userDisplayName = "surmusic.userDisplayName"
        static let accentTheme = "surmusic.accentTheme"
        static let surfaceStyle = "surmusic.surfaceStyle"
        static let lyricsWordByWord = "surmusic.lyricsWordByWord"
        static let lastPlaybackTrackKey = "surmusic.lastPlaybackTrackKey"
        static let lastPlaybackTime = "surmusic.lastPlaybackTime"
        static let jiosaavnEnabled = "surmusic.jiosaavnEnabled"
        static let normalizeVolume = "surmusic.normalizeVolume"
        static let skipSilenceEnabled = "surmusic.skipSilenceEnabled"
        static let discordPresenceEnabled = "surmusic.discordPresenceEnabled"
        static let discordClientID = "surmusic.discordClientID"
        static let lyricsRomanizeEnabled = "surmusic.lyricsRomanizeEnabled"
        static let lyricsTranslationLanguage = "surmusic.lyricsTranslationLanguage"
        static let uiScale = "surmusic.uiScale"
        static let miniPlayerLayout = "surmusic.miniPlayerLayout"
        static let artworkThemingEnabled = "surmusic.artworkThemingEnabled"
    }

    var lyricsAutoScroll: Bool {
        didSet {
            UserDefaults.standard.set(lyricsAutoScroll, forKey: Keys.lyricsAutoScroll)
        }
    }

    var lyricsFontSize: LyricsFontScale {
        didSet {
            UserDefaults.standard.set(lyricsFontSize.rawValue, forKey: Keys.lyricsFontSize)
        }
    }

    var preferredVideoQuality: VideoQualityPreference {
        didSet {
            UserDefaults.standard.set(preferredVideoQuality.rawValue, forKey: Keys.preferredVideoQuality)
        }
    }

    var animatedCanvasEnabled: Bool {
        didSet {
            UserDefaults.standard.set(animatedCanvasEnabled, forKey: Keys.animatedCanvasEnabled)
        }
    }

    var jiosaavnEnabled: Bool {
        didSet {
            UserDefaults.standard.set(jiosaavnEnabled, forKey: Keys.jiosaavnEnabled)
        }
    }

    var normalizeVolume: Bool {
        didSet {
            UserDefaults.standard.set(normalizeVolume, forKey: Keys.normalizeVolume)
        }
    }

    var skipSilenceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(skipSilenceEnabled, forKey: Keys.skipSilenceEnabled)
        }
    }

    var discordPresenceEnabled: Bool {
        didSet {
            UserDefaults.standard.set(discordPresenceEnabled, forKey: Keys.discordPresenceEnabled)
        }
    }

    var discordClientID: String {
        didSet {
            UserDefaults.standard.set(discordClientID, forKey: Keys.discordClientID)
        }
    }

    var lyricsRomanizeEnabled: Bool {
        didSet {
            UserDefaults.standard.set(lyricsRomanizeEnabled, forKey: Keys.lyricsRomanizeEnabled)
        }
    }

    var lyricsTranslationLanguage: String {
        didSet {
            UserDefaults.standard.set(lyricsTranslationLanguage, forKey: Keys.lyricsTranslationLanguage)
        }
    }

    var uiScale: Double {
        didSet {
            let clamped = min(max(uiScale, 0.85), 1.25)
            if clamped != uiScale {
                uiScale = clamped
                return
            }
            UserDefaults.standard.set(uiScale, forKey: Keys.uiScale)
        }
    }

    var miniPlayerLayout: MiniPlayerLayout {
        didSet {
            UserDefaults.standard.set(miniPlayerLayout.rawValue, forKey: Keys.miniPlayerLayout)
        }
    }

    /// Crossfade duration in seconds (0 = Off, 2, 3, 5, 8).
    var crossfadeSeconds: Double {
        didSet {
            UserDefaults.standard.set(crossfadeSeconds, forKey: Keys.crossfadeSeconds)
        }
    }

    /// Smart Automix: monitors outro energy to start dual-player overlap early without quiet gaps.
    var automixEnabled: Bool {
        didSet {
            UserDefaults.standard.set(automixEnabled, forKey: Keys.automixEnabled)
        }
    }

    /// Global base correction in milliseconds (default +180 ms), configurable by user.
    var lyricsBaseCorrectionMs: Double {
        didSet {
            UserDefaults.standard.set(lyricsBaseCorrectionMs, forKey: Keys.lyricsBaseCorrectionMs)
        }
    }

    /// Per-track lyrics timing offsets in milliseconds.
    var lyricsOffsetsMs: [String: Double] {
        didSet {
            UserDefaults.standard.set(lyricsOffsetsMs, forKey: Keys.lyricsOffsetsMs)
        }
    }

    var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
        }
    }

    var userDisplayName: String {
        didSet {
            UserDefaults.standard.set(userDisplayName, forKey: Keys.userDisplayName)
        }
    }

    var accentTheme: AccentTheme {
        didSet {
            UserDefaults.standard.set(accentTheme.rawValue, forKey: Keys.accentTheme)
        }
    }

    var surfaceStyle: AppSurfaceStyle {
        didSet {
            UserDefaults.standard.set(surfaceStyle.rawValue, forKey: Keys.surfaceStyle)
        }
    }

    var artworkThemingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(artworkThemingEnabled, forKey: Keys.artworkThemingEnabled)
        }
    }

    enum VideoPlaybackMode: String, CaseIterable, Sendable {
        case smooth = "Smooth"
        case hdYouTube = "HD (YouTube player)"

        var subtitle: String? {
            switch self {
            case .smooth: return "Fast native playback"
            case .hdYouTube: return "Higher quality, may load slower"
            }
        }
    }

    var videoPlaybackMode: VideoPlaybackMode {
        didSet {
            UserDefaults.standard.set(videoPlaybackMode.rawValue, forKey: Keys.videoPlaybackMode)
        }
    }

    var isSidebarCollapsed: Bool {
        didSet {
            UserDefaults.standard.set(isSidebarCollapsed, forKey: Keys.isSidebarCollapsed)
        }
    }

    var miniPlayerLarge: Bool {
        didSet {
            UserDefaults.standard.set(miniPlayerLarge, forKey: Keys.miniPlayerLarge)
        }
    }

    var selectedAppIcon: MacAppIcon {
        didSet {
            UserDefaults.standard.set(selectedAppIcon.rawValue, forKey: Keys.selectedAppIcon)
            applyDockIcon(selectedAppIcon)
        }
    }

    var lyricsWordByWord: Bool {
        didSet {
            UserDefaults.standard.set(lyricsWordByWord, forKey: Keys.lyricsWordByWord)
        }
    }

    var lastPlaybackTrackKey: String
    var lastPlaybackTime: TimeInterval

    func playbackKey(for track: Track) -> String {
        track.videoId ?? track.url.absoluteString
    }

    func savePlaybackPosition(track: Track?, time: TimeInterval) {
        guard let track else { return }
        let key = playbackKey(for: track)
        let clamped = max(0, time)
        lastPlaybackTrackKey = key
        lastPlaybackTime = clamped
        UserDefaults.standard.set(key, forKey: Keys.lastPlaybackTrackKey)
        UserDefaults.standard.set(clamped, forKey: Keys.lastPlaybackTime)
    }

    func savedPlaybackTime(for track: Track) -> TimeInterval {
        let key = playbackKey(for: track)
        guard lastPlaybackTrackKey == key else { return 0 }
        return max(0, lastPlaybackTime)
    }

    enum AudioSourceKind: String {
        case local = "Local File"
        case jiosaavn = "JioSaavn"
        case youtube = "YouTube"

        static func detect(from track: Track?) -> AudioSourceKind {
            guard let track else { return .local }
            if !track.isOnline { return .local }
            let urlStr = track.url.absoluteString.lowercased()
            if urlStr.contains("saavn") || urlStr.contains("jiosaavn") || (track.videoId ?? "").hasPrefix("saavn_") {
                return .jiosaavn
            }
            return .youtube
        }
    }

    func sourceBaseOffsetMs(for kind: AudioSourceKind) -> Double {
        switch kind {
        case .local: return 0
        case .jiosaavn: return 0
        case .youtube: return 0
        }
    }

    func effectiveLyricsOffsetMs(for track: Track?) -> Double {
        let trackOffset = track.map { lyricsOffsetMs(for: $0) } ?? 0
        let sourceOffset = sourceBaseOffsetMs(for: AudioSourceKind.detect(from: track))
        return lyricsBaseCorrectionMs + sourceOffset + trackOffset
    }

    func lyricsOffsetMs(for track: Track) -> Double {
        lyricsOffsetsMs[trackOffsetKey(for: track)] ?? 0
    }

    func setLyricsOffsetMs(_ ms: Double, for track: Track) {
        let key = trackOffsetKey(for: track)
        let clamped = max(-10000, min(10000, ms))
        if abs(clamped) < 1 {
            lyricsOffsetsMs.removeValue(forKey: key)
        } else {
            lyricsOffsetsMs[key] = clamped
        }
    }

    private func trackOffsetKey(for track: Track) -> String {
        "\(track.title.lowercased())::\(track.artist.lowercased())"
    }

    func appIconImage(for icon: MacAppIcon) -> NSImage? {
        if let url = Bundle.main.url(forResource: icon.rawValue, withExtension: "png", subdirectory: "AppIcons"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let devURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/AppIcons/\(icon.rawValue).png")
        return NSImage(contentsOf: devURL)
    }

    func applyDockIcon(_ icon: MacAppIcon) {
        if let img = appIconImage(for: icon) {
            NSApplication.shared.applicationIconImage = img
        }
    }

    @discardableResult
    func applyIconToAppBundle(_ icon: MacAppIcon) -> Bool {
        guard let img = appIconImage(for: icon) else { return false }
        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app") else { return false }
        return NSWorkspace.shared.setIcon(img, forFile: bundlePath, options: [])
    }

    @discardableResult
    func resetAppBundleIcon() -> Bool {
        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app") else { return false }
        let cleared = NSWorkspace.shared.setIcon(nil, forFile: bundlePath, options: [])
        selectedAppIcon = .obsidianBlack
        return cleared
    }

    private init() {
        if UserDefaults.standard.object(forKey: Keys.lyricsAutoScroll) != nil {
            self.lyricsAutoScroll = UserDefaults.standard.bool(forKey: Keys.lyricsAutoScroll)
        } else {
            self.lyricsAutoScroll = true
        }

        if let raw = UserDefaults.standard.string(forKey: Keys.lyricsFontSize),
           let scale = LyricsFontScale(rawValue: raw) {
            self.lyricsFontSize = scale
        } else {
            self.lyricsFontSize = .standard
        }

        if let rawQ = UserDefaults.standard.string(forKey: Keys.preferredVideoQuality),
           let q = VideoQualityPreference(rawValue: rawQ) {
            self.preferredVideoQuality = q
        } else {
            self.preferredVideoQuality = .p1080
        }

        if UserDefaults.standard.object(forKey: Keys.animatedCanvasEnabled) != nil {
            self.animatedCanvasEnabled = UserDefaults.standard.bool(forKey: Keys.animatedCanvasEnabled)
        } else {
            self.animatedCanvasEnabled = true
        }

        if UserDefaults.standard.object(forKey: Keys.jiosaavnEnabled) != nil {
            self.jiosaavnEnabled = UserDefaults.standard.bool(forKey: Keys.jiosaavnEnabled)
        } else {
            self.jiosaavnEnabled = true
        }

        if UserDefaults.standard.object(forKey: Keys.normalizeVolume) != nil {
            self.normalizeVolume = UserDefaults.standard.bool(forKey: Keys.normalizeVolume)
        } else {
            self.normalizeVolume = true
        }

        self.skipSilenceEnabled = UserDefaults.standard.bool(forKey: Keys.skipSilenceEnabled)

        if UserDefaults.standard.object(forKey: Keys.discordPresenceEnabled) != nil {
            self.discordPresenceEnabled = UserDefaults.standard.bool(forKey: Keys.discordPresenceEnabled)
        } else {
            self.discordPresenceEnabled = true
        }

        self.discordClientID = UserDefaults.standard.string(forKey: Keys.discordClientID) ?? ""

        self.lyricsRomanizeEnabled = UserDefaults.standard.bool(forKey: Keys.lyricsRomanizeEnabled)
        self.lyricsTranslationLanguage = UserDefaults.standard.string(forKey: Keys.lyricsTranslationLanguage) ?? ""

        if UserDefaults.standard.object(forKey: Keys.uiScale) != nil {
            let savedScale = UserDefaults.standard.double(forKey: Keys.uiScale)
            self.uiScale = savedScale > 0 ? min(max(savedScale, 0.85), 1.25) : 1.0
        } else {
            self.uiScale = 1.0
        }

        if let rawLayout = UserDefaults.standard.string(forKey: Keys.miniPlayerLayout),
           let layout = MiniPlayerLayout(rawValue: rawLayout) {
            self.miniPlayerLayout = layout
        } else {
            self.miniPlayerLayout = .standard
        }

        if UserDefaults.standard.object(forKey: Keys.crossfadeSeconds) != nil {
            self.crossfadeSeconds = max(0, min(12, UserDefaults.standard.double(forKey: Keys.crossfadeSeconds)))
        } else {
            self.crossfadeSeconds = 3.0
        }
        self.automixEnabled = UserDefaults.standard.bool(forKey: Keys.automixEnabled)

        if UserDefaults.standard.object(forKey: Keys.lyricsBaseCorrectionMs) != nil {
            self.lyricsBaseCorrectionMs = UserDefaults.standard.double(forKey: Keys.lyricsBaseCorrectionMs)
        } else {
            self.lyricsBaseCorrectionMs = 180
        }

        if let savedOffsets = UserDefaults.standard.dictionary(forKey: Keys.lyricsOffsetsMs) as? [String: Double] {
            self.lyricsOffsetsMs = savedOffsets
        } else {
            self.lyricsOffsetsMs = [:]
        }

        self.isSidebarCollapsed = UserDefaults.standard.bool(forKey: Keys.isSidebarCollapsed)
        self.miniPlayerLarge = UserDefaults.standard.bool(forKey: Keys.miniPlayerLarge)
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: Keys.hasCompletedOnboarding)
        self.userDisplayName = UserDefaults.standard.string(forKey: Keys.userDisplayName) ?? ""

        if let savedVideoMode = UserDefaults.standard.string(forKey: Keys.videoPlaybackMode),
           let parsedVideoMode = VideoPlaybackMode(rawValue: savedVideoMode) {
            self.videoPlaybackMode = parsedVideoMode
        } else {
            self.videoPlaybackMode = .smooth
        }

        if let rawIcon = UserDefaults.standard.string(forKey: Keys.selectedAppIcon),
           let icon = MacAppIcon(rawValue: rawIcon) {
            self.selectedAppIcon = icon
        } else {
            self.selectedAppIcon = .obsidianBlack
        }

        if let rawTheme = UserDefaults.standard.string(forKey: Keys.accentTheme),
           let theme = AccentTheme(rawValue: rawTheme) {
            self.accentTheme = theme
        } else {
            self.accentTheme = .electricViolet
        }

        if let rawSurface = UserDefaults.standard.string(forKey: Keys.surfaceStyle),
           let surface = AppSurfaceStyle(rawValue: rawSurface) {
            self.surfaceStyle = surface
        } else {
            self.surfaceStyle = .system
        }

        if UserDefaults.standard.object(forKey: Keys.lyricsWordByWord) != nil {
            self.lyricsWordByWord = UserDefaults.standard.bool(forKey: Keys.lyricsWordByWord)
        } else {
            self.lyricsWordByWord = true
        }

        self.lastPlaybackTrackKey = UserDefaults.standard.string(forKey: Keys.lastPlaybackTrackKey) ?? ""
        self.lastPlaybackTime = UserDefaults.standard.double(forKey: Keys.lastPlaybackTime)
        if UserDefaults.standard.object(forKey: Keys.artworkThemingEnabled) != nil {
            self.artworkThemingEnabled = UserDefaults.standard.bool(forKey: Keys.artworkThemingEnabled)
        } else {
            self.artworkThemingEnabled = true
        }
    }
}
