import Foundation
import AppKit
import Observation

/// Checks GitHub Releases (`aneesh-1999/sur-music`) for newer versions of Sur Music and downloads the `.dmg` installer.
@MainActor
@Observable
final class AppUpdaterService {
    static let shared = AppUpdaterService()

    static let officialWebsiteURL = URL(string: "https://aneesh-1999.github.io/sur-music/")!
    static let githubRepoURL = URL(string: "https://github.com/aneesh-1999/sur-music")!
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/aneesh-1999/sur-music/releases/latest")!

    enum UpdateState: Equatable {
        case idle
        case checking
        case upToDate(currentVersion: String)
        case updateAvailable(latestVersion: String, releaseURL: URL, dmgURL: URL?)
        case downloading
        case downloaded(fileURL: URL)
        case error(String)
    }

    var state: UpdateState = .idle

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    func checkForUpdates() async {
        state = .checking
        var req = URLRequest(url: Self.latestReleaseAPI)
        req.timeoutInterval = 12
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("SurMusic/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
                state = .error("GitHub returned HTTP \(http.statusCode)")
                return
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String else {
                state = .error("Could not parse release info.")
                return
            }

            let latestClean = tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            let releasePage = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? Self.githubRepoURL

            var dmgURL: URL?
            if let assets = json["assets"] as? [[String: Any]] {
                for asset in assets {
                    if let name = asset["name"] as? String,
                       name.lowercased().hasSuffix(".dmg"),
                       let dl = asset["browser_download_url"] as? String,
                       let url = URL(string: dl) {
                        dmgURL = url
                        break
                    }
                }
            }

            if Self.isVersion(latestClean, newerThan: currentVersion) {
                state = .updateAvailable(latestVersion: tagName, releaseURL: releasePage, dmgURL: dmgURL)
            } else {
                state = .upToDate(currentVersion: "v\(currentVersion)")
            }
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func downloadUpdate(dmgURL: URL?, fallbackURL: URL) async {
        guard let dmgURL else {
            NSWorkspace.shared.open(fallbackURL)
            return
        }

        state = .downloading
        do {
            let (tempURL, _) = try await URLSession.shared.download(from: dmgURL)
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let dest = downloads.appendingPathComponent(dmgURL.lastPathComponent)
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: tempURL, to: dest)
            state = .downloaded(fileURL: dest)
            NSWorkspace.shared.open(dest)
        } catch {
            state = .error("Download failed: \(error.localizedDescription)")
        }
    }

    private static func isVersion(_ lhs: String, newerThan rhs: String) -> Bool {
        let lParts = lhs.split(separator: ".").compactMap { Int($0) }
        let rParts = rhs.split(separator: ".").compactMap { Int($0) }
        let count = max(lParts.count, rParts.count)
        for i in 0..<count {
            let l = i < lParts.count ? lParts[i] : 0
            let r = i < rParts.count ? rParts[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
