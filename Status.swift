import SwiftUI

struct Status: Hashable {
    let title: String
    let detail: String
    var isProblem = false

    @MainActor init(_ model: Model) {
        let chosen = model.chosen
        let away = chosen.filter { !$0.isConnected }

        if let problem = model.problem {
            (title, detail, isProblem) = ("Something went wrong", problem, true)
        } else if model.isBluetoothDenied {
            (title, detail) = ("Bluetooth access is off", "Allow PairPods in Privacy & Security settings.")
        } else if !model.isLoaded {
            (title, detail) = ("Looking for headphones", "This takes a moment.")
        } else if model.headphones.isEmpty {
            (title, detail) = ("No headphones yet", "Pair two headphones to get started.")
        } else if case .connecting(let address) = model.activity {
            (title, detail) = ("Connecting", model.headphones.first { $0.address == address }?.name ?? "")
        } else if model.activity == .starting {
            (title, detail) = ("Starting", "Sound is moving to both headphones.")
        } else if model.activity == .stopping {
            (title, detail) = ("Stopping", "Sound is going back to a single output.")
        } else if model.isSharing {
            switch away.count {
            case 0: (title, detail) = ("Sharing audio", "Playing on both headphones.")
            case 1: (title, detail) = ("Playing on one", "\(away[0].name) lost connection.")
            default: (title, detail) = ("Nothing is playing", "Both headphones lost connection.")
            }
        } else if chosen.count == 2 {
            title = "Ready to share"
            switch away.count {
            case 0: detail = "Both headphones are connected."
            case 1: detail = "\(away[0].name) will connect first."
            default: detail = "Both headphones will connect first."
            }
        } else if model.headphones.count == 1 {
            (title, detail) = ("One more to go", "Pair a second set of headphones to share.")
        } else {
            title = chosen.isEmpty ? "Choose two headphones" : "Choose one more"
            detail = "Both will play this Mac’s sound."
        }
    }
}

struct StatusView: View {
    let status: Status

    var body: some View {
        ZStack {
            text.id(status).transition(.blurReplace)
        }
        .onChange(of: status) {
            AccessibilityNotification.Announcement("\(status.title). \(status.detail)").post()
        }
    }

    private var text: some View {
        VStack(spacing: 4) {
            Text(status.title)
                .font(.title2.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if status.isProblem {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                }
                Text(status.detail)
                    .foregroundStyle(status.isProblem ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
