import SwiftUI

struct ContentView: View {
    @State private var model = Model()
    @State private var height: CGFloat?  // unknown until the headphones have loaded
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
        .animation(motion, value: Look(model))
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { newHeight in
            guard model.isLoaded else { return }
            withAnimation(motion) { height = newHeight }
        }
        .modifier(GlidingHeight(height: height))
        .task { await model.watch() }
    }

    /// The list that shows up right after launch just appears; what changes after that moves.
    private var motion: Animation? { reduceMotion || height == nil ? nil : .smooth(duration: 0.45) }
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

/// Everything that changes how the window looks, except volume: a dragged slider must not animate.
private struct Look: Equatable {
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

/// What one pair of headphones is doing right now.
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

extension Model {
    func phase(of one: Headphones) -> Phase {
        if activity == .connecting(one.id) { return .connecting }
        if isSharing, activity != .stopping, selected.contains(one.id) { return one.isConnected ? .playing : .dropped }
        return one.isConnected ? .connected : .notConnected
    }

    /// The selected headphones, in the order they are listed.
    var chosen: [Headphones] { headphones.filter { selected.contains($0.id) } }
}

// MARK: Status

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
        } else if case .connecting(let id) = model.activity {
            (title, detail) = ("Connecting", model.headphones.first { $0.id == id }?.name ?? "")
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

private struct StatusView: View {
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

// MARK: The pair

/// The two chosen headphones as glass circles: apart while idle, one shape while sharing.
private struct PairView: View {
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
        return chosen.map(Slot.taken) + (chosen.count..<2).map(Slot.empty)
    }

    private var isJoined: Bool {
        model.isSharing && model.activity != .stopping && model.chosen.allSatisfy(\.isConnected)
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
        .accessibilityHidden(true)  // the status and the list say the same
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
                .foregroundStyle(phase == .playing ? AnyShapeStyle(playingColor) : phase == .connected ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .symbolEffect(.breathe, isActive: phase == .connecting && !reduceMotion)
                .id(phase == .connecting)  // fades to the still symbol; the effect alone would finish its breath first
                .transition(.opacity)
                .frame(width: Self.size, height: Self.size)
                .glassEffect(material(for: phase), in: .circle)
                .glassEffectID(one.id, in: glass)
        }
    }

    private func material(for phase: Phase) -> Glass {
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

/// The small moving bars between two playing headphones. Sharing can go on for hours, and Core Animation
/// moves these without waking the app; a repeating SwiftUI animation or symbol effect redraws it every frame.
private struct PlayingBars: NSViewRepresentable {
    let color: NSColor
    let isMoving: Bool

    private static let bars: [(height: CGFloat, seconds: Double)] = [(8, 0.62), (15, 0.78), (11, 0.54), (6, 0.7)]
    private static let width: CGFloat = 3
    private static let gap: CGFloat = 2
    static let size = CGSize(width: CGFloat(bars.count) * (width + gap) - gap, height: 16)

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        for (index, bar) in Self.bars.enumerated() {
            let layer = CALayer()
            layer.bounds.size = CGSize(width: Self.width, height: bar.height)
            layer.position = CGPoint(x: Self.width / 2 + CGFloat(index) * (Self.width + Self.gap), y: Self.size.height / 2)
            layer.cornerRadius = Self.width / 2
            if isMoving {
                let animation = CABasicAnimation(keyPath: "bounds.size.height")
                animation.fromValue = bar.height
                animation.toValue = Self.width + 1
                animation.duration = bar.seconds
                animation.autoreverses = true
                animation.repeatCount = .infinity
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                animation.isRemovedOnCompletion = false
                layer.add(animation, forKey: "playing")
            }
            view.layer?.addSublayer(layer)
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        for layer in view.layer?.sublayers ?? [] { layer.backgroundColor = color.cgColor }
    }
}

// MARK: The list

private struct HeadphonesList: View {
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

    private var phase: Phase { model.phase(of: headphones) }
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
            model.adjusting = isEditing ? headphones.id : nil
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

// MARK: Actions

private struct ActionsView: View {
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
