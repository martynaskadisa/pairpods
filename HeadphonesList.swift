import SwiftUI

struct HeadphonesList: View {
    let model: Model

    var body: some View {
        Group {
            if model.headphones.count > 6 {
                ScrollView { rows }.frame(height: 320)
            } else {
                rows
            }
        }
        .background(.quinary)
        .clipShape(.rect(cornerRadius: 16))
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(model.headphones) { one in
                if one.id != model.headphones.first?.id {
                    Divider().padding(.leading, 52).padding(.trailing, 12)
                }
                HeadphonesRow(headphones: one, model: model)
            }
        }
    }
}

private struct HeadphonesRow: View {
    let headphones: Headphones
    let model: Model

    private var phase: Headphones.Phase { model.phase(of: headphones) }
    private var isSelected: Bool { model.selected.contains(headphones.id) }
    private var isLocked: Bool { model.isSharing || model.activity != nil }

    var body: some View {
        VStack(spacing: 2) {
            Button { model.toggle(headphones.id) } label: {
                HStack(spacing: 12) {
                    Image(systemName: headphones.symbol)
                        .font(.title2)
                        .foregroundStyle(headphones.isConnected ? .primary : .secondary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(headphones.name).lineLimit(1)
                        HStack(spacing: 4) {
                            if let dot {
                                Circle().fill(dot).frame(width: 6, height: 6)
                            }
                            Text(phase.label)
                                .foregroundStyle(.secondary)
                                .contentTransition(.opacity)
                        }
                        .font(.subheadline)
                    }
                    Spacer(minLength: 0)
                    mark.frame(width: 20)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(.rect)
            }
            .buttonStyle(RowButtonStyle())
            .disabled(isLocked)
            .accessibilityLabel(headphones.name)
            .accessibilityValue(phase.label)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if headphones.isConnected, let volume = headphones.volume {
                volumeSlider(volume)
                    .padding(.leading, 52)
                    .padding(.trailing, 12)
                    .padding(.bottom, 11)
                    .transition(.opacity)
            }
        }
        .opacity(isLocked && !isSelected ? 0.45 : 1)
        .geometryGroup()  // a changing symbol or label moves along with its row
    }

    private var dot: Color? {
        switch phase {
        case .connected, .playing: .green
        case .dropped: .orange
        case .notConnected, .connecting: nil
        }
    }

    @ViewBuilder private var mark: some View {
        if phase == .connecting {
            ProgressView().controlSize(.small)
        } else if isSelected || !isLocked {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
        }
    }

    private func volumeSlider(_ volume: Float) -> some View {
        Slider(value: Binding(get: { volume }, set: { model.setVolume($0, of: headphones) }), in: 0...1) {
            Text("Volume of \(headphones.name)")
        } minimumValueLabel: {
            Image(systemName: "speaker.fill")
        } maximumValueLabel: {
            Image(systemName: "speaker.wave.3.fill")
        } onEditingChanged: { isEditing in
            model.volumeDragID = isEditing ? headphones.id : nil
        }
        .labelsHidden()
        .controlSize(.small)
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// Like .plain, but locked rows keep their color: they still show what is playing.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}
