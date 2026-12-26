import AudioToolbox
import CoreAudio
import Foundation

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// The Core Audio device that plays the same sound on two headphones.
/// It belongs to the system, so it outlives the app. These calls can block for seconds: keep them off the main thread.
enum SharedOutput {
    struct Output: Sendable {
        let id: AudioObjectID
        let uid: String
        let volume: Float?
    }

    struct State: Sendable {
        let outputs: [Output]
        /// UIDs of the devices playing together, empty when sound isn't being shared.
        let members: [String]
    }

    private static let uid = "local.share-airpods"  // the share-airpods command uses the same one
    private static let name = "Shared AirPods"
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    static func state() throws -> State {
        var members: [String] = []
        if let shared = try deviceID(), try defaultOutput() == shared {
            members = object(shared, kAudioAggregateDevicePropertyFullSubDeviceList) as? [String] ?? []
        }
        return State(outputs: try outputs(), members: members)
    }

    static func create(playingOn uids: [String]) throws {
        try remove()
        let description: [String: Any] = [
            kAudioAggregateDeviceUIDKey: uid,
            kAudioAggregateDeviceNameKey: name,
            kAudioAggregateDeviceIsStackedKey: 1,  // same audio to every device
            kAudioAggregateDeviceMainSubDeviceKey: uids[0],
            kAudioAggregateDeviceSubDeviceListKey: uids.enumerated().map { index, uid in
                [kAudioSubDeviceUIDKey: uid, kAudioSubDeviceDriftCompensationKey: index == 0 ? 0 : 1] as [String: Any]
            },
        ]
        var shared = AudioObjectID(0)
        try check(AudioHardwareCreateAggregateDevice(description as CFDictionary, &shared), "create the shared output")
        Thread.sleep(forTimeInterval: 1)  // Core Audio publishes the device asynchronously
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        do {
            try check(AudioObjectSetPropertyData(system, &addr, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &shared),
                      "switch to the shared output")
        } catch {
            AudioHardwareDestroyAggregateDevice(shared)
            throw error
        }
    }

    static func remove() throws {
        guard let shared = try deviceID() else { return }
        try check(AudioHardwareDestroyAggregateDevice(shared), "remove the shared output")
    }

    static func setVolume(_ volume: Float, of id: AudioObjectID) {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
        var value = volume
        // Fails only when the headphones just left; the next refresh shows that.
        AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<Float>.size), &value)
    }

    // MARK: Core Audio properties

    private static func outputs() throws -> [Output] {
        try devices().compactMap { id in
            var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
            var size: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &size) == noErr, size > 0,
                  let uid = object(id, kAudioDevicePropertyDeviceUID) as? String else { return nil }
            return Output(id: id, uid: uid, volume: volume(of: id))
        }
    }

    private static func deviceID() throws -> AudioObjectID? {
        try devices().first { object($0, kAudioDevicePropertyDeviceUID) as? String == uid }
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
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id), "read the current sound output")
        return id
    }

    private static func volume(of id: AudioObjectID) -> Float? {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
        var value: Float = 0
        var size = UInt32(MemoryLayout<Float>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func object(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> CFTypeRef? {
        var addr = address(selector)
        var value: Unmanaged<CFTypeRef>?
        var size = UInt32(MemoryLayout<Unmanaged<CFTypeRef>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue()
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func check(_ status: OSStatus, _ action: String) throws {
        if status != noErr { throw Problem("Couldn’t \(action) (Core Audio error \(status)).") }
    }
}
