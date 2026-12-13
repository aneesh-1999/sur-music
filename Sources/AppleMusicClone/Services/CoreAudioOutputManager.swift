import Foundation
import CoreAudio
import Observation

struct AudioOutputDeviceInfo: Identifiable, Hashable, Sendable {
    let id: AudioObjectID
    let name: String
    let currentSampleRate: Double
    let supportedSampleRates: [Double]
}

/// CoreAudio output device and nominal sample-rate manager for near bit-perfect macOS playback.
@MainActor
@Observable
final class CoreAudioOutputManager {
    static let shared = CoreAudioOutputManager()

    private(set) var devices: [AudioOutputDeviceInfo] = []
    private(set) var defaultDeviceID: AudioObjectID = kAudioObjectUnknown
    var statusMessage: String?

    var currentDevice: AudioOutputDeviceInfo? {
        devices.first { $0.id == defaultDeviceID }
    }

    private init() {
        refresh()
    }

    func refresh() {
        let currentDefault = fetchDefaultOutputDeviceID()
        self.defaultDeviceID = currentDefault

        let allIDs = fetchAllDeviceIDs()
        var outputDevices: [AudioOutputDeviceInfo] = []

        for devID in allIDs {
            guard outputChannelCount(deviceID: devID) > 0 else { continue }
            let name = deviceName(deviceID: devID)
            let currentSR = nominalSampleRate(deviceID: devID)
            let supportedSRs = availableSampleRates(deviceID: devID)
            outputDevices.append(AudioOutputDeviceInfo(
                id: devID,
                name: name,
                currentSampleRate: currentSR,
                supportedSampleRates: supportedSRs
            ))
        }
        self.devices = outputDevices
    }

    func selectOutputDevice(_ deviceID: AudioObjectID) {
        var dev = deviceID
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            size,
            &dev
        )
        if status == noErr {
            statusMessage = nil
        } else {
            statusMessage = "Could not switch output device (OSStatus \(status))."
        }
        refresh()
    }

    func setSampleRate(_ rate: Double, for deviceID: AudioObjectID) {
        var target = rate
        let size = UInt32(MemoryLayout<Float64>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &target)
        if status == noErr {
            statusMessage = "Sample rate set to \(formatRate(rate))"
        } else {
            statusMessage = "Device rejected \(formatRate(rate)) (OSStatus \(status))."
        }
        refresh()
    }

    func formatRate(_ hz: Double) -> String {
        let khz = hz / 1000.0
        if khz == floor(khz) {
            return "\(Int(khz)) kHz"
        }
        return String(format: "%.1f kHz", khz)
    }

    // MARK: - CoreAudio Property Queries

    private func fetchDefaultOutputDeviceID() -> AudioObjectID {
        var dev = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &dev)
        return dev
    }

    private func fetchAllDeviceIDs() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var ids = [AudioObjectID](repeating: kAudioObjectUnknown, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else {
            return []
        }
        return ids
    }

    private func outputChannelCount(deviceID: AudioObjectID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let abl = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return abl.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private func deviceName(deviceID: AudioObjectID) -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &cfName) == noErr,
              let resolved = cfName?.takeRetainedValue() else {
            return "Audio Device \(deviceID)"
        }
        return resolved as String
    }

    private func nominalSampleRate(deviceID: AudioObjectID) -> Double {
        var rate: Float64 = 44_100
        var size = UInt32(MemoryLayout<Float64>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyNominalSampleRate,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &rate)
        return rate
    }

    private func availableSampleRates(deviceID: AudioObjectID) -> [Double] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyAvailableNominalSampleRates,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size > 0 else { return [44_100, 48_000] }
        let count = Int(size) / MemoryLayout<AudioValueRange>.size
        var ranges = [AudioValueRange](repeating: AudioValueRange(), count: count)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &ranges) == noErr else {
            return [44_100, 48_000]
        }

        let standardRates: [Double] = [44_100, 48_000, 88_200, 96_000, 176_400, 192_000]
        var result: [Double] = []
        for range in ranges {
            if range.mMinimum == range.mMaximum {
                if !result.contains(range.mMinimum) {
                    result.append(range.mMinimum)
                }
            } else {
                for r in standardRates where r >= range.mMinimum && r <= range.mMaximum {
                    if !result.contains(r) {
                        result.append(r)
                    }
                }
            }
        }
        return result.isEmpty ? [44_100, 48_000] : result.sorted()
    }
}
