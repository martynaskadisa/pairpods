import SwiftUI

@main
struct PairPodsApp: App {
    var body: some Scene {
        Window("PairPods", id: "main") { ContentView() }
            .windowStyle(.hiddenTitleBar)
            .windowResizability(.contentSize)
            .windowBackgroundDragBehavior(.enabled)
    }
}
