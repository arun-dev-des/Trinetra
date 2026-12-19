import SwiftUI

@main
struct BSimulatorApp: App {
    @StateObject private var glasses = Glasses()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(glasses)
                .task { await glasses.start() }
        }
    }
}
