import AppKit
import AudioBridge
import CoreAudio

struct SoundOutput: Identifiable, Equatable {
    let id: String  // Core Audio UID survives reconnects.
    let device: AudioDeviceID
    let name: String
    let rate: Double
    let transport: UInt32
    var symbol: String {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "hifispeaker"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: return "display"
        default: return "speaker.wave.2"
        }
    }
}

struct SoundApp: Identifiable, Equatable {
    let id: String
    let name: String
    let url: URL?
    var processes: [AudioObjectID]
    var devices = Set<AudioDeviceID>()
    var playing: Bool
}

enum HAL {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func value<T>(_ object: AudioObjectID, _ key: AudioObjectPropertySelector, _ initial: T) -> T {
        var key = address(key, kAudioObjectPropertyScopeGlobal)
        var result = initial, size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &result) {
            AudioObjectGetPropertyData(object, &key, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr ? result : initial
    }

    static func string(_ object: AudioObjectID, _ key: AudioObjectPropertySelector) -> String? {
        var key = address(key, kAudioObjectPropertyScopeGlobal)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: result))
        guard AudioObjectGetPropertyData(object, &key, 0, nil, &size, &result) == noErr else { return nil }
        return result?.takeRetainedValue() as String?
    }

    static func ids(_ object: AudioObjectID, _ key: AudioObjectPropertySelector,
                    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var key = address(key, scope), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &key, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        let status = ids.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(object, &key, 0, nil, &size, $0.baseAddress!)
        }
        return status == noErr ? Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size)) : []
    }
}

struct Inventory {
    var outputs: [SoundOutput] = []
    var apps: [SoundApp] = []
    var defaultID: AudioDeviceID = 0

    static func scan() -> Inventory {
        let outputs = HAL.ids(HAL.system, kAudioHardwarePropertyDevices).compactMap { id -> SoundOutput? in
            guard !HAL.ids(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput).isEmpty,
                  HAL.value(id, kAudioDevicePropertyDeviceIsAlive, UInt32(0)) != 0,
                  let uid = HAL.string(id, kAudioDevicePropertyDeviceUID),
                  !uid.hasPrefix("audio.sillage.capture."),
                  let name = HAL.string(id, kAudioObjectPropertyName) else { return nil }
            return SoundOutput(id: uid, device: id, name: name,
                               rate: HAL.value(id, kAudioDevicePropertyNominalSampleRate, 0.0),
                               transport: HAL.value(id, kAudioDevicePropertyTransportType, UInt32(0)))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid() && $0.bundleIdentifier != nil
        }
        var byID = [String: SoundApp]()
        for app in running {
            let id = app.bundleIdentifier!
            byID[id] = SoundApp(id: id, name: app.localizedName ?? id, url: app.bundleURL, processes: [], playing: false)
        }
        for object in HAL.ids(HAL.system, kAudioHardwarePropertyProcessObjectList) {
            let pid = HAL.value(object, kAudioProcessPropertyPID, pid_t(0))
            guard pid > 1, pid != getpid() else { continue }
            let bundle = HAL.string(object, kAudioProcessPropertyBundleID) ?? ""
            var owner = running.first { $0.processIdentifier == pid || $0.bundleIdentifier == bundle }
            // Chromium and Electron commonly put the audio service inside a nested helper .app.
            if owner == nil, let path = SGExecutablePath(pid) {
                owner = running.first { app in app.bundleURL.map { path.hasPrefix($0.path + "/") } ?? false }
            }
            var parent = pid
            for _ in 0..<12 where owner == nil && parent > 1 {
                parent = SGParentPID(parent)
                owner = running.first { $0.processIdentifier == parent }
            }
            let playing = HAL.value(object, kAudioProcessPropertyIsRunningOutput, UInt32(0)) != 0
            let appID = owner?.bundleIdentifier ?? (bundle.isEmpty ? "pid.\(pid)" : bundle)
            guard owner != nil || playing || byID[appID] != nil else { continue }
            if byID[appID] == nil {
                let name = NSRunningApplication(processIdentifier: pid)?.localizedName
                    ?? SGExecutablePath(pid).map { URL(fileURLWithPath: $0).lastPathComponent } ?? appID
                byID[appID] = SoundApp(id: appID, name: name, url: nil, processes: [], playing: false)
            }
            byID[appID]?.processes.append(object)
            byID[appID]?.devices.formUnion(HAL.ids(object, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput))
            if playing { byID[appID]?.playing = true }
        }
        let apps = byID.values.map { app -> SoundApp in
            var ordered = app
            ordered.processes.sort()
            return ordered
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return Inventory(outputs: outputs, apps: apps,
                         defaultID: HAL.value(HAL.system, kAudioHardwarePropertyDefaultOutputDevice, AudioDeviceID(0)))
    }
}
