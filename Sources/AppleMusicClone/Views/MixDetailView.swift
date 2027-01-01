import SwiftUI

struct NowPlayingMixBadge: View {
    let player: AudioPlayerEngine
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let running = player.activeMix?.isRunning == true
        let automixOn = AppPreferences.shared.automixEnabled
        let labelText: String? = {
            if running, let mix = player.activeMix {
                if mix.plan.isBeatMatched, let bpm = mix.plan.oldBPM {
                    return "Automix · \(Int(bpm.rounded())) BPM"
                }
                return mix.plan.isAutomatic ? "Automixing..." : "Crossfading..."
            }
            if let badge = player.currentTrackAnalysis?.badgeText {
                return automixOn ? "Automix · \(badge)" : badge
            }
            if player.currentTrack != nil {
                return automixOn ? "Automix" : "BPM & Mix"
            }
            return nil
        }()

        if let labelText {
            Button(action: onTap) {
                HStack(spacing: 5) {
                    Image(systemName: running ? "waveform.path.ecg" : "metronome.fill")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(running ? Color.appleMusicRed : .white.opacity(0.85))
                    Text(labelText)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.white.opacity(0.12), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(running ? Color.appleMusicRed.opacity(0.7) : .white.opacity(0.18), lineWidth: 0.75)
                )
                .opacity(running && !reduceMotion && pulse ? 0.65 : 1.0)
            }
            .buttonStyle(SurPressScaleButtonStyle(pressedScale: 0.94))
            .help("View BPM, Musical Key & Automix details")
            .onAppear {
                if running && !reduceMotion {
                    withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                        pulse = true
                    }
                }
            }
            .onChange(of: running) { _, active in
                if active && !reduceMotion {
                    withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                        pulse = true
                    }
                } else {
                    pulse = false
                }
            }
        }
    }
}

struct MixDetailPopover: View {
    let player: AudioPlayerEngine
    @State private var preferences = AppPreferences.shared
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Automix & Beat Analysis", systemImage: "waveform.path.ecg")
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Toggle("", isOn: $preferences.automixEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Color.appleMusicRed)
            }

            // Current track metrics
            HStack(spacing: 10) {
                metricTile(
                    title: "TEMPO",
                    value: player.currentTrackAnalysis?.bpm.map { String(format: "%.1f BPM", $0) } ?? "Listening..."
                )
                metricTile(
                    title: "CAMELOT KEY",
                    value: player.currentTrackAnalysis?.key?.shortLabel ?? "Analyzing..."
                )
            }

            if let mix = player.activeMix {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !mix.isRunning)) { ctx in
                    let elapsed = mix.isRunning ? mix.elapsed(at: ctx.date) : mix.plan.length
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(mix.isRunning ? "LIVE TRANSITION" : "LAST TRANSITION")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(mix.isRunning ? Color.appleMusicRed : .secondary)
                            Spacer()
                            Text(outcomeLabel(mix.plan))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(mix.plan.isBeatMatched ? Color.appleMusicRed : .secondary)
                        }

                        mixRow("Out", track: mix.outgoing, tint: .pink, bpm: mix.plan.oldBPM, key: mix.plan.oldKey)
                        mixRow("In", track: mix.incoming, tint: Color.appleMusicRed, bpm: mix.plan.incomingDisplayedBPM(at: elapsed), key: mix.plan.newKey)

                        Canvas { context, size in
                            let steps = 40
                            var outPath = Path()
                            var inPath = Path()
                            for i in 0...steps {
                                let p = Double(i) / Double(steps)
                                let gains = mix.plan.volumes(at: p)
                                let x = CGFloat(p) * size.width
                                let yOut = size.height - CGFloat(gains.outgoing) * (size.height - 6) - 3
                                let yIn = size.height - CGFloat(gains.incoming) * (size.height - 6) - 3
                                if i == 0 {
                                    outPath.move(to: CGPoint(x: x, y: yOut))
                                    inPath.move(to: CGPoint(x: x, y: yIn))
                                } else {
                                    outPath.addLine(to: CGPoint(x: x, y: yOut))
                                    inPath.addLine(to: CGPoint(x: x, y: yIn))
                                }
                            }
                            context.stroke(outPath, with: .color(.pink.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            context.stroke(inPath, with: .color(Color.appleMusicRed), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        }
                        .frame(height: 64)

                        if let k1 = mix.plan.oldKey, let k2 = mix.plan.newKey {
                            Text(mix.plan.isHarmonicMatch ? "Harmonic match (\(k1.camelotCode) → \(k2.camelotCode))" : (mix.plan.keysClash ? "Keys clash (\(k1.camelotCode) → \(k2.camelotCode)) — shortened blend" : "Keys: \(k1.camelotCode) → \(k2.camelotCode)"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Base Crossfade")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(preferences.crossfadeSeconds == 0 ? "Off" : "\(Int(preferences.crossfadeSeconds))s")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.appleMusicRed)
                }
                Slider(value: $preferences.crossfadeSeconds, in: 0...12, step: 1)
                    .tint(Color.appleMusicRed)
            }
        }
        .padding(16)
        .frame(width: 320)
    }

    private func metricTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .bold).monospacedDigit())
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func mixRow(_ label: String, track: Track, tint: Color, bpm: Double?, key: SongKey?) -> some View {
        HStack(spacing: 8) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text(track.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Spacer()
            if let bpm {
                Text(String(format: "%.1f BPM", bpm))
                    .font(.caption2.weight(.bold).monospacedDigit())
            }
            if let key {
                Text(key.camelotCode)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func outcomeLabel(_ plan: MixPlan) -> String {
        switch plan.outcome {
        case .matched(let bars): return "Beat Matched · \(bars) Bars"
        case .crossfade: return "Crossfade"
        case .temposApart: return "Tempos Apart"
        case .noBeat: return "Smooth Blend"
        case .unheard: return "Automix"
        }
    }
}
