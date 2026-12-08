import Foundation
import Observation
import AppKit
import UserNotifications

/// Checks GitHub Releases for new Sur Music macOS versions, sends a macOS notification
/// when an update is available, and installs `.zip` releases cleanly in place.
@MainActor
@Observable
final class AppUpdaterService {
    static let shared = AppUpdaterService()
    static let githubRepoURL = URL(string: "https://github.com/aneesh-1999/sur-music")!
    static let officialWebsiteURL = URL(string: "https://aneesh-1999.github.io/sur-music/")!

    struct ReleaseInfo: Equatable, Sendable {
        let version: String
        let tagName: String
        let releaseNotes: String
        let htmlURL: URL
        let zipAssetURL: URL?
        let dmgAssetURL: URL?
    }

    private(set) var isChecking = false
    private(set) var isDownloading = false
    private(set) var downloadProgress: Double = 0
    private(set) var availableUpdate: ReleaseInfo?
    private(set) var statusMessage: String?
    private(set) var lastCheckedAt: Date?

    private var hasCheckedOnLaunch = false
    private var notifiedTag: String?

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.3.0"
    }

    func checkForUpdatesOnLaunch() {
        guard !hasCheckedOnLaunch else { return }
        hasCheckedOnLaunch = true
        Task {
            await checkForUpdates(silentIfUpToDate: true)
        }
    }

    func checkForUpdates(silentIfUpToDate: Bool = false) async {
        guard !isChecking else { return }
        isChecking = true
        if !silentIfUpToDate { statusMessage = "Checking for updates..." }
        defer { isChecking = false }

        guard let url = URL(string: "https://api.github.com/repos/aneesh-1999/sur-music/releases/latest") else {
            return
        }

        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("SurMusic-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = json["tag_name"] as? String,
                  let htmlStr = json["html_url"] as? String,
                  let htmlURL = URL(string: htmlStr) else {
                if !silentIfUpToDate { statusMessage = "Could not reach GitHub Releases." }
                return
            }

            lastCheckedAt = Date()
            let remoteVersion = tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            let notes = (json["body"] as? String) ?? ""

            var zipURL: URL?
            var dmgURL: URL?
            if let assets = json["assets"] as? [[String: Any]] {
                for asset in assets {
                    guard let name = (asset["name"] as? String)?.lowercased(),
                          let dl = asset["browser_download_url"] as? String,
                          let assetURL = URL(string: dl) else { continue }
                    if name.hasSuffix(".zip") && zipURL == nil { zipURL = assetURL }
                    if name.hasSuffix(".dmg") && dmgURL == nil { dmgURL = assetURL }
                }
            }

            if isVersion(remoteVersion, newerThan: currentVersion) {
                let info = ReleaseInfo(
                    version: remoteVersion,
                    tagName: tagName,
                    releaseNotes: notes,
                    htmlURL: htmlURL,
                    zipAssetURL: zipURL,
                    dmgAssetURL: dmgURL
                )
                availableUpdate = info
                statusMessage = "Sur Music v\(remoteVersion) is available!"
                await sendUpdateNotificationIfNeeded(for: info)
            } else {
                availableUpdate = nil
                if !silentIfUpToDate {
                    statusMessage = "You're up to date (v\(currentVersion))."
                } else {
                    statusMessage = nil
                }
            }
        } catch {
            if !silentIfUpToDate {
                statusMessage = "Update check failed: \(error.localizedDescription)"
            }
        }
    }

    func installAvailableUpdate() async {
        guard let update = availableUpdate, !isDownloading else { return }

        // If running inside a packaged .app and a .zip asset is available, perform seamless in-place update
        let isPackagedApp = Bundle.main.bundleURL.pathExtension.lowercased() == "app"
        guard isPackagedApp, let zipURL = update.zipAssetURL else {
            NSWorkspace.shared.open(update.dmgAssetURL ?? update.htmlURL)
            return
        }

        isDownloading = true
        downloadProgress = 0.05
        statusMessage = "Downloading Sur Music v\(update.version)..."

        do {
            let (tempZipURL, resp) = try await URLSession.shared.download(from: zipURL)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                isDownloading = false
                statusMessage = "Download failed. Opening GitHub Release..."
                NSWorkspace.shared.open(update.htmlURL)
                return
            }

            downloadProgress = 0.65
            statusMessage = "Extracting update..."

            let fm = FileManager.default
            let workDir = fm.temporaryDirectory.appendingPathComponent("SurMusicUpdate-\(UUID().uuidString)")
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
            let localZip = workDir.appendingPathComponent("update.zip")
            try fm.moveItem(at: tempZipURL, to: localZip)

            let extractDir = workDir.appendingPathComponent("extracted")
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-xk", localZip.path, extractDir.path]
            try ditto.run()
            ditto.waitUntilExit()

            guard ditto.terminationStatus == 0 else {
                throw NSError(domain: "SurMusicUpdater", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to extract update archive."])
            }

            guard let newAppURL = findAppBundle(in: extractDir) else {
                throw NSError(domain: "SurMusicUpdater", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not find Sur Music.app in update."])
            }

            downloadProgress = 0.92
            statusMessage = "Installing & restarting Sur Music..."

            let targetAppPath = Bundle.main.bundleURL.path
            let scriptPath = workDir.appendingPathComponent("relaunch.sh").path
            let escapedTarget = targetAppPath.replacingOccurrences(of: "'", with: "'\\''")
            let escapedSource = newAppURL.path.replacingOccurrences(of: "'", with: "'\\''")
            let script = """
            #!/bin/bash
            sleep 1
            rm -rf '\(escapedTarget)'
            mv '\(escapedSource)' '\(escapedTarget)'
            xattr -cr '\(escapedTarget)' 2>/dev/null || true
            open '\(escapedTarget)'
            """
            try script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)

            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/bin/bash")
            launcher.arguments = [scriptPath]
            try launcher.run()

            NSApplication.shared.terminate(nil)
        } catch {
            isDownloading = false
            downloadProgress = 0
            statusMessage = "Update failed: \(error.localizedDescription)"
        }
    }

    func dismissUpdateBanner() {
        availableUpdate = nil
    }

    // MARK: - Helpers

    private func sendUpdateNotificationIfNeeded(for info: ReleaseInfo) async {
        guard notifiedTag != info.tagName else { return }
        guard Bundle.main.bundleURL.pathExtension.lowercased() == "app" else { return }
        notifiedTag = info.tagName

        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let content = UNMutableNotificationContent()
        content.title = "Sur Music v\(info.version) Available"
        content.body = "A new update for Sur Music is ready to install."
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: "surmusic.update.\(info.tagName)",
            content: content,
            trigger: nil
        )
        try? await center.add(req)
    }

    private func findAppBundle(in folder: URL) -> URL? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: nil) else { return nil }
        for case let url as URL in enumerator {
            if url.pathExtension.lowercased() == "app" {
                return url
            }
        }
        return nil
    }

    private func isVersion(_ remote: String, newerThan local: String) -> Bool {
        let rParts = remote.split(separator: ".").compactMap { Int($0.filter(\.isNumber)) }
        let lParts = local.split(separator: ".").compactMap { Int($0.filter(\.isNumber)) }
        let count = max(rParts.count, lParts.count)
        for i in 0..<count {
            let r = i < rParts.count ? rParts[i] : 0
            let l = i < lParts.count ? lParts[i] : 0
            if r != l { return r > l }
        }
        return false
    }
}
