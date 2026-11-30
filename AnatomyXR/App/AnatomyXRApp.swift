import SwiftUI

@main
struct AnatomyXRApp: App {
    @State private var controllerMonitor = ControllerMonitor()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(controllerMonitor)
        }
    }
}
