import Foundation
import CryptoKit
import Observation
import SwiftUI
import WebKit

/// Manages YouTube Music & Spotify web session login and bidirectional library/playlist sync.
@MainActor
@Observable
final class AccountSyncService {
    static let shared = AccountSyncService()

    enum Provider: String, Identifiable, Sendable {
        case youtubeMusic = "YouTube Music"
        case spotify = "Spotify"
        var id: String { rawValue }

        var loginURL: URL {
            switch self {
            case .youtubeMusic: return URL(string: "https://music.youtube.com")!
            case .spotify: return URL(string: "https://accounts.spotify.com/en/login?continue=https%3A%2F%2Fopen.spotify.com%2F")!
            }
        }
    }

    private enum Keys {
        static let ytCookie = "surmusic.sync.yt.cookie"
        static let ytSapisid = "surmusic.sync.yt.sapisid"
        static let ytAccount = "surmusic.sync.yt.account"
        static let spCookie = "surmusic.sync.sp.cookie"
        static let spAccount = "surmusic.sync.sp.account"
        static let lastSyncDate = "surmusic.sync.lastDate"
    }

    var ytMusicConnected: Bool = false
    var ytMusicAccountLabel: String = ""
    var spotifyConnected: Bool = false
    var spotifyAccountLabel: String = ""

    var isSyncing = false
    var syncStatusMessage: String?
    var lastSyncedAt: Date?

    private var ytCookieHeader: String = ""
    private var ytSapisid: String = ""
    private var spotifyCookieHeader: String = ""

    private init() {
        let defaults = UserDefaults.standard

        // Migrate any legacy UserDefaults cookies into Apple Keychain and purge UserDefaults immediately
        if let legacyYTCookie = defaults.string(forKey: Keys.ytCookie), !legacyYTCookie.isEmpty {
            KeychainStore.save(legacyYTCookie, account: Keys.ytCookie)
            defaults.removeObject(forKey: Keys.ytCookie)
        }
        if let legacyYTSapisid = defaults.string(forKey: Keys.ytSapisid), !legacyYTSapisid.isEmpty {
            KeychainStore.save(legacyYTSapisid, account: Keys.ytSapisid)
            defaults.removeObject(forKey: Keys.ytSapisid)
        }
        if let legacySPCookie = defaults.string(forKey: Keys.spCookie), !legacySPCookie.isEmpty {
            KeychainStore.save(legacySPCookie, account: Keys.spCookie)
            defaults.removeObject(forKey: Keys.spCookie)
        }

        self.ytCookieHeader = KeychainStore.load(account: Keys.ytCookie) ?? ""
        self.ytSapisid = KeychainStore.load(account: Keys.ytSapisid) ?? ""
        self.ytMusicAccountLabel = defaults.string(forKey: Keys.ytAccount) ?? ""
        self.ytMusicConnected = !ytCookieHeader.isEmpty && !ytSapisid.isEmpty

        self.spotifyCookieHeader = KeychainStore.load(account: Keys.spCookie) ?? ""
        self.spotifyAccountLabel = defaults.string(forKey: Keys.spAccount) ?? ""
        self.spotifyConnected = !spotifyCookieHeader.isEmpty

        if let ts = defaults.object(forKey: Keys.lastSyncDate) as? Double {
            self.lastSyncedAt = Date(timeIntervalSince1970: ts)
        }

        let initialCookie = ytMusicConnected ? ytCookieHeader : nil
        let initialSapisid = ytMusicConnected ? ytSapisid : nil
        Task {
            await LastWaveOnlineService.shared.updateYouTubeAuth(cookie: initialCookie, sapisid: initialSapisid)
        }
    }

