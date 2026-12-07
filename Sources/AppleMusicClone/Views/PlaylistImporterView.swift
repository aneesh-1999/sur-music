import SwiftUI
import AppKit
import UniformTypeIdentifiers

@MainActor
final class PlaylistImporterWindowController: NSObject, NSWindowDelegate {
    static let shared = PlaylistImporterWindowController()
    private var window: NSWindow?

    func show(library: MusicLibraryStore, onImported: ((Playlist) -> Void)? = nil) {
        close()

        let view = PlaylistImporterView(
            library: library,
            onImported: onImported,
            onClose: { [weak self] in
                self?.close()
            }
        )
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "Import Playlist"
        win.styleMask = [.titled, .closable]
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }

    func close() {
        window?.close()
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

struct PlaylistImporterView: View {
    var library: MusicLibraryStore
    var onImported: ((Playlist) -> Void)?
    var onClose: () -> Void = {}

    enum InputTab: String, CaseIterable, Identifiable {
        case url = "Spotify / Apple Music URL"
        case csv = "CSV / Text File"
        var id: String { rawValue }
    }

    @State private var selectedTab: InputTab = .url
    @State private var playlistURLText = ""
    @State private var pastedText = ""

    @State private var draft: ImportedPlaylistDraft?
    @State private var playlistName = ""
    @State private var isFetching = false
    @State private var errorMessage: String?

    @State private var isImporting = false
    @State private var importedProgress = 0
    @State private var matchedCount = 0
    @State private var importFinishedMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header with Sur Music logo
            HStack(spacing: 10) {
                Text("Import Public Playlist")
                    .font(.title3.weight(.bold))
                Spacer()
                SurMusicBrandLockup(iconSize: 24, fontSize: 13.5)
            }
            .background {
                Button("") { onClose() }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
            }

            // Source Mode Picker
            Picker("Source", selection: $selectedTab) {
                ForEach(InputTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .disabled(isFetching || isImporting)

            if selectedTab == .url {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Paste a public Spotify or Apple Music playlist link:")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        TextField("https://open.spotify.com/playlist/... or https://music.apple.com/...", text: $playlistURLText)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isFetching || isImporting)
                            .onSubmit {
                                Task { await fetchFromURL() }
                            }

                        Button {
                            Task { await fetchFromURL() }
                        } label: {
                            if isFetching {
                                ProgressView()
                                    .controlSize(.small)
                                    .frame(width: 64)
                            } else {
                                Text("Fetch")
                                    .frame(width: 64)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.appleMusicRed)
                        .disabled(playlistURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isFetching || isImporting)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Choose a `.csv` / `.txt` / `.m3u` file or paste `Song - Artist` lines:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Choose File…") {
                            openCSVFile()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isImporting)
                    }

                    TextEditor(text: $pastedText)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(height: 86)
                        .padding(4)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                        )
                        .disabled(isImporting)

                    HStack {
                        Spacer()
                        Button("Parse Text") {
                            parsePastedText()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.appleMusicRed)
                        .controlSize(.small)
                        .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImporting)
                    }
                }
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Draft Preview
            if let draft {
                VStack(alignment: .leading, spacing: 10) {
                    Divider()

                    HStack(spacing: 10) {
                        TextField("Playlist Name", text: $playlistName)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 13.5, weight: .semibold))
                            .disabled(isImporting)

                        Text("\(draft.sourceName) · \(draft.entries.count) tracks")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                    }

                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(draft.entries.enumerated()), id: \.element.id) { idx, entry in
                                HStack(spacing: 10) {
                                    Text("\(idx + 1)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 24, alignment: .trailing)

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(entry.title)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .lineLimit(1)
                                        if !entry.artist.isEmpty {
                                            Text(entry.artist)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }
                    .frame(height: 190)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )

                    if isImporting {
                        VStack(alignment: .leading, spacing: 6) {
                            ProgressView(value: Double(importedProgress), total: Double(max(1, draft.entries.count)))
                                .tint(Color.appleMusicRed)
                            Text("Matching tracks on Sur Music… \(importedProgress)/\(draft.entries.count) (\(matchedCount) found)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if let importFinishedMessage {
                        Label(importFinishedMessage, systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                    }

                    HStack {
                        Spacer()
                        Button {
                            Task { await performImport(draft: draft) }
                        } label: {
                            Label(
                                isImporting ? "Importing…" : "Import \(draft.entries.count) Tracks",
                                systemImage: "tray.and.arrow.down.fill"
                            )
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.appleMusicRed)
                        .disabled(isImporting || draft.entries.isEmpty)
                    }
                }
            } else {
                Spacer(minLength: 10)
            }
        }
        .padding(22)
        .frame(width: 540)
    }

    private func fetchFromURL() async {
        errorMessage = nil
        importFinishedMessage = nil
        isFetching = true
        defer { isFetching = false }

        do {
            let parsed = try await PlaylistImportService.shared.parsePlaylistURL(playlistURLText)
            draft = parsed
            playlistName = parsed.suggestedName
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func openCSVFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose Playlist CSV or Text File"
        panel.allowedContentTypes = [.commaSeparatedText, .plainText, .text]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    let content = try String(contentsOf: url, encoding: .utf8)
                    let baseName = url.deletingPathExtension().lastPathComponent
                    pastedText = content
                    let parsed = try PlaylistImportService.shared.parseCSVOrText(content: content, defaultName: baseName)
                    errorMessage = nil
                    importFinishedMessage = nil
                    draft = parsed
                    playlistName = parsed.suggestedName
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func parsePastedText() {
        errorMessage = nil
        importFinishedMessage = nil
        do {
            let parsed = try PlaylistImportService.shared.parseCSVOrText(content: pastedText, defaultName: "Imported Playlist")
            draft = parsed
            playlistName = parsed.suggestedName
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func performImport(draft: ImportedPlaylistDraft) async {
        isImporting = true
        importedProgress = 0
        matchedCount = 0
        errorMessage = nil
        importFinishedMessage = nil

        let entries = draft.entries
        var resolvedTracks = Array<Track?>(repeating: nil, count: entries.count)

        // Resolve tracks in bounded concurrent batches of 4
        let batchSize = 4
        for start in stride(from: 0, to: entries.count, by: batchSize) {
            let end = min(start + batchSize, entries.count)
            await withTaskGroup(of: (Int, Track?).self) { group in
                for index in start..<end {
                    let entry = entries[index]
                    group.addTask {
                        let match = await PlaylistImportService.shared.resolveEntry(entry)
                        return (index, match)
                    }
                }
                for await (index, match) in group {
                    resolvedTracks[index] = match
                    importedProgress += 1
                    if match != nil {
                        matchedCount += 1
                    }
                }
            }
        }

        let orderedTracks = resolvedTracks.compactMap { $0 }
        let trackIDs = orderedTracks.map { track in
            library.addOnlineTrack(track).id
        }

        let finalName = playlistName.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = library.createPlaylist(
            name: finalName.isEmpty ? draft.suggestedName : finalName,
            initialTrackIDs: trackIDs
        )

        isImporting = false
        importFinishedMessage = "Imported \(trackIDs.count) of \(entries.count) tracks into \"\(created.name)\"."
        onImported?(created)
    }
}
