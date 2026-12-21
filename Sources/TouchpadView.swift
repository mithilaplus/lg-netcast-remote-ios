import SwiftUI

struct TouchpadView: View {
    @EnvironmentObject var client: NetCastClient
    @State private var textInput = ""
    @State private var lastTranslation: CGSize = .zero

    var body: some View {
        VStack(spacing: 14) {
            // TV Keyboard
            VStack(alignment: .leading, spacing: 10) {
                Text("TV KEYBOARD INPUT")
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    TextField("Type text to send to TV...", text: $textInput)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(Color(white: 0.15))
                        .cornerRadius(12)
                    Button("Send") {
                        client.sendText(textInput, state: "editing")
                    }
                    .buttonStyle(.borderedProminent)
                }
                HStack(spacing: 8) {
                    Button("Done / Enter") { client.sendText(textInput, state: "enter") }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color(white: 0.15))
                        .cornerRadius(12)
                    Button("Back") { client.sendKey(.back) }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color(white: 0.15))
                        .cornerRadius(12)
                    Button("Clear") { textInput = "" }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color(white: 0.15))
                        .cornerRadius(12)
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.white)
            }
            .padding(12)
            .background(Color(white: 0.10))
            .cornerRadius(16)

            // Trackpad
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color(white: 0.10))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.white.opacity(0.08), lineWidth: 1))
                VStack(spacing: 4) {
                    Text("Slide finger to move TV cursor")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.secondary)
                    Text("Tap anywhere to click")
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                }
            }
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        let dx = Int((value.translation.width - lastTranslation.width) * 1.6)
                        let dy = Int((value.translation.height - lastTranslation.height) * 1.6)
                        lastTranslation = value.translation
                        if dx != 0 || dy != 0 {
                            client.sendTouchMove(dx: dx, dy: dy)
                        }
                    }
                    .onEnded { _ in
                        lastTranslation = .zero
                    }
            )
            .onTapGesture {
                client.sendTouchClick()
            }

            HStack(spacing: 8) {
                Button("▲ Scroll Up") { client.sendTouchWheel(up: true) }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(white: 0.15))
                    .cornerRadius(12)
                Button("Click (OK)") { client.sendTouchClick() }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.blue.opacity(0.24))
                    .foregroundColor(Color(red: 0.4, green: 0.7, blue: 1.0))
                    .cornerRadius(12)
                Button("▼ Scroll Down") { client.sendTouchWheel(up: false) }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(white: 0.15))
                    .cornerRadius(12)
            }
            .font(.caption.weight(.semibold))
            .foregroundColor(.white)
        }
        .padding()
    }
}
