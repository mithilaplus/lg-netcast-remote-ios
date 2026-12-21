import SwiftUI

@main
struct LGRemoteApp: App {
    @StateObject private var client = NetCastClient()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(client)
                .preferredColorScheme(.dark)
        }
    }
}
