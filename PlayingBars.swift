import SwiftUI

/// The small moving bars between two playing headphones. Sharing can go on for hours, and Core Animation
/// moves these without waking the app; a repeating SwiftUI animation or symbol effect redraws it every frame.
struct PlayingBars: NSViewRepresentable {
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
