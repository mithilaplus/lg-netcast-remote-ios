import SwiftUI
import UIKit

struct ChannelsView: View {
    @EnvironmentObject var client: NetCastClient
    @State private var search = ""
    @State private var snapshot: UIImage?
    @State private var snapshotMsg = "Tap Capture to grab current TV screen"

    private var filteredChannels: [TVChannelItem] {
        if search.isEmpty { return client.channels }
        return client.channels.filter {
            "\($0.major) \($0.chname)".localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Screenshot
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("TV SCREEN SNAPSHOT")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("📷 Capture") {
                            Task {
                                snapshotMsg = "Capturing..."
                                if let img = await client.fetchScreenshot() {
                                    snapshot = img
                                } else {
                                    snapshot = nil
                                    snapshotMsg = "Screen capture not supported on this TV/mode."
                                }
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }

                    if let img = snapshot {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .cornerRadius(12)
                    } else {
                        Text(snapshotMsg)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 100)
                            .background(Color(white: 0.06))
                            .cornerRadius(12)
                    }
                }
                .padding(12)
                .background(Color(white: 0.10))
                .cornerRadius(16)

                // Channel List
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("CHANNEL LIST")
                            .font(.caption.bold())
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("↻ Refresh") {
                            Task { await client.loadChannels() }
                        }
                        .font(.caption.weight(.semibold))
                    }

                    TextField("Search channels...", text: $search)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(Color(white: 0.15))
                        .cornerRadius(12)

                    if filteredChannels.isEmpty {
                        Text("Tap Refresh after pairing to load channels.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 60)
                    } else {
                        LazyVStack(spacing: 6) {
                            ForEach(filteredChannels) { ch in
                                Button {
                                    client.switchChannel(ch)
                                } label: {
                                    HStack {
                                        Text(ch.major)
                                            .font(.subheadline.bold())
                                            .foregroundColor(.blue)
                                            .frame(width: 44, alignment: .leading)
                                        Text(ch.chname)
                                            .font(.subheadline)
                                            .foregroundColor(.white)
                                        Spacer()
                                    }
                                    .padding(10)
                                    .background(Color(white: 0.14))
                                    .cornerRadius(12)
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
            if client.channels.isEmpty && !client.pairingKey.isEmpty {
                await client.loadChannels()
            }
        }
    }
}