    func completeLogin(provider: Provider, cookies: [HTTPCookie]) -> Bool {
        switch provider {
        case .youtubeMusic:
            let ytCookies = cookies.filter {
                $0.domain.contains("youtube.com") || $0.domain.contains("google.com")
            }
            guard let sapisidCookie = ytCookies.first(where: { $0.name == "SAPISID" || $0.name == "__Secure-3PAPISID" }),
                  !sapisidCookie.value.isEmpty
            else { return false }

            let header = ytCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            ytCookieHeader = header
            ytSapisid = sapisidCookie.value
            ytMusicConnected = true
            ytMusicAccountLabel = "Signed In (Keychain)"
            KeychainStore.save(header, account: Keys.ytCookie)
            KeychainStore.save(ytSapisid, account: Keys.ytSapisid)
            UserDefaults.standard.set(ytMusicAccountLabel, forKey: Keys.ytAccount)
            syncStatusMessage = "Connected to YouTube Music (saved in Keychain)."
            Task {
                await LastWaveOnlineService.shared.updateYouTubeAuth(cookie: header, sapisid: sapisidCookie.value)
            }
            return true

        case .spotify:
            let spCookies = cookies.filter { $0.domain.contains("spotify.com") }
            guard spCookies.contains(where: { $0.name == "sp_dc" && !$0.value.isEmpty }) else {
                return false
            }
            let header = spCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            spotifyCookieHeader = header
            spotifyConnected = true
            spotifyAccountLabel = "Signed In (Keychain)"
            KeychainStore.save(header, account: Keys.spCookie)
            UserDefaults.standard.set(spotifyAccountLabel, forKey: Keys.spAccount)
            syncStatusMessage = "Connected to Spotify (saved in Keychain)."
            return true
        }
    }

    func completeLoginWithCookieHeader(provider: Provider, rawHeader: String) -> Bool {
        let trimmed = rawHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        // Parse "KEY=VALUE; KEY2=VALUE2"
        var parsed: [String: String] = [:]
        for part in trimmed.split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1)
            if pair.count == 2 {
                let k = pair[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let v = pair[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !k.isEmpty && !v.isEmpty {
                    parsed[k] = v
                }
            }
        }

        switch provider {
        case .youtubeMusic:
            let sapisid = parsed["SAPISID"] ?? parsed["__Secure-3PAPISID"] ?? ""
            guard !sapisid.isEmpty else { return false }
            ytCookieHeader = trimmed
            ytSapisid = sapisid
            ytMusicConnected = true
            ytMusicAccountLabel = "Signed In (Keychain)"
            KeychainStore.save(trimmed, account: Keys.ytCookie)
            KeychainStore.save(sapisid, account: Keys.ytSapisid)
            UserDefaults.standard.set(ytMusicAccountLabel, forKey: Keys.ytAccount)
            syncStatusMessage = "Connected to YouTube Music (saved in Keychain)."
            Task {
                await LastWaveOnlineService.shared.updateYouTubeAuth(cookie: trimmed, sapisid: sapisid)
            }
            return true

        case .spotify:
            guard let spDc = parsed["sp_dc"], !spDc.isEmpty else { return false }
            spotifyCookieHeader = trimmed
            spotifyConnected = true
            spotifyAccountLabel = "Signed In (Keychain)"
            KeychainStore.save(trimmed, account: Keys.spCookie)
            UserDefaults.standard.set(spotifyAccountLabel, forKey: Keys.spAccount)
            syncStatusMessage = "Connected to Spotify (saved in Keychain)."
            return true
        }
    }

    func signOut(provider: Provider) {
        switch provider {
        case .youtubeMusic:
            ytCookieHeader = ""
            ytSapisid = ""
            ytMusicConnected = false
            ytMusicAccountLabel = ""
            KeychainStore.delete(account: Keys.ytCookie)
            KeychainStore.delete(account: Keys.ytSapisid)
            UserDefaults.standard.removeObject(forKey: Keys.ytCookie)
            UserDefaults.standard.removeObject(forKey: Keys.ytSapisid)
            UserDefaults.standard.removeObject(forKey: Keys.ytAccount)
            Task {
                await LastWaveOnlineService.shared.updateYouTubeAuth(cookie: nil, sapisid: nil)
            }
        case .spotify:
            spotifyCookieHeader = ""
            spotifyConnected = false
            spotifyAccountLabel = ""
            KeychainStore.delete(account: Keys.spCookie)
            UserDefaults.standard.removeObject(forKey: Keys.spCookie)
            UserDefaults.standard.removeObject(forKey: Keys.spAccount)
        }
        syncStatusMessage = "Signed out of \(provider.rawValue)."
    }

    // MARK: - YouTube Music Bidirectional Sync

