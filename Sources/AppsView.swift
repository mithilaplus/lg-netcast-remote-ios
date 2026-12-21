import SwiftUI
import UIKit

struct AppsView: View {
    @EnvironmentObject var client: NetCastClient
    @State private var ytUrl = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // YouTube DIAL Cast
                VStack(alignment: .leading, spacing: 10) {
                    Text("CAST YOUTUBE TO TV (DIAL)")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                    HStack(spacing: 8) {
                        TextField("Paste YouTube link or video ID...", text: $ytUrl)
                            .textFieldStyle(.plain)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .padding(10)
                            .background(Color(white: 0.15))
                            .cornerRadius(12)
                        Button("Play") {
                            Task { await client.playYouTube(ytUrl) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    HStack(spacing: 10) {
                        Button("📋 Paste Link") {
                            if let s = UIPasteboard.general.string { ytUrl = s }
                        }
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Color(white: 0.15))
                        .foregroundColor(.white)
                        .cornerRadius(12)

                        Button("⏹ Stop YouTube") {
                            Task { await client.stopYouTube() }
                        }
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Color.pink.opacity(0.18))
                        .foregroundColor(.pink)
                        .cornerRadius(12)
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(12)
                .background(Color(white: 0.10))
                .cornerRadius(16)

                // Installed TV Apps
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("TV INSTALLED APPS")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("↻ Refresh") {
                            Task { await client.loadApps() }
                        }
                        .font(.caption.weight(.semibold))
                    }

                    if client.apps.isEmpty {
                        Text("Tap Refresh after pairing to load TV apps.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 70)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(client.apps) { app in
                                Button {
                                    client.launchApp(app)
                                } label: {
                                    VStack(spacing: 6) {
                                        AsyncImage(url: client.appIconURL(for: app)) { img in
                                            img.resizable().scaledToFit()
                                        } placeholder: {
                                            RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.12))
                                        }
                                        .frame(width: 44, height: 44)
                                        .cornerRadius(10)

                                        Text(app.name)
                                            .font(.caption2.weight(.medium))
                                            .lineLimit(1)
                                            .foregroundColor(.white)
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity)
                                    .background(Color(white: 0.14))
                                    .cornerRadius(14)
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color(white: 0.10))
                .cornerRadius(16)
            }
            .padding()
        }
        .task {
            if client.apps.isEmpty && !client.pairingKey.isEmpty {
                await client.loadApps()
            }
        }
    }
}
