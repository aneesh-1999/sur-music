import Foundation
import Darwin

/// Lightweight Discord Rich Presence client over macOS Unix domain socket IPC (`discord-ipc-0..9`).
/// Silently no-ops when Discord is not running or Rich Presence is disabled in Settings.
@MainActor
final class DiscordRPCService {
    static let shared = DiscordRPCService()

    // Official Sur Music Discord Application ID (can be overridden in Settings)
    private static let defaultClientID = "1579925602398511226"
    private let worker = DiscordIPCWorker()

    private var lastSentTrackID: UUID?
    private var lastSentPlaying: Bool?
    private var lastSentTimestampBucket: Int = -1

    private init() {}

    func update(track: Track?, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval) {
        guard AppPreferences.shared.discordPresenceEnabled, let track else {
            clear()
            return
        }

        // Deduplicate updates unless track, play state, or seek position shifted > 3s
        let startEpoch = Int(Date().timeIntervalSince1970 - max(0, currentTime))
        let bucket = startEpoch / 3
        if track.id == lastSentTrackID,
           isPlaying == lastSentPlaying,
           abs(bucket - lastSentTimestampBucket) <= 1 {
            return
        }

        lastSentTrackID = track.id
        lastSentPlaying = isPlaying
        lastSentTimestampBucket = bucket

        let title = track.title
        let artist = track.artist.isEmpty ? "Sur Music" : track.artist
        let album = track.album
        let artwork = track.artworkURL?.absoluteString
        let endEpoch = duration > 5 ? Int(Date().timeIntervalSince1970 + max(0, duration - currentTime)) : nil

        let customID = AppPreferences.shared.discordClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeClientID = customID.isEmpty ? Self.defaultClientID : customID

        Task.detached(priority: .utility) { [worker] in
            await worker.setActivity(
                clientID: activeClientID,
                title: title,
                artist: artist,
                album: album,
                artworkURL: artwork,
                isPlaying: isPlaying,
                startTimestamp: startEpoch,
                endTimestamp: endEpoch
            )
        }
    }

    func clear() {
        guard lastSentTrackID != nil || lastSentPlaying != nil else { return }
        lastSentTrackID = nil
        lastSentPlaying = nil
        lastSentTimestampBucket = -1
        Task.detached(priority: .utility) { [worker] in
            await worker.clearActivity()
        }
    }
}

