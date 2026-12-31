import CoreBluetooth
import Foundation
import Observation

@MainActor @Observable
final class Model {
    enum Activity: Equatable {
        case connecting(address: String)
        case starting, stopping
    }

    private(set) var headphones: [Headphones] = []
    private(set) var selected: [Headphones.ID] = []
    private(set) var isSharing = false
    private(set) var activity: Activity?
    private(set) var problem: String?
    private(set) var isLoaded = false
    private(set) var isBluetoothDenied = false
    var volumeDragID: Headphones.ID?

    private var hasChosen = false
    private var runCount = 0

    var canShare: Bool { selected.count == 2 && activity == nil }
    var isPlaying: Bool { isSharing && activity != .stopping }
    var chosen: [Headphones] { headphones.filter { selected.contains($0.id) } }

    func phase(of one: Headphones) -> Headphones.Phase {
        if activity == .connecting(address: one.address) { return .connecting }
        if isPlaying, selected.contains(one.id) { return one.isConnected ? .playing : .dropped }
        return one.isConnected ? .connected : .notConnected
    }

    func watch() async {
        while !Task.isCancelled {
            if activity == nil {
                do { try await refresh() } catch { problem = error.localizedDescription }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func toggle(_ id: Headphones.ID) {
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
            let addresses = self.selected
            for one in self.chosen where !one.isConnected {
                self.activity = .connecting(address: one.address)
                try await Bluetooth.connect(one.address)
                self.update(one.id) { $0.isConnected = true }
            }
            self.activity = .starting
            let uids = try await self.outputUIDs(of: addresses)
            try await background { try SharedOutput.create(playingOn: uids) }
        }
    }

    func stop() async {
        await run(.stopping) {
            try await background { try SharedOutput.remove() }
        }
    }

    func setVolume(_ volume: Float, of one: Headphones) {
        guard let output = one.output else { return }
        update(one.id) { $0.volume = volume }
        SharedOutput.setVolume(volume, of: output)
    }

    private func update(_ id: Headphones.ID, _ change: (inout Headphones) -> Void) {
        guard let index = headphones.firstIndex(where: { $0.id == id }) else { return }
        change(&headphones[index])
    }

    private func run(_ first: Activity, _ work: () async throws -> Void) async {
        guard activity == nil else { return }
        runCount += 1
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
        let runCountBeforeReading = runCount
        let state = try await background { try SharedOutput.state() }
        guard runCount == runCountBeforeReading else { return }

        let found = Bluetooth.pairedHeadphones().compactMap { device -> Headphones? in
            guard let address = device.addressString else { return nil }
            let output = state.outputs.first { $0.uid.belongs(to: address) }
            let dragged = volumeDragID == address ? headphones.first { $0.id == address }?.volume : nil
            return Headphones(address: address, name: device.name ?? "Unknown headphones", isConnected: device.isConnected(),
                              output: output?.id, volume: dragged ?? output?.volume)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        isBluetoothDenied = [.denied, .restricted].contains(CBManager.authorization)
        if found != headphones { headphones = found }
        isSharing = !state.sharing.isEmpty
        isLoaded = true
        if isSharing {
            selected = found.filter { one in state.sharing.contains { $0.belongs(to: one.address) } }.map(\.id)
        } else if hasChosen {
            let remaining = selected.filter { id in found.contains { $0.id == id } }
            if remaining != selected { selected = remaining }
        } else {
            selected = found.filter(\.isConnected).prefix(2).map(\.id)
        }
    }

    /// Headphones show up as a sound output a moment after they connect.
    private func outputUIDs(of addresses: [String]) async throws -> [DeviceUID] {
        for _ in 0..<20 {
            let outputs = try await background { try SharedOutput.state().outputs }
            let uids = addresses.compactMap { address in outputs.first { $0.uid.belongs(to: address) }?.uid }
            if uids.count == addresses.count { return uids }
            try await Task.sleep(for: .milliseconds(500))
        }
        throw Problem("The headphones are connected but not available for sound. Pick each one once in the Sound menu, then try again.")
    }
}

private func background<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await Task.detached(operation: work).value
}
