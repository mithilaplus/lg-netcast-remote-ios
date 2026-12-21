import SwiftUI

struct RemoteView: View {
    @EnvironmentObject var client: NetCastClient
    @State private var showNumpad = false

    private let shortcuts: [(String, ROAPKey)] = [
        ("Info", .info), ("Guide", .epg), ("Settings", .menu),
        ("Aspect", .aspect), ("Subtitles", .subtitle), ("Audio", .audio),
        ("AV Mode", .avMode), ("Energy", .energy), ("Prev CH", .prevCh),
        ("Favorites", .fav), ("Simplink", .simplink),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                // Top Row
                HStack(spacing: 10) {
                    CircleButton(systemImage: "power", tint: .pink) { client.sendKey(.power) }
                    PillButton(title: "Input") { client.sendKey(.input) }
                    PillButton(title: "123") { showNumpad = true }
                    CircleButton(systemImage: "speaker.slash.fill", tint: .primary) { client.sendKey(.mute) }
                }

                // Core Rockers + D-Pad (sized for iPhone 12 Pro 390pt width)
                HStack(spacing: 12) {
                    RockerView(
                        topLabel: "+",
                        centerLabel: client.volumeInfo.map { "VOL \($0.level)" } ?? "VOL",
                        bottomLabel: "−",
                        onTop: { client.sendKey(.volUp) },
                        onBottom: { client.sendKey(.volDown) }
                    )

                    DPadView(
                        onUp: { client.sendKey(.up) },
                        onDown: { client.sendKey(.down) },
                        onLeft: { client.sendKey(.left) },
                        onRight: { client.sendKey(.right) },
                        onOK: { client.sendKey(.ok) }
                    )

                    RockerView(
                        topLabel: "▲",
                        centerLabel: "CH",
                        bottomLabel: "▼",
                        onTop: { client.sendKey(.chUp) },
                        onBottom: { client.sendKey(.chDown) }
                    )
                }
                .padding(.vertical, 2)

                // Navigation Row
                HStack(spacing: 8) {
                    PillButton(title: "Back") { client.sendKey(.back) }
                    PillButton(title: "Home", accent: true) { client.sendKey(.home) }
                    PillButton(title: "Exit") { client.sendKey(.exit) }
                    PillButton(title: "Q.Menu") { client.sendKey(.qMenu) }
                }

                // Media Playback
                HStack(spacing: 8) {
                    MediaButton(systemImage: "backward.fill") { client.sendKey(.rew) }
                    MediaButton(systemImage: "play.fill") { client.sendKey(.play) }
                    MediaButton(systemImage: "pause.fill") { client.sendKey(.pause) }
                    MediaButton(systemImage: "stop.fill") { client.sendKey(.stop) }
                    MediaButton(systemImage: "forward.fill") { client.sendKey(.ff) }
                }
                .padding(8)
                .background(Color(white: 0.10))
                .cornerRadius(16)

                // Color Keys
                HStack(spacing: 10) {
                    ColorPill(color: .red) { client.sendKey(.red) }
                    ColorPill(color: .green) { client.sendKey(.green) }
                    ColorPill(color: .yellow) { client.sendKey(.yellow) }
                    ColorPill(color: .blue) { client.sendKey(.blue) }
                }

                // Extra TV Functions
                VStack(alignment: .leading, spacing: 10) {
                    Text("TV FUNCTIONS & SHORTCUTS")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        Button {
                            client.runScreenOffMacro()
                        } label: {
                            Text("🌙 Screen Off")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(Color.indigo.opacity(0.32))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                        ForEach(shortcuts, id: \.0) { label, key in
                            Button {
                                client.sendKey(key)
                            } label: {
                                Text(label)
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(Color(white: 0.14))
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color(white: 0.10))
                .cornerRadius(16)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .sheet(isPresented: $showNumpad) {
            NumpadSheet()
                .presentationDetents([.medium])
        }
    }
}

private struct CircleButton: View {
    let systemImage: String
    let tint: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 52, height: 52)
                .background(tint == .pink ? Color.pink.opacity(0.18) : Color(white: 0.15))
                .clipShape(Circle())
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PillButton: View {
    let title: String
    var accent = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(accent ? Color.blue.opacity(0.24) : Color(white: 0.15))
                .foregroundColor(accent ? Color(red: 0.4, green: 0.7, blue: 1.0) : .white)
                .cornerRadius(14)
        }
    }
}

private struct MediaButton: View {
    let systemImage: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16))
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Color(white: 0.16))
                .foregroundColor(.white)
                .cornerRadius(12)
        }
    }
}

private struct ColorPill: View {
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 14)
                .fill(color)
                .frame(height: 28)
        }
    }
}

private struct RockerView: View {
    let topLabel: String
    let centerLabel: String
    let bottomLabel: String
    let onTop: () -> Void
    let onBottom: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onTop) {
                Text(topLabel)
                    .font(.title3.weight(.semibold))
                    .frame(width: 48, height: 54)
                    .background(Color(white: 0.16))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
            }
            Spacer()
            Text(centerLabel)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
            Spacer()
            Button(action: onBottom) {
                Text(bottomLabel)
                    .font(.title3.weight(.semibold))
                    .frame(width: 48, height: 54)
                    .background(Color(white: 0.16))
                    .foregroundColor(.white)
                    .clipShape(Capsule())
            }
        }
        .padding(5)
        .frame(width: 58, height: 168)
        .background(Color(white: 0.10))
        .clipShape(Capsule())
    }
}

private struct DPadView: View {
    let onUp: () -> Void
    let onDown: () -> Void
    let onLeft: () -> Void
    let onRight: () -> Void
    let onOK: () -> Void

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(white: 0.12))
                .frame(width: 178, height: 178)
                .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))

            VStack {
                Button(action: onUp) {
                    Image(systemName: "chevron.up").font(.title3.bold()).frame(width: 52, height: 44)
                }
                Spacer()
                Button(action: onDown) {
                    Image(systemName: "chevron.down").font(.title3.bold()).frame(width: 52, height: 44)
                }
            }
            .frame(height: 170)
            .foregroundColor(.white)

            HStack {
                Button(action: onLeft) {
                    Image(systemName: "chevron.left").font(.title3.bold()).frame(width: 44, height: 52)
                }
                Spacer()
                Button(action: onRight) {
                    Image(systemName: "chevron.right").font(.title3.bold()).frame(width: 44, height: 52)
                }
            }
            .frame(width: 170)
            .foregroundColor(.white)

            Button(action: onOK) {
                Text("OK")
                    .font(.headline.bold())
                    .foregroundColor(.white)
                    .frame(width: 68, height: 68)
                    .background(Color(white: 0.20))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
            }
        }
    }
}

private struct NumpadSheet: View {
    @EnvironmentObject var client: NetCastClient
    @Environment(\.dismiss) var dismiss
    private let keys: [(String, ROAPKey)] = [
        ("1", .num1), ("2", .num2), ("3", .num3),
        ("4", .num4), ("5", .num5), ("6", .num6),
        ("7", .num7), ("8", .num8), ("9", .num9),
        ("-", .dash), ("0", .num0), ("Prev", .prevCh),
    ]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Number Pad").font(.headline)
                Spacer()
                Button("Done") { dismiss() }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(keys, id: \.0) { label, key in
                    Button {
                        client.sendKey(key)
                    } label: {
                        Text(label)
                            .font(.title2.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Color(white: 0.16))
                            .foregroundColor(.white)
                            .cornerRadius(14)
                    }
                }
            }
        }
        .padding()
        .background(Color(white: 0.08).ignoresSafeArea())
    }
}
