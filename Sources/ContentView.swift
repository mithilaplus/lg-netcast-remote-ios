import SwiftUI

struct ContentView: View {
    @EnvironmentObject var client: NetCastClient
    @State private var showPair = false

    var body: some View {
        ZStack(alignment: .top) {
            TabView {
                RemoteView()
                    .tabItem { Label("Remote", systemImage: "tv") }
                TouchpadView()
                    .tabItem { Label("Touchpad", systemImage: "hand.point.up.left") }
                AppsView()
                    .tabItem { Label("Apps & YT", systemImage: "play.rectangle") }
                ChannelsView()
                    .tabItem { Label("Channels", systemImage: "antenna.radiowaves.left.and.right") }
                SettingsTabView(showPair: $showPair)
                    .tabItem { Label("TV Setup", systemImage: "gearshape.fill") }
            }
            .background(Color(white: 0.04).ignoresSafeArea())

            if let toast = client.toastMessage {
                Text(toast)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.18).opacity(0.95))
                    .foregroundColor(.white)
                    .cornerRadius(18)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showPair) {
            PairSheet().presentationDetents([.medium])
        }
        .onChange(of: client.needsPairing) { needed in
            if needed { showPair = true }
        }
        .task {
            await client.refreshStatus()
        }
    }
}

