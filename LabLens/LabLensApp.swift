import SwiftUI

@main
struct LabLensApp: App {
    @State private var store = LabStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
    }
}
