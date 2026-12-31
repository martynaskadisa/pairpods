import SwiftUI

struct PairView: View {
    let model: Model

    @Namespace private var glass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.appearsActive) private var appearsActive

    private static let size: CGFloat = 92

    /// Tinted glass turns gray in an inactive window, so the symbols carry the color there.
    private var playingColor: Color { appearsActive ? .white : .accentColor }

    private enum Slot: Identifiable {
        case taken(Headphones), empty(Int)

        var id: String {
            switch self {
            case .taken(let one): one.id
            case .empty(let index): "empty \(index)"
            }
        }
    }

    private var slots: [Slot] {
        let chosen = model.chosen
        return chosen.map(Slot.taken) + (0..<2).dropFirst(chosen.count).map(Slot.empty)
    }

    private var isJoined: Bool {
        model.isPlaying && model.chosen.allSatisfy(\.isConnected)
    }

    private var spacing: CGFloat { isJoined ? -6 : model.activity == nil ? 32 : 24 }

    var body: some View {
        GlassEffectContainer(spacing: 24) {
            HStack(spacing: spacing) {
                ForEach(slots) { slot in
                    circle(slot)
                        .frame(width: Self.size, height: Self.size)
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
            }
        }
        // Outside the container, which draws its glass over anything that sticks out of a circle.
        .overlay {
            HStack(spacing: spacing) {
                ForEach(slots) { slot in
                    Color.clear
                        .frame(width: Self.size, height: Self.size)
                        .overlay(alignment: .bottomTrailing) { badge(slot) }
                }
            }
        }
        .overlay {
            if isJoined {
                PlayingBars(color: appearsActive ? .white : .controlAccentColor, isMoving: !reduceMotion)
                    .id(reduceMotion)
                    .frame(width: PlayingBars.size.width, height: PlayingBars.size.height)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            if !reduceTransparency {
                Ellipse()
                    .fill(.tint)
                    .frame(width: 230, height: 90)
                    .blur(radius: 50)
                    .opacity(isJoined ? 0.45 : 0)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func circle(_ slot: Slot) -> some View {
        switch slot {
        case .empty:
            Circle()
                .strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 6]))
                .overlay {
                    Image(systemName: "headphones")
                        .font(.system(size: 32))
                        .foregroundStyle(.quaternary)
                }
        case .taken(let one):
            let phase = model.phase(of: one)
            Image(systemName: one.symbol)
                .font(.system(size: 36))
                .foregroundStyle(symbolStyle(for: phase))
                .symbolEffect(.breathe, isActive: phase == .connecting && !reduceMotion)
                .id(phase == .connecting)  // fades to the still symbol; the effect alone would finish its breath first
                .transition(.opacity)
                .frame(width: Self.size, height: Self.size)
                .glassEffect(material(for: phase), in: .circle)
                .glassEffectID(one.id, in: glass)
        }
    }

    private func symbolStyle(for phase: Headphones.Phase) -> AnyShapeStyle {
        switch phase {
        case .playing: AnyShapeStyle(playingColor)
        case .connected: AnyShapeStyle(.primary)
        case .notConnected, .connecting, .dropped: AnyShapeStyle(.tertiary)
        }
    }

    private func material(for phase: Headphones.Phase) -> Glass {
        switch phase {
        case .playing: .regular.tint(.accentColor)
        case .connected: .regular.tint(.accentColor.opacity(0.2))
        case .notConnected, .connecting, .dropped: .regular
        }
    }

    @ViewBuilder private func badge(_ slot: Slot) -> some View {
        if case .taken(let one) = slot, model.phase(of: one) == .dropped {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 24))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .orange)
                .transition(.scale.combined(with: .opacity))
        }
    }
}
