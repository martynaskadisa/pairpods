import Foundation
import IOBluetooth

/// Paired Bluetooth headphones. IOBluetooth has to be used from the main thread.
@MainActor
enum Bluetooth {
    static func pairedHeadphones() -> [IOBluetoothDevice] {
        (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? [])
            .filter { $0.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) }
    }

    static func connect(_ address: String) async throws {
        guard let device = IOBluetoothDevice(addressString: address), !device.isConnected() else { return }
        let connected = await withCheckedContinuation { continuation in
            Connection(continuation).open(device)
        }
        if !connected {
            throw Problem("Couldn’t connect \(device.name ?? "the headphones"). Take them out of the case and try again.")
        }
    }
}

/// One connection attempt. It keeps itself alive until it succeeds, fails or times out.
@MainActor
private final class Connection: NSObject {
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func open(_ device: IOBluetoothDevice) {
        guard device.openConnection(self) == kIOReturnSuccess else { return finish(false) }
        Task {
            try? await Task.sleep(for: .seconds(20))
            finish(false)
        }
    }

    @objc func connectionComplete(_ device: IOBluetoothDevice, status: IOReturn) {
        finish(status == kIOReturnSuccess)
    }

    private func finish(_ connected: Bool) {
        continuation?.resume(returning: connected)
        continuation = nil
    }
}