private actor DiscordIPCWorker {
    private var activeClientID: String = ""
    private var socketFD: Int32 = -1
    private var didHandshake = false

    init() {}

    func setActivity(
        clientID: String,
        title: String,
        artist: String,
        album: String,
        artworkURL: String?,
        isPlaying: Bool,
        startTimestamp: Int,
        endTimestamp: Int?
    ) {
        if activeClientID != clientID {
            disconnect()
            activeClientID = clientID
        }
        guard ensureConnected(clientID: clientID) else { return }

        let safeTitle = Self.padMinLength(title)
        let safeArtist = Self.padMinLength(isPlaying ? "by \(artist)" : "Paused · \(artist)")
        var activity: [String: Any] = [
            "type": 2, // Listening
            "details": String(safeTitle.prefix(128)),
            "state": String(safeArtist.prefix(128))
        ]

        var assets: [String: Any] = [
            "large_text": String((album.isEmpty ? "Sur Music for macOS" : album).prefix(128)),
            "small_text": isPlaying ? "Playing" : "Paused"
        ]
        if let artworkURL, artworkURL.hasPrefix("http") {
            assets["large_image"] = artworkURL
        } else {
            assets["large_image"] = "surmusic"
        }
        activity["assets"] = assets

        if isPlaying {
            var timestamps: [String: Any] = ["start": startTimestamp]
            if let endTimestamp {
                timestamps["end"] = endTimestamp
            }
            activity["timestamps"] = timestamps
        }

        let payload: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": Int(ProcessInfo.processInfo.processIdentifier),
                "activity": activity
            ],
            "nonce": UUID().uuidString
        ]

        if !sendFrame(op: 1, json: payload) || !readFrame() {
            disconnect()
        }
    }

    func clearActivity() {
        guard socketFD >= 0, didHandshake else { return }
        let payload: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": Int(ProcessInfo.processInfo.processIdentifier)
            ],
            "nonce": UUID().uuidString
        ]
        if !sendFrame(op: 1, json: payload) || !readFrame() {
            disconnect()
        }
    }

    private static func padMinLength(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Sur Music" }
        return trimmed.count < 2 ? "\(trimmed)\u{3164}" : trimmed
    }

    private func ensureConnected(clientID: String) -> Bool {
        if socketFD >= 0 && didHandshake { return true }
        disconnect()

        let baseDirs = [
            NSTemporaryDirectory(),
            ProcessInfo.processInfo.environment["TMPDIR"],
            "/tmp"
        ].compactMap { $0 }

        for dir in baseDirs {
            let trimmedDir = dir.hasSuffix("/") ? String(dir.dropLast()) : dir
            for idx in 0..<10 {
                let path = "\(trimmedDir)/discord-ipc-\(idx)"
                if connectSocket(at: path) {
                    let handshake: [String: Any] = [
                        "v": 1,
                        "client_id": clientID
                    ]
                    if sendFrame(op: 0, json: handshake), readFrame() {
                        didHandshake = true
                        return true
                    } else {
                        disconnect()
                    }
                }
            }
        }
        return false
    }

    private func connectSocket(at path: String) -> Bool {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }

        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var tv = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard path.utf8.count < maxLen else {
            close(fd)
            return false
        }

        _ = path.withCString { cstr in
            withUnsafeMutablePointer(to: &addr.sun_path.0) { dst in
                strncpy(dst, cstr, maxLen - 1)
            }
        }

        let res = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }

        if res == 0 {
            socketFD = fd
            return true
        } else {
            close(fd)
            return false
        }
    }

    private func sendFrame(op: UInt32, json: [String: Any]) -> Bool {
        guard socketFD >= 0,
              let body = try? JSONSerialization.data(withJSONObject: json)
        else { return false }

        var frame = Data(capacity: 8 + body.count)
        var opLE = op.littleEndian
        var lenLE = UInt32(body.count).littleEndian
        withUnsafeBytes(of: &opLE) { frame.append(contentsOf: $0) }
        withUnsafeBytes(of: &lenLE) { frame.append(contentsOf: $0) }
        frame.append(body)

        return frame.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return false }
            var totalSent = 0
            while totalSent < frame.count {
                let sent = Darwin.send(socketFD, base.advanced(by: totalSent), frame.count - totalSent, 0)
                if sent <= 0 { return false }
                totalSent += sent
            }
            return true
        }
    }

    @discardableResult
    private func readFrame() -> Bool {
        guard socketFD >= 0 else { return false }
        var header = [UInt8](repeating: 0, count: 8)
        let hdrRead = Darwin.recv(socketFD, &header, 8, MSG_WAITALL)
        guard hdrRead == 8 else { return false }

        let op = UInt32(header[0]) | (UInt32(header[1]) << 8) | (UInt32(header[2]) << 16) | (UInt32(header[3]) << 24)
        let length = Int(UInt32(header[4]) | (UInt32(header[5]) << 8) | (UInt32(header[6]) << 16) | (UInt32(header[7]) << 24))
        guard length > 0 && length < 65_536 else { return op != 2 }

        var payload = [UInt8](repeating: 0, count: length)
        let bodyRead = Darwin.recv(socketFD, &payload, length, MSG_WAITALL)
        guard bodyRead == length else { return false }
        return op != 2
    }

    private func disconnect() {
        if socketFD >= 0 {
            close(socketFD)
            socketFD = -1
        }
        didHandshake = false
    }
}
