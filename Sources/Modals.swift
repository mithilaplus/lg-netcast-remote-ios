import SwiftUI

struct PairSheet: View {
    @EnvironmentObject var client: NetCastClient
    @Environment(\.dismiss) var dismiss
    @State private var pin = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Pair with LG TV").font(.headline)
                Spacer()
                Button("Close") { dismiss() }
            }
            Text("1. Tap \"Show PIN on TV\" — a 6-digit code will appear on your TV screen.\n2. Enter that code below and tap Pair.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Show PIN on TV") {
                Task { await client.requestPinOnTV() }
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)

            HStack {
                TextField("Enter 6-digit TV PIN", text: $pin)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(Color(white: 0.15))
                    .cornerRadius(12)
                Button("Pair") {
                    Task {
                        if await client.pair(pin: pin) {
                            dismiss()
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding()
        .background(Color(white: 0.08).ignoresSafeArea())
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var client: NetCastClient
    @Environment(\.dismiss) var dismiss
    @State private var ipInput = ""
    @State private var discovered: [DiscoveredTV] = []
    @State private var scanning = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("TV Connection Settings").font(.headline)
                Spacer()
                Button("Close") { dismiss() }
            }

            HStack {
                TextField("TV IP (e.g. 192.168.1.5)", text: $ipInput)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(Color(white: 0.15))
                    .cornerRadius(12)
                Button("Save") {
                    client.tvIP = ipInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task { await client.refreshStatus() }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }

            Button {
                Task {
                    scanning = true
                    discovered = await client.discoverTVs()
                    scanning = false
                }
            } label: {
                Text(scanning ? "Scanning Wi-Fi..." : "🔍 Auto-Discover LG TV on Wi-Fi")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(white: 0.15))
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }

            ForEach(discovered) { tv in
                Button {
                    client.tvIP = tv.ip
                    ipInput = tv.ip
                    Task { await client.refreshStatus() }
                    dismiss()
                } label: {
                    HStack {
                        Text(tv.name).foregroundColor(.white)
                        Spacer()
                        Text(tv.ip).foregroundColor(.blue).bold()
                    }
                    .padding(10)
                    .background(Color(white: 0.14))
                    .cornerRadius(12)
                }
            }
            Spacer()
        }
        .padding()
        .background(Color(white: 0.08).ignoresSafeArea())
        .onAppear { ipInput = client.tvIP }
    }
}
