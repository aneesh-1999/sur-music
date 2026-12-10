import SwiftUI
import AppKit

@main
struct AppleMusicCloneApp: App {
    @State private var player = AudioPlayerEngine()
    @State private var library = MusicLibraryStore()
    @State private var preferences = AppPreferences.shared
    @State private var keyMonitorInstalled = false

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        AppPreferences.shared.applyDockIcon(AppPreferences.shared.selectedAppIcon)
    }

    var body: some Scene {
        WindowGroup("Sur Music") {
            ContentView(player: player, library: library, preferences: preferences)
                .tint(Color.appleMusicRed)
                .onAppear {
                    installSpacebarShortcutMonitorIfNeeded()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Music Folder...") {
                    library.promptAndImportFolder()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Button("Add Audio Files...") {
                    library.promptAndImportFiles()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Divider()

                Button("New Playlist") {
                    library.createPlaylist(name: "New Playlist")
                }
                .keyboardShortcut("n", modifiers: [.command])
            }

            CommandMenu("Controls") {
                Button(player.showsPauseIcon ? "Pause" : "Play") {
                    player.togglePlayPause()
                }
                .keyboardShortcut("p", modifiers: [.command, .option])
                .disabled(player.currentTrack == nil)

                Button("Next") {
                    player.playNext()
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
                .disabled(player.currentTrack == nil)

                Button("Previous") {
                    player.playPrevious()
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                .disabled(player.currentTrack == nil)

                Divider()

                Button(player.isShuffled ? "Shuffle Off" : "Shuffle On") {
                    player.toggleShuffle()
                }
                .keyboardShortcut("s", modifiers: [.command, .option])

                Button("Cycle Repeat Mode") {
                    player.cycleRepeatMode()
                }
                .keyboardShortcut("r", modifiers: [.command])

                Divider()

                Button("Volume Up") {
                    player.volume += 0.08
                }
                .keyboardShortcut(.upArrow, modifiers: [.command])

                Button("Volume Down") {
                    player.volume -= 0.08
                }
                .keyboardShortcut(.downArrow, modifiers: [.command])
            }

            CommandMenu("Navigate") {
                Button("Home") { postNav(.onlineBrowse) }
                    .keyboardShortcut("1", modifiers: [.command])
                Button("Radio") { postNav(.onlineRadio) }
                    .keyboardShortcut("2", modifiers: [.command])
                Button("Search") { postNav(.onlineSearch) }
                    .keyboardShortcut("f", modifiers: [.command])
                Button("Search (Tab 3)") { postNav(.onlineSearch) }
                    .keyboardShortcut("3", modifiers: [.command])
                Divider()
                Button("Recently Added") { postNav(.recentlyAdded) }
                    .keyboardShortcut("4", modifiers: [.command])
                Button("History") { postNav(.history) }
                    .keyboardShortcut("5", modifiers: [.command])
                Button("Statistics") { postNav(.stats) }
                    .keyboardShortcut("6", modifiers: [.command])
                Button("Artists") { postNav(.artists) }
                    .keyboardShortcut("7", modifiers: [.command])
                Button("Albums") { postNav(.albums) }
                    .keyboardShortcut("8", modifiers: [.command])
                Button("Favorites") { postNav(.favorites) }
                    .keyboardShortcut("9", modifiers: [.command])
                Divider()
                Button("Toggle Lyrics Panel") {
                    NotificationCenter.default.post(name: .surToggleLyrics, object: nil)
                }
                .keyboardShortcut("l", modifiers: [.command])
            }
        }

        Window("Sur Music MiniPlayer", id: "miniplayer") {
            MiniPlayerView(player: player, library: library)
                .tint(Color.appleMusicRed)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView(player: player, library: library, preferences: preferences)
                .tint(Color.appleMusicRed)
                .frame(minWidth: 640, minHeight: 520)
        }
    }

    private func installSpacebarShortcutMonitorIfNeeded() {
        guard !keyMonitorInstalled else { return }
        keyMonitorInstalled = true
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [player] event in
            // Key code 49 = Spacebar, with no Command/Option/Control modifiers.
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard event.keyCode == 49, flags.isEmpty else {
                return event
            }
            // Never steal Spacebar while typing in a TextField / NSTextView.
            if let responder = event.window?.firstResponder,
               responder is NSText || responder is NSTextView {
                return event
            }
            if player.currentTrack != nil {
                player.togglePlayPause()
                return nil
            }
            return event
        }
    }

    private func postNav(_ item: SidebarItem) {
        NotificationCenter.default.post(name: .surSelectSidebarItem, object: item)
    }
}

extension Notification.Name {
    static let surSelectSidebarItem = Notification.Name("surSelectSidebarItem")
    static let surToggleLyrics = Notification.Name("surToggleLyrics")
}
