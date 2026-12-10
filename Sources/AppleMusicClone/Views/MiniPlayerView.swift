import SwiftUI

/// Compact floating Apple Music MiniPlayer window.
struct MiniPlayerView: View {
    @Bindable var player: AudioPlayerEngine
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                ArtworkView(data: player.currentTrack?.artworkData, artworkURL: player.currentTrack?.artworkURL, cornerRadius: 0)
                    .frame(width: 280, height: 280)

                if isHovered || player.currentTrack == nil {
                    Color.black.opacity(0.45)
                        .transition(.opacity)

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
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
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
                }
            }
            .frame(width: 280, height: 280)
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
            .frame(width: 280)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 0, style: .continuous))
        }
        .frame(width: 280)
    }
}
