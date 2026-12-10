import AppKit
import SwiftUI

/// Floating Sur Music MiniPlayer window with compact/large toggle, always-on-top pin, and artwork palette backdrop.
struct MiniPlayerView: View {
    @Bindable var player: AudioPlayerEngine
    @Bindable var library: MusicLibraryStore
    @Bindable private var preferences = AppPreferences.shared
    @State private var isHovered = false
    @State private var isAlwaysOnTop = false
    @State private var ambientPalette: SurArtworkPalette = .fallback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cardWidth: CGFloat { preferences.miniPlayerLarge ? 360 : 280 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                ArtworkView(data: player.currentTrack?.artworkData, artworkURL: player.currentTrack?.artworkURL, cornerRadius: 0)
                    .frame(width: cardWidth, height: cardWidth)

                if isHovered || player.currentTrack == nil {
                    Color.black.opacity(0.42)
                        .transition(.opacity)

                    // Top-right window controls: Always-on-Top pin + Compact/Large resize
                    HStack(spacing: 6) {
                        Button {
                            isAlwaysOnTop.toggle()
                            applyWindowLevel(isAlwaysOnTop)
                        } label: {
                            Image(systemName: isAlwaysOnTop ? "pin.fill" : "pin")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isAlwaysOnTop ? Color.appleMusicRed : .white)
                                .frame(width: 26, height: 26)
                                .surGlass(in: Circle(), interactive: true)
                        }
                        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.90))
                        .help(isAlwaysOnTop ? "Unpin from Top" : "Always on Top")

                        Button {
                            withAnimation(reduceMotion ? nil : SurTokens.Motion.transition) {
                                preferences.miniPlayerLarge.toggle()
                            }
                        } label: {
                            Image(systemName: preferences.miniPlayerLarge ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 26, height: 26)
                                .surGlass(in: Circle(), interactive: true)
                        }
                        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.90))
                        .help(preferences.miniPlayerLarge ? "Compact Size" : "Large Size")

                        PlayerActionsMenu(
                            player: player,
                            library: library,
                            compactMode: true,
                            lightForeground: true
                        )
                        .frame(width: 26, height: 26)
                        .surGlass(in: Circle(), interactive: true)
                    }
                    .padding(10)

                    // Centered Transport Controls
                    HStack(spacing: 18) {
                        Button {
                            player.playPrevious()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .liquidGlass(in: Circle(), interactive: true)
                        }
                        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                        .disabled(player.currentTrack == nil)

                        Button {
                            player.togglePlayPause()
                        } label: {
                            ZStack {
                                Image(systemName: player.showsPauseIcon ? "pause.fill" : "play.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(.white)
                                if player.isLoadingStream && player.wantsToPlay {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .tint(.white)
                                        .offset(x: 14, y: -14)
                                }
                            }
                            .frame(width: 48, height: 48)
                            .background(Color.appleMusicRed.gradient, in: Circle())
                        }
                        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                        .disabled(player.currentTrack == nil)

                        Button {
                            player.playNext()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .liquidGlass(in: Circle(), interactive: true)
                        }
                        .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.92))
                        .disabled(player.currentTrack == nil)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: cardWidth, height: cardWidth)
            .onHover { hovering in
                withAnimation(reduceMotion ? nil : SurTokens.Motion.press) {
                    isHovered = hovering
                }
            }

            VStack(spacing: 4) {
                if let track = player.currentTrack {
                    Text(track.title)
                        .font(SurTokens.TypeScale.rowTitle)
                        .lineLimit(1)
                    Text("\(track.artist) — \(track.album)")
                        .font(SurTokens.TypeScale.rowSubtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    ProgressView(value: player.currentTime, total: max(player.duration, 1))
                        .tint(Color.appleMusicRed)
                        .padding(.top, 4)
                } else {
                    Text("Not Playing")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(width: cardWidth)
            .background(ambientPalette.primary.opacity(0.14))
            .surGlass(in: RoundedRectangle(cornerRadius: 0, style: .continuous))
        }
        .frame(width: cardWidth)
        .background(SurAmbientPaletteBackground(palette: ambientPalette))
        .task(id: player.currentTrack?.id) {
            ambientPalette = await SurArtworkPaletteCache.shared.palette(for: player.currentTrack)
        }
    }

    private func applyWindowLevel(_ pinned: Bool) {
        if let win = NSApplication.shared.windows.first(where: {
            $0.title == "Sur Music MiniPlayer" || ($0.identifier?.rawValue.contains("miniplayer") == true)
        }) {
            win.level = pinned ? .floating : .normal
        }
    }
}
