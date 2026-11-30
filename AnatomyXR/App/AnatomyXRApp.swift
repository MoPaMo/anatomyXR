import SwiftUI

@main
struct AnatomyXRApp: App {
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(app.monitor)
        }
    }
}
