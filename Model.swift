import CoreAudio
import CoreBluetooth
import Foundation
import Observation

struct Headphones: Identifiable, Equatable {
    let id: String  // Bluetooth address
    let name: String
    var isConnected: Bool
    let output: AudioObjectID?
    var volume: Float?

    var symbol: String {
        if name.localizedCaseInsensitiveContains("airpods max") { return "airpods.max" }
        if name.localizedCaseInsensitiveContains("airpods pro") { return "airpods.pro" }
        if name.localizedCaseInsensitiveContains("airpods") { return "airpods" }
        return "headphones"
    }
}

@MainActor @Observable
final class Model {
    /// What the app is busy with. Nothing else can start until it's done.
    enum Activity: Equatable {
        case connecting(String)  // Bluetooth address
        case starting, stopping
    }

    private(set) var headphones: [Headphones] = []
    private(set) var selected: [String] = []
    private(set) var isSharing = false
    private(set) var activity: Activity?
    private(set) var problem: String?
    private(set) var isLoaded = false
    private(set) var isBluetoothDenied = false
    /// The headphones whose slider is being dragged; a refresh must not move it.
    var adjusting: String?

    private var hasChosen = false

    var canShare: Bool { selected.count == 2 && activity == nil }

    func watch() async {
        while !Task.isCancelled {
            if activity == nil {
                do { try await refresh() } catch { problem = error.localizedDescription }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func toggle(_ id: String) {
        hasChosen = true
        problem = nil
        if let index = selected.firstIndex(of: id) {
            selected.remove(at: index)
        } else {
            selected = selected.suffix(1) + [id]
        }
    }

    func share() async {
        await run(.starting) {
            let chosen = self.selected
            for one in self.headphones where chosen.contains(one.id) && !one.isConnected {
                self.activity = .connecting(one.id)
                try await Bluetooth.connect(one.id)
                self.markConnected(one.id)
            }
            self.activity = .starting
            let uids = try await self.outputUIDs(of: chosen)
            try await background { try SharedOutput.create(playingOn: uids) }
        }
    }

    func stop() async {
        await run(.stopping) {
            try await background { try SharedOutput.remove() }
        }
    }

    func setVolume(_ volume: Float, of one: Headphones) {
        guard let output = one.output, let index = headphones.firstIndex(where: { $0.id == one.id }) else { return }
        headphones[index].volume = volume
        SharedOutput.setVolume(volume, of: output)
    }

    /// Nothing refreshes while sharing starts, so the first headphones would look unconnected until the second are done.
    private func markConnected(_ id: String) {
        guard let index = headphones.firstIndex(where: { $0.id == id }) else { return }
        headphones[index].isConnected = true
    }

    private func run(_ first: Activity, _ work: () async throws -> Void) async {
        guard activity == nil else { return }
        activity = first
        problem = nil
        do {
            try await work()
        } catch {
            problem = error.localizedDescription
        }
        do { try await refresh() } catch { problem = problem ?? error.localizedDescription }
        activity = nil
    }

    private func refresh() async throws {
        let before = activity
        let state = try await background { try SharedOutput.state() }
        // Sharing started or stopped while this was being read, so it's out of date.
        guard before == activity else { return }

        let found = Bluetooth.pairedHeadphones().map { device -> Headphones in
            let id = device.addressString ?? ""
            let output = state.outputs.first { Self.uid($0.uid, belongsTo: id) }
            let current = adjusting == id ? headphones.first { $0.id == id }?.volume : nil
            return Headphones(id: id, name: device.name ?? "Unknown headphones", isConnected: device.isConnected(),
                              output: output?.id, volume: current ?? output?.volume)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        isBluetoothDenied = [.denied, .restricted].contains(CBManager.authorization)
        if found != headphones { headphones = found }
        isSharing = !state.members.isEmpty
        isLoaded = true
        if isSharing {
            selected = found.map(\.id).filter { id in state.members.contains { Self.uid($0, belongsTo: id) } }
        } else if hasChosen {
            let remaining = selected.filter { id in found.contains { $0.id == id } }
            if remaining != selected { selected = remaining }
        } else {
            selected = found.filter(\.isConnected).prefix(2).map(\.id)
        }
    }

    /// Headphones show up as a sound output a moment after they connect.
    private func outputUIDs(of ids: [String]) async throws -> [String] {
        for _ in 0..<20 {
            let outputs = try await background { try SharedOutput.state().outputs }
            let uids = ids.compactMap { id in outputs.first { Self.uid($0.uid, belongsTo: id) }?.uid }
            if uids.count == ids.count { return uids }
            try await Task.sleep(for: .milliseconds(500))
        }
        throw Problem("The headphones are connected but not available for sound. Pick each one once in the Sound menu, then try again.")
    }

    private static func uid(_ uid: String, belongsTo address: String) -> Bool {
        uid.lowercased().hasPrefix(address.lowercased())
    }
}

private func background<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await Task.detached(operation: work).value
}
