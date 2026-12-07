import Foundation

struct LyricLine: Identifiable, Hashable, Sendable {
    let id: Int
    let time: TimeInterval?
    let text: String
}

struct LyricsResult: Sendable {
    let lines: [LyricLine]
    let isSynced: Bool
    let source: String
}

/// Fetches time-synced LRC and plain lyrics from LRCLIB with parallel lookup and inflight deduplication.
actor LyricsService {
    static let shared = LyricsService()

    private var cache: [String: LyricsResult] = [:]
    private var inflight: [String: Task<LyricsResult?, Never>] = [:]

    func clearCache() {
        cache.removeAll()
    }

    func fetchLyrics(title: String, artist: String, duration: TimeInterval) async -> LyricsResult? {
        let cleanTitle = cleanQuery(title)
        let cleanArtist = primaryArtist(cleanQuery(artist))
        let cacheKey = "\(cleanTitle.lowercased())::\(cleanArtist.lowercased())"

        if let cached = cache[cacheKey] {
            return cached
        }

        if let existingTask = inflight[cacheKey] {
            return await existingTask.value
        }

        let task = Task<LyricsResult?, Never> {
            async let exactTask = fetchExact(title: cleanTitle, artist: cleanArtist, duration: duration)
            async let searchTask = fetchSearch(query: "\(cleanTitle) \(cleanArtist)")

            let (exact, searched) = await (exactTask, searchTask)

            if let exact, exact.isSynced { return exact }
            if let searched, searched.isSynced { return searched }
            if let exact { return exact }
            if let searched { return searched }

            // Title-only fallback if both title+artist lookups missed
            return await fetchSearch(query: cleanTitle)
        }

        inflight[cacheKey] = task
        let result = await task.value
        inflight.removeValue(forKey: cacheKey)

        if let result {
            cache[cacheKey] = result
        }
        return result
    }

    private func fetchExact(title: String, artist: String, duration: TimeInterval) async -> LyricsResult? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if duration > 0 {
            items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
        }
        comps?.queryItems = items
        guard let url = comps?.url else { return nil }

        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue("SurMusic/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        return parseLRCLibItem(json)
    }

    private func fetchSearch(query: String) async -> LyricsResult? {
        var comps = URLComponents(string: "https://lrclib.net/api/search")
        comps?.queryItems = [
            URLQueryItem(name: "q", value: query)
        ]
        guard let url = comps?.url else { return nil }

        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        req.setValue("SurMusic/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: req),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }

        for item in list {
            if let parsed = parseLRCLibItem(item), parsed.isSynced {
                return parsed
            }
        }
        for item in list {
            if let parsed = parseLRCLibItem(item) {
                return parsed
            }
        }
        return nil
    }

    private func parseLRCLibItem(_ json: [String: Any]) -> LyricsResult? {
        if let synced = json["syncedLyrics"] as? String, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = parseLRC(synced)
            if !lines.isEmpty {
                return LyricsResult(lines: lines, isSynced: true, source: "LRCLIB")
            }
        }

        if let plain = json["plainLyrics"] as? String, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let rawLines = plain.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let lines = rawLines.enumerated().map { LyricLine(id: $0.offset, time: nil, text: $0.element) }
            if !lines.isEmpty {
                return LyricsResult(lines: lines, isSynced: false, source: "LRCLIB")
            }
        }

        return nil
    }

    private func parseLRC(_ lrc: String) -> [LyricLine] {
        let pattern = #"^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var parsed: [LyricLine] = []
        let rawLines = lrc.components(separatedBy: .newlines)

        for (index, line) in rawLines.enumerated() {
            let nsLine = line as NSString
            let range = NSRange(location: 0, length: nsLine.length)
            guard let match = regex.firstMatch(in: line, range: range),
                  match.numberOfRanges >= 5 else {
                continue
            }

            let mins = Double(nsLine.substring(with: match.range(at: 1))) ?? 0
            let secs = Double(nsLine.substring(with: match.range(at: 2))) ?? 0
            var frac: Double = 0
            if match.range(at: 3).location != NSNotFound {
                let fracStr = nsLine.substring(with: match.range(at: 3))
                let denom = pow(10.0, Double(fracStr.count))
                frac = (Double(fracStr) ?? 0) / denom
            }
            let text = nsLine.substring(with: match.range(at: 4)).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }

            parsed.append(LyricLine(id: index, time: mins * 60 + secs + frac, text: text))
        }

        return parsed
    }

    private func primaryArtist(_ artist: String) -> String {
        let separators = [",", "&", "•", "feat.", "ft.", " x "]
        var current = artist
        for sep in separators {
            if let range = current.range(of: sep, options: .caseInsensitive) {
                let prefix = String(current[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty {
                    current = prefix
                }
            }
        }
        return current
    }

    private func cleanQuery(_ input: String) -> String {
        var s = input
        let patterns = [
            #"\s*-\s*Topic$"#,
            #"\s*\([^)]*(?:official|video|audio|remaster|feat|ft\.?|featuring|lyrics?|hd|4k|visualizer|live)[^)]*\)"#,
            #"\s*\[[^\]]*(?:official|video|audio|remaster|feat|ft\.?|featuring|lyrics?|hd|4k|visualizer|live)[^\]]*\]"#,
            #"\s*[-–—|]\s*(?:official|video|audio|lyrics?|visualizer|hd|4k).*$"#
        ]
        for p in patterns {
            s = s.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
