import SwiftUI

/// Modern Liquid Glass 10-Band Parametric Equalizer + Headphone AutoEQ panel.
struct EqualizerView: View {
    @Bindable var eq: EqualizerEngine = .shared
    var compact: Bool = false

    @State private var selectedCategory: EQPreset.Category = .sound

    private var activePresets: [EQPreset] {
        selectedCategory == .sound ? EqualizerEngine.soundPresets : EqualizerEngine.headphonePresets
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: Title + Reset + Enable Toggle
            HStack(spacing: 10) {
                Image(systemName: "slider.vertical.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.appleMusicRed)

                VStack(alignment: .leading, spacing: 1) {
                    Text("10-Band Equalizer")
                        .font(.system(size: compact ? 14 : 16, weight: .bold))
                    Text(eq.isEnabled ? currentPresetLabel : "Bypassed (Flat)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Reset") {
                    withAnimation(.easeOut(duration: 0.18)) {
                        eq.reset()
                    }
                }
                .buttonStyle(.link)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appleMusicRed)

                Toggle("", isOn: $eq.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Color.appleMusicRed)
            }

            // 10-Band Vertical Slider Rack
            HStack(spacing: compact ? 6 : 12) {
                ForEach(0..<10, id: \.self) { index in
                    EqualizerBandColumn(
                        label: EqualizerEngine.frequencyLabels[index],
                        gain: Binding(
                            get: { eq.bandGains[index] },
                            set: { eq.setBandGain(index: index, gain: $0) }
                        ),
                        isEnabled: eq.isEnabled,
                        height: compact ? 124 : 150
                    )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.primary.opacity(0.05))
            )

            // Category Switcher (Sound Presets | Headphone AutoEQ)
            HStack(spacing: 6) {
                ForEach([EQPreset.Category.sound, EQPreset.Category.headphone], id: \.self) { cat in
                    let active = selectedCategory == cat
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            selectedCategory = cat
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: cat == .sound ? "waveform" : "headphones")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(cat.rawValue)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(active ? .white : .primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(active ? Color.appleMusicRed : Color.primary.opacity(0.08))
                        )
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            // Preset Pills Grid
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: compact ? 112 : 140), spacing: 8)],
                spacing: 8
            ) {
                ForEach(activePresets) { preset in
                    let isSelected = eq.selectedPresetID == preset.id
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            eq.applyPreset(preset)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : .primary)
                                .lineLimit(1)
                            if !compact {
                                Text(preset.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(isSelected ? .white.opacity(0.82) : .secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? Color.appleMusicRed : Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var currentPresetLabel: String {
        if let found = (EqualizerEngine.soundPresets + EqualizerEngine.headphonePresets).first(where: { $0.id == eq.selectedPresetID }) {
            return found.name
        }
        return "Custom"
    }
}

private struct EqualizerBandColumn: View {
    let label: String
    @Binding var gain: Float
    let isEnabled: Bool
    let height: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%+.0f", gain))
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(abs(gain) > 0.2 && isEnabled ? Color.appleMusicRed : .secondary)

            GeometryReader { geo in
                let h = geo.size.height
                let normalized = CGFloat((gain + 12) / 24) // 0.0 (-12dB) -> 1.0 (+12dB)
                let thumbY = h * (1 - normalized)
                let midY = h * 0.5

                ZStack(alignment: .top) {
                    // Track
                    Capsule()
                        .fill(.primary.opacity(0.14))
                        .frame(width: 4, height: h)
                        .frame(maxWidth: .infinity)

                    // Center 0dB tick
                    Rectangle()
                        .fill(.secondary.opacity(0.35))
                        .frame(width: 10, height: 1)
                        .offset(y: midY)

                    // Active fill from 0dB center to thumb
                    let fillTop = min(midY, thumbY)
                    let fillHeight = abs(thumbY - midY)
                    Capsule()
                        .fill(isEnabled ? Color.appleMusicRed : .secondary.opacity(0.45))
                        .frame(width: 4, height: max(2, fillHeight))
                        .offset(y: fillTop)

                    // Thumb
                    Circle()
                        .fill(.white)
                        .frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                        .offset(y: min(max(thumbY - 6, 0), h - 12))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let frac = 1 - min(max(value.location.y / max(h, 1), 0), 1)
                            let newGain = Float(frac * 24 - 12)
                            gain = (newGain * 2).rounded() / 2 // 0.5 dB steps
                        }
                )
            }
            .frame(height: height)

            Text(label)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
