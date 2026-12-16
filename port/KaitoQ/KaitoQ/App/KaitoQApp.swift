import SwiftUI

@main
struct KaitoQApp: App {
    @StateObject private var audio = AudioEngine()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(audio)
                .preferredColorScheme(.dark)
        }
    }
}
