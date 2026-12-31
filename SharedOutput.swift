import AudioToolbox
import CoreAudio
import Foundation

struct DeviceUID: Equatable, Sendable {
    let value: String

    func belongs(to bluetoothAddress: String) -> Bool {
        value.lowercased().hasPrefix(bluetoothAddress.lowercased())
    }
}

/// The Core Audio device that plays the same sound on two headphones.
/// It belongs to the system, so it outlives the app. These calls can block for seconds: keep them off the main thread.
enum SharedOutput {
    struct Output: Sendable {
        let id: AudioObjectID
        let uid: DeviceUID
        let volume: Float?
    }

    struct State: Sendable {
        let outputs: [Output]
        let sharing: [DeviceUID]
    }

    private static let uid = DeviceUID(value: "local.share-airpods")  // the share-airpods command uses the same one
    private static let name = "Shared AirPods"
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private static let defaultOutputAddress = address(kAudioHardwarePropertyDefaultOutputDevice)
    private static let volumeAddress = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)

    static func state() throws -> State {
        let devices = try devices()
        var sharing: [String] = []
        if let shared = device(in: devices), try defaultOutput() == shared {
            sharing = object(shared, kAudioAggregateDevicePropertyFullSubDeviceList) as? [String] ?? []
        }
        return State(outputs: devices.compactMap(output), sharing: sharing.map(DeviceUID.init))
    }

    static func create(playingOn uids: [DeviceUID]) throws {
        try remove()
        let description: [String: Any] = [
            kAudioAggregateDeviceUIDKey: uid.value,
            kAudioAggregateDeviceNameKey: name,
            kAudioAggregateDeviceIsStackedKey: 1,  // same audio to every device
            kAudioAggregateDeviceMainSubDeviceKey: uids[0].value,
            kAudioAggregateDeviceSubDeviceListKey: uids.enumerated().map { index, uid in
                [kAudioSubDeviceUIDKey: uid.value, kAudioSubDeviceDriftCompensationKey: index == 0 ? 0 : 1] as [String: Any]
            },
        ]
        var shared = AudioObjectID(0)
        try check(AudioHardwareCreateAggregateDevice(description as CFDictionary, &shared), "create the shared output")
        Thread.sleep(forTimeInterval: 1)  // Core Audio publishes the device asynchronously
        do {
            try check(write(shared, to: system, defaultOutputAddress), "switch to the shared output")
        } catch {
            AudioHardwareDestroyAggregateDevice(shared)
            throw error
        }
    }

    static func remove() throws {
        guard let shared = device(in: try devices()) else { return }
        try check(AudioHardwareDestroyAggregateDevice(shared), "remove the shared output")
    }

    static func setVolume(_ volume: Float, of id: AudioObjectID) {
        _ = write(volume, to: id, volumeAddress)
    }

    private static func device(in devices: [AudioObjectID]) -> AudioObjectID? {
        devices.first { object($0, kAudioDevicePropertyDeviceUID) as? String == uid.value }
    }

    private static func output(_ id: AudioObjectID) -> Output? {
        var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &size) == noErr, size > 0,
              let uid = object(id, kAudioDevicePropertyDeviceUID) as? String else { return nil }
        var volume: Float = 0
        let hasVolume = read(&volume, from: id, volumeAddress) == noErr
        return Output(id: id, uid: DeviceUID(value: uid), volume: hasVolume ? volume : nil)
    }

    private static func devices() throws -> [AudioObjectID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size), "list sound devices")
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids), "list sound devices")
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func defaultOutput() throws -> AudioObjectID {
        var id = AudioObjectID(0)
        try check(read(&id, from: system, defaultOutputAddress), "read the current sound output")
        return id
    }

    private static func object(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> CFTypeRef? {
        var value: Unmanaged<CFTypeRef>?
        guard read(&value, from: id, address(selector)) == noErr else { return nil }
        return value?.takeRetainedValue()
    }

    private static func read<T>(_ value: inout T, from id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> OSStatus {
        var address = address
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0) }
    }

    private static func write<T>(_ value: T, to id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> OSStatus {
        var address = address
        return withUnsafePointer(to: value) {
            AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), $0)
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func check(_ status: OSStatus, _ action: String) throws {
        if status != noErr { throw Problem("Couldn’t \(action) (Core Audio error \(status)).") }
    }
}
