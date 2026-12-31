import CoreAudio
import Foundation

struct Headphones: Identifiable, Equatable {
    let address: String
    let name: String
    var isConnected: Bool
    let output: AudioObjectID?
    var volume: Float?

    var id: String { address }

    var symbol: String {
        if name.localizedCaseInsensitiveContains("airpods max") { return "airpods.max" }
        if name.localizedCaseInsensitiveContains("airpods pro") { return "airpods.pro" }
        if name.localizedCaseInsensitiveContains("airpods") { return "airpods" }
        return "headphones"
    }

    enum Phase {
        case notConnected, connected, connecting, playing, dropped

        var label: String {
            switch self {
            case .notConnected: "Not connected"
            case .connected: "Connected"
            case .connecting: "Connecting…"
            case .playing: "Playing"
            case .dropped: "Lost connection"
            }
        }
    }
}
