import SwiftUI

struct ContentView: View {
    @State private var model = Model()
    @State private var height: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            PairView(model: model)
                .padding(.bottom, 16)
            StatusView(status: Status(model))
                .padding(.bottom, 20)
            if !model.headphones.isEmpty {
                HeadphonesList(model: model)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
            ActionsView(model: model)
                .geometryGroup()  // the button on its way out moves along with the new one
        }
        .padding(.top, 8)
        .padding([.horizontal, .bottom], 20)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .animation(motion, value: AnimatedState(model))
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { newHeight in
            guard model.isLoaded else { return }
            withAnimation(motion) { height = newHeight }
        }
        .modifier(GlidingHeight(height: height))
        .task { await model.watch() }
    }

    private var hasAppeared: Bool { height != nil }
    private var motion: Animation? { reduceMotion || !hasAppeared ? nil : .smooth(duration: 0.45) }
}

/// Makes the window grow and shrink along with its content.
/// Without this it takes its new size at once and the content catches up.
private struct GlidingHeight: ViewModifier, Animatable {
    var height: CGFloat?

    var animatableData: CGFloat {
        get { height ?? 0 }
        set { if height != nil { height = newValue } }
    }

    func body(content: Content) -> some View {
        content.frame(height: height, alignment: .top)
    }
}

private struct AnimatedState: Equatable {
    let ids: [String]
    let connected: [Bool]
    let selected: [String]
    let isSharing: Bool
    let activity: Model.Activity?
    let status: Status

    @MainActor init(_ model: Model) {
        ids = model.headphones.map(\.id)
        connected = model.headphones.map(\.isConnected)
        selected = model.selected
        isSharing = model.isSharing
        activity = model.activity
        status = Status(model)
    }
}