    func syncYouTubeMusic(into library: MusicLibraryStore) async {
        guard ytMusicConnected, !ytCookieHeader.isEmpty, !ytSapisid.isEmpty else {
            syncStatusMessage = "Sign in to YouTube Music first."
            return
        }

        isSyncing = true
        syncStatusMessage = "Syncing YouTube Music library..."
        defer { isSyncing = false }

        var importedTracksCount = 0
        if let likedTracks = await fetchYouTubeMusicBrowseTracks(browseId: "FEmusic_liked_videos") {
            for t in likedTracks {
                _ = library.addOnlineTrack(t, favorite: true)
            }
            let added = mergePlaylist(name: "YouTube Music Liked Songs", tracks: likedTracks, into: library)
            importedTracksCount += added
        }

        if let historyTracks = await fetchYouTubeMusicBrowseTracks(browseId: "FEmusic_history") {
            for t in historyTracks.prefix(30).reversed() {
                let stored = library.addOnlineTrack(t)
                library.recordPlayback(of: stored)
            }
        }

        if let playlists = await fetchYouTubeMusicPlaylists() {
            for pl in playlists.prefix(8) {
                if let tracks = await fetchYouTubeMusicBrowseTracks(browseId: pl.browseId), !tracks.isEmpty {
                    importedTracksCount += mergePlaylist(name: pl.title, tracks: tracks, into: library)
                }
            }
        }

        let now = Date()
        lastSyncedAt = now
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Keys.lastSyncDate)
        syncStatusMessage = importedTracksCount > 0
            ? "Synced \(importedTracksCount) tracks from YouTube Music."
            : "YouTube Music library is up to date."
    }

    /// Bidirectional Like/Unlike sync back to YouTube Music when signed in.
    func setYouTubeMusicLike(videoId: String, liked: Bool) async {
        guard ytMusicConnected, !ytCookieHeader.isEmpty, !ytSapisid.isEmpty else { return }
        let action = liked ? "like/like" : "like/removelike"
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/\(action)?prettyPrint=false") else { return }
        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20260101.01.00"
                ]
            ],
            "target": ["videoId": videoId]
        ]
        _ = try? await postYouTubeAuthJSON(url: url, body: body)
    }

    // MARK: - Spotify Sync

    func syncSpotifyLikedSongs(into library: MusicLibraryStore) async {
        guard spotifyConnected, !spotifyCookieHeader.isEmpty else {
            syncStatusMessage = "Sign in to Spotify first."
            return
        }

        isSyncing = true
        syncStatusMessage = "Syncing Spotify Liked Songs..."
        defer { isSyncing = false }

        guard let token = await fetchSpotifyWebAccessToken() else {
            syncStatusMessage = "Spotify session expired. Please sign in again."
            return
        }

        if let profileName = await fetchSpotifyProfileName(token: token) {
            spotifyAccountLabel = profileName
            UserDefaults.standard.set(profileName, forKey: Keys.spAccount)
        }

        let likedItems = await fetchSpotifyLikedItems(token: token)
        var resolvedTracks: [Track] = []
        for item in likedItems.prefix(40) {
            if let matches = try? await LastWaveOnlineService.shared.searchSongs(query: "\(item.title) \(item.artist)", limit: 1),
               let first = matches.first {
                resolvedTracks.append(first)
            }
        }

        let added = mergePlaylist(name: "Spotify Liked Songs", tracks: resolvedTracks, into: library)
        let now = Date()
        lastSyncedAt = now
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Keys.lastSyncDate)
        syncStatusMessage = added > 0
            ? "Synced \(added) tracks from Spotify Liked Songs."
            : "Spotify Liked Songs are up to date."
    }

    // MARK: - Helpers

    private func mergePlaylist(name: String, tracks: [Track], into library: MusicLibraryStore) -> Int {
        guard !tracks.isEmpty else { return 0 }
        let targetPlaylist: Playlist
        if let existing = library.playlists.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            targetPlaylist = existing
        } else {
            targetPlaylist = library.createPlaylist(name: name)
        }

        let existingTracks = library.tracks(in: targetPlaylist)
        let existingKeys = Set(existingTracks.map { ($0.videoId ?? $0.title.lowercased()) })
        var added = 0
        for track in tracks {
            let key = track.videoId ?? track.title.lowercased()
            if !existingKeys.contains(key) {
                let stored = library.addOnlineTrack(track)
                library.addTrack(stored.id, toPlaylist: targetPlaylist.id)
                added += 1
            }
        }
        return added
    }

    private func sapisidAuthHeader() -> String {
        let ts = Int(Date().timeIntervalSince1970)
        let input = "\(ts) \(ytSapisid) https://music.youtube.com"
        let digest = Insecure.SHA1.hash(data: Data(input.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(ts)_\(hex)"
    }

    private func postYouTubeAuthJSON(url: URL, body: [String: Any]) async throws -> [String: Any]? {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        req.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        req.setValue(sapisidAuthHeader(), forHTTPHeaderField: "Authorization")
        req.setValue(ytCookieHeader, forHTTPHeaderField: "Cookie")
        req.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func fetchYouTubeMusicBrowseTracks(browseId: String) async -> [Track]? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false") else { return nil }
        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20260101.01.00"
                ]
            ],
            "browseId": browseId
        ]
        guard let root = try? await postYouTubeAuthJSON(url: url, body: body) else { return nil }
        return extractTracksRecursively(from: root)
    }

    private func fetchYouTubeMusicPlaylists() async -> [(title: String, browseId: String)]? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/browse?prettyPrint=false") else { return nil }
        let body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB_REMIX",
                    "clientVersion": "1.20260101.01.00"
                ]
            ],
            "browseId": "FEmusic_liked_playlists"
        ]
        guard let root = try? await postYouTubeAuthJSON(url: url, body: body) else { return nil }
        var playlists: [(String, String)] = []
        collectPlaylistsRecursively(from: root, into: &playlists)
        return playlists
    }

    private func extractTracksRecursively(from node: Any) -> [Track] {
        var found: [Track] = []
        if let dict = node as? [String: Any] {
            if let renderer = dict["musicResponsiveListItemRenderer"] as? [String: Any],
               let track = parseMusicListItem(renderer) {
                found.append(track)
            } else {
                for val in dict.values {
                    found.append(contentsOf: extractTracksRecursively(from: val))
                }
            }
        } else if let arr = node as? [Any] {
            for item in arr {
                found.append(contentsOf: extractTracksRecursively(from: item))
            }
        }
        return found
    }

    private func parseMusicListItem(_ renderer: [String: Any]) -> Track? {
        let playlistItem = renderer["playlistItemData"] as? [String: Any]
        let overlay = renderer["overlay"] as? [String: Any]
        let playBtn = (overlay?["musicItemThumbnailOverlayRenderer"] as? [String: Any])?["content"] as? [String: Any]
        let navVideoId = ((((playBtn?["musicPlayButtonRenderer"] as? [String: Any])?["playNavigationEndpoint"] as? [String: Any])?["watchEndpoint"] as? [String: Any])?["videoId"] as? String)
        guard let videoId = (playlistItem?["videoId"] as? String) ?? navVideoId, !videoId.isEmpty else { return nil }

        let flexCols = renderer["flexColumns"] as? [[String: Any]] ?? []
        let title = firstRunText(in: flexCols.first) ?? "Unknown Track"
        let artist = (flexCols.count > 1 ? firstRunText(in: flexCols[1]) : nil) ?? "YouTube Music"
        let thumbs = (((renderer["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any])?["thumbnails"] as? [[String: Any]]
        let thumbURL = (thumbs?.last?["url"] as? String).flatMap(URL.init(string:))

        return Track(
            url: URL(string: "https://music.youtube.com/watch?v=\(videoId)")!,
            videoId: videoId,
            artworkURL: thumbURL,
            title: title,
            artist: artist,
            album: "YouTube Music",
            duration: 0,
            artworkData: nil
        )
    }

    private func firstRunText(in flexCol: [String: Any]?) -> String? {
        let textObj = (flexCol?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
        let runs = textObj?["runs"] as? [[String: Any]]
        return runs?.first?["text"] as? String
    }

    private func collectPlaylistsRecursively(from node: Any, into result: inout [(String, String)]) {
        if let dict = node as? [String: Any] {
            if let twoRow = dict["musicTwoRowItemRenderer"] as? [String: Any],
               let browseId = ((twoRow["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String,
               browseId.hasPrefix("VL"),
               let runs = (twoRow["title"] as? [String: Any])?["runs"] as? [[String: Any]],
               let title = runs.first?["text"] as? String {
                result.append((title, browseId))
            } else {
                for val in dict.values {
                    collectPlaylistsRecursively(from: val, into: &result)
                }
            }
        } else if let arr = node as? [Any] {
            for item in arr {
                collectPlaylistsRecursively(from: item, into: &result)
            }
        }
    }

    private func fetchSpotifyWebAccessToken() async -> String? {
        guard let url = URL(string: "https://open.spotify.com/get_access_token?reason=transport&productType=web_player") else { return nil }
        var req = URLRequest(url: url)
        req.setValue(spotifyCookieHeader, forHTTPHeaderField: "Cookie")
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["accessToken"] as? String
    }

    private func fetchSpotifyProfileName(token: String) async -> String? {
        guard let url = URL(string: "https://api.spotify.com/v1/me") else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["display_name"] as? String
    }

    private func fetchSpotifyLikedItems(token: String) async -> [(title: String, artist: String)] {
        guard let url = URL(string: "https://api.spotify.com/v1/me/tracks?limit=50") else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return [] }

        return items.compactMap { entry in
            guard let track = entry["track"] as? [String: Any],
                  let name = track["name"] as? String else { return nil }
            let artists = (track["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ") ?? ""
            return (name, artists)
        }
    }
}

/// Embedded WKWebView login sheet for YouTube Music and Spotify.
struct AccountLoginSheet: View {
    let provider: AccountSyncService.Provider
    @Environment(\.dismiss) private var dismiss
    @State private var statusText = "Sign in below — we'll connect automatically once signed in."
    @State private var showManualPaste = false
    @State private var manualCookieInput = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sign in to \(provider.rawValue)")
                        .font(.headline)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if provider == .youtubeMusic {
                    Button(showManualPaste ? "Use Web Login" : "Paste Cookie") {
                        showManualPaste.toggle()
                    }
                    .buttonStyle(.bordered)
                }
                Button("Verify & Connect") {
                    WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
                        Task { @MainActor in
                            if AccountSyncService.shared.completeLogin(provider: provider, cookies: cookies) {
                                dismiss()
                            } else {
                                statusText = "Session cookie not found yet — finish signing in first."
                            }
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.appleMusicRed)

                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
            }
            .padding(14)

            if provider == .youtubeMusic {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(Color.appleMusicRed)
                    Text("Your YouTube Music session cookie is stored only in Apple Keychain (never UserDefaults) and sent solely to youtube.com / music.youtube.com.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.04))
            }

            Divider()

            if showManualPaste {
                VStack(alignment: .leading, spacing: 12) {
                    Text("If Google blocks embedded sign-in, sign in at music.youtube.com in Chrome or Safari, open DevTools → Network → copy the Cookie request header, and paste it below:")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Button("Open music.youtube.com in Browser") {
                            NSWorkspace.shared.open(provider.loginURL)
                        }
                        .buttonStyle(.bordered)
                    }

                    TextEditor(text: $manualCookieInput)
                        .font(.system(.caption, design: .monospaced))
                        .padding(8)
                        .frame(minHeight: 160)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack {
                        Spacer()
                        Button("Save Cookie to Keychain") {
                            if AccountSyncService.shared.completeLoginWithCookieHeader(provider: provider, rawHeader: manualCookieInput) {
                                dismiss()
                            } else {
                                statusText = "Missing SAPISID or __Secure-3PAPISID in pasted cookie header."
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.appleMusicRed)
                    }
                }
                .padding(20)
                .frame(minWidth: 680, minHeight: 420, alignment: .topLeading)
            } else {
                AccountAuthWebView(url: provider.loginURL) { cookies in
                    if AccountSyncService.shared.completeLogin(provider: provider, cookies: cookies) {
                        dismiss()
                    }
                }
                .frame(minWidth: 680, minHeight: 520)
            }
        }
    }
}

private struct AccountAuthWebView: NSViewRepresentable {
    let url: URL
    let onCookiesDetected: ([HTTPCookie]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCookiesDetected: onCookiesDetected)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onCookiesDetected: ([HTTPCookie]) -> Void
        private var completed = false

        init(onCookiesDetected: @escaping ([HTTPCookie]) -> Void) {
            self.onCookiesDetected = onCookiesDetected
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !completed else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                Task { @MainActor [weak self] in
                    guard let self, !self.completed else { return }
                    let hasYT = cookies.contains {
                        ($0.domain.contains("youtube.com") || $0.domain.contains("google.com"))
                        && ($0.name == "SAPISID" || $0.name == "__Secure-3PAPISID")
                        && !$0.value.isEmpty
                    }
                    let hasSP = cookies.contains {
                        $0.domain.contains("spotify.com") && $0.name == "sp_dc" && !$0.value.isEmpty
                    }
                    if hasYT || hasSP {
                        self.completed = true
                        self.onCookiesDetected(cookies)
                    }
                }
            }
        }
    }
}
