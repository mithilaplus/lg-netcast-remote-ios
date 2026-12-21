import SwiftUI

struct ContentView: View {
    @EnvironmentObject var client: NetCastClient
    @State private var showPair = false
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                // Header
                HStack {
                    Button {
                        showSettings = true
                    } label: {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(client.isConnected ? Color.green : (client.needsPairing ? Color.yellow : Color.gray))
                                .frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("LG 32LB582D")
                                    .font(.subheadline.bold())
                                    .foregroundColor(.white)
                                Text(client.statusText)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    Spacer()
                    Button("PIN") { showPair = true }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(white: 0.16))
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill")
                            .padding(7)
                            .background(Color(white: 0.16))
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(white: 0.06))

                TabView {
                    RemoteView()
                        .tabItem { Label("Remote", systemImage: "tv") }
                    TouchpadView()
                        .tabItem { Label("Touchpad", systemImage: "hand.point.up.left") }
                    AppsView()
                        .tabItem { Label("Apps & YT", systemImage: "play.rectangle") }
                    ChannelsView()
                        .tabItem { Label("Channels", systemImage: "antenna.radiowaves.left.and.right") }
                }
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
        .sheet(isPresented: $showSettings) {
            SettingsSheet().presentationDetents([.medium])
        }
        .task {
            await client.refreshStatus()
        }
    }
}
