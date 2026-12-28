import SwiftUI

/// Modern Liquid Glass 15-Band Parametric Equalizer + Headphone AutoEQ panel.
struct EqualizerView: View {
    @Bindable var eq: EqualizerEngine = .shared
    var compact: Bool = false

    @State private var selectedCategory: EQPreset.Category = .sound
    @State private var showImportSheet = false
    @State private var importName = ""
    @State private var importText = ""
    @State private var importError: String?
    @State private var headphoneSearch = ""

    private var activePresets: [EQPreset] {
        switch selectedCategory {
        case .sound: return EqualizerEngine.soundPresets
        case .headphone:
            let q = headphoneSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !q.isEmpty else { return EqualizerEngine.headphonePresets }
            return EqualizerEngine.headphonePresets.filter {
                $0.name.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
            }
        case .imported: return eq.customPresets
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: Title + Import + Reset + Enable Toggle
            HStack(spacing: 10) {
                Image(systemName: "slider.vertical.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.appleMusicRed)

                VStack(alignment: .leading, spacing: 1) {
                    Text("15-Band Equalizer")
                        .font(.system(size: compact ? 14 : 16, weight: .bold))
                    Text(eq.isEnabled ? currentPresetLabel : "Bypassed (Flat)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Import") {
                    importError = nil
                    showImportSheet = true
                }
                .buttonStyle(.link)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appleMusicRed)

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

            // 15-Band Vertical Slider Rack
            HStack(spacing: compact ? 3 : 6) {
                ForEach(0..<EqualizerEngine.bandCount, id: \.self) { index in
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
            .padding(.horizontal, 8)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.primary.opacity(0.05))
            )

            // Category Switcher (Sound Presets | Headphone AutoEQ | Imported)
            HStack(spacing: 6) {
                ForEach([EQPreset.Category.sound, EQPreset.Category.headphone, EQPreset.Category.imported], id: \.self) { cat in
                    let active = selectedCategory == cat
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            selectedCategory = cat
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: cat == .sound ? "waveform" : (cat == .headphone ? "headphones" : "square.and.arrow.down"))
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(cat == .imported ? "Imported (\(eq.customPresets.count))" : cat.rawValue)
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

            if selectedCategory == .headphone {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("Search headphones (AirPods, Sony, Sennheiser, IEM...)", text: $headphoneSearch)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !headphoneSearch.isEmpty {
                        Button {
                            headphoneSearch = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // Preset Pills Grid
            if selectedCategory == .imported && activePresets.isEmpty {
                Text("No imported presets yet. Click Import to paste an AutoEQ GraphicEQ, EqualizerAPO, or JSON preset.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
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
                        .contextMenu {
                            if preset.category == .imported {
                                Button("Delete Preset", role: .destructive) {
                                    eq.deleteCustomPreset(id: preset.id)
                                }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showImportSheet) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Import EQ / AutoEQ Preset")
                    .font(.headline)
                Text("Paste an AutoEQ GraphicEQ line, EqualizerAPO filter list, JSON preset, or 15 gain values (-12 to +12 dB).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Preset Name (optional)", text: $importName)
                    .textFieldStyle(.roundedBorder)
                TextEditor(text: $importText)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 140)
                    .padding(6)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                if let importError {
                    Text(importError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                HStack {
                    Spacer()
                    Button("Cancel") { showImportSheet = false }
                    Button("Import") {
                        if eq.importPreset(from: importText, customName: importName) != nil {
                            importName = ""
                            importText = ""
                            selectedCategory = .imported
                            showImportSheet = false
                        } else {
                            importError = "Could not parse preset. Try AutoEQ GraphicEQ, EqualizerAPO, JSON, or 15 numbers."
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.appleMusicRed)
                }
            }
            .padding(20)
            .frame(width: 440)
        }
    }

    private var currentPresetLabel: String {
        let all = EqualizerEngine.soundPresets + EqualizerEngine.headphonePresets + eq.customPresets
        if let found = all.first(where: { $0.id == eq.selectedPresetID }) {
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
