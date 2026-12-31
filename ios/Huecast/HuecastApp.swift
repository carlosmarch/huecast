import SwiftUI

@main
struct HuecastApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .onAppear { model.start() }
                .onOpenURL { model.open(url: $0) }
                .onChange(of: phase) { _, new in
                    model.isActive = new == .active
                    if new == .active { model.becameActive() }
                }
        }
    }
}
