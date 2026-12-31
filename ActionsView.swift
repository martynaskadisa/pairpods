import SwiftUI

struct ActionsView: View {
    let model: Model
    @Environment(\.openURL) private var openURL

    var body: some View {
        if model.isBluetoothDenied {
            prominent("Open Privacy Settings…") { open("com.apple.preference.security?Privacy_Bluetooth") }
        } else if model.headphones.isEmpty {
            prominent("Pair New Headphones…", action: pair)
                .disabled(!model.isLoaded)
        } else {
            VStack(spacing: 12) {
                ZStack {
                    if model.isSharing {
                        Button { Task { await model.stop() } } label: { label("Stop Sharing") }
                            .buttonStyle(.glass)
                            .controlSize(.extraLarge)
                            .keyboardShortcut(.defaultAction)
                            .disabled(model.activity != nil)
                    } else {
                        prominent("Share Audio") { Task { await model.share() } }
                            .disabled(!model.canShare)
                    }
                }
                Button("Pair New Headphones…", action: pair)
                    .buttonStyle(.link)
            }
        }
    }

    private func prominent(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(title) }
            .buttonStyle(.glassProminent)
            .controlSize(.extraLarge)
            .keyboardShortcut(.defaultAction)
    }

    private func label(_ title: String) -> some View {
        HStack(spacing: 8) {
            if model.activity == .starting || model.activity == .stopping {
                ProgressView().controlSize(.small)
            }
            Text(title)
        }
        .frame(maxWidth: .infinity)
    }

    private func pair() { open("com.apple.BluetoothSettings") }

    private func open(_ pane: String) {
        openURL(URL(string: "x-apple.systempreferences:\(pane)")!)
    }
}
