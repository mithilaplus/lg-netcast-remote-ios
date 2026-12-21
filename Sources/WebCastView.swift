import SwiftUI
import WebKit

struct DetectedVideo: Identifiable, Hashable {
    let url: String
    let title: String
    var id: String { url }
}

final class WebCastState: ObservableObject {
    @Published var urlString = "https://cineru.lk"
    @Published var pageTitle = "Web Cast"
    @Published var detectedVideos: [DetectedVideo] = []
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false

    weak var webView: WKWebView?

    func navigate(to raw: String) {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return }
        if !s.hasPrefix("http://") && !s.hasPrefix("https://") {
            if s.contains(".") && !s.contains(" ") {
                s = "https://\(s)"
            } else {
                let q = s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
                s = "https://www.google.com/search?q=\(q)"
            }
        }
        urlString = s
        if let url = URL(string: s) {
            webView?.load(URLRequest(url: url))
        }
    }

    func addDetected(url: String, title: String) {
        let clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.hasPrefix("http://") || clean.hasPrefix("https://") else { return }
        if !detectedVideos.contains(where: { $0.url == clean }) {
            detectedVideos.insert(DetectedVideo(url: clean, title: title.isEmpty ? "Detected Stream" : title), at: 0)
        }
    }
}

struct WebCastView: View {
    @EnvironmentObject var client: NetCastClient
    @StateObject private var dlna = DLNACaster()
    @StateObject private var state = WebCastState()
    @State private var showDetectedSheet = false
    @State private var manualURL = ""

    var body: some View {
        VStack(spacing: 0) {
            // URL Bar
            HStack(spacing: 6) {
                Button { state.webView?.goBack() } label: {
                    Image(systemName: "chevron.left").frame(width: 28, height: 34)
                }
                .disabled(!state.canGoBack)

                Button { state.webView?.goForward() } label: {
                    Image(systemName: "chevron.right").frame(width: 28, height: 34)
                }
                .disabled(!state.canGoForward)

                TextField("Enter website or search...", text: $state.urlString)
                    .textFieldStyle(.plain)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .submitLabel(.go)
                    .onSubmit { state.navigate(to: state.urlString) }
                    .padding(.horizontal, 10)
                    .frame(height: 34)
                    .background(Color(white: 0.15))
                    .cornerRadius(10)
                    .font(.footnote)

                Button {
                    if state.isLoading { state.webView?.stopLoading() }
                    else { state.webView?.reload() }
                } label: {
                    Image(systemName: state.isLoading ? "xmark" : "arrow.clockwise")
                        .frame(width: 30, height: 34)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(white: 0.08))
            .foregroundColor(.white)

            // Quick Bar: Cineru + Detected Videos Pill
            HStack(spacing: 8) {
                Button("Cineru.lk") { state.navigate(to: "https://cineru.lk") }
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(white: 0.16))
                    .foregroundColor(.white)
                    .cornerRadius(8)

                Button("Clear List") { state.detectedVideos.removeAll() }
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(white: 0.14))
                    .foregroundColor(.secondary)
                    .cornerRadius(8)

                Spacer()

                Button {
                    showDetectedSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.tv.fill")
                        Text(state.detectedVideos.isEmpty ? "Cast URL" : "Cast (\(state.detectedVideos.count))")
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(state.detectedVideos.isEmpty ? Color(white: 0.18) : Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(10)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            .background(Color(white: 0.08))

            // In-App Browser
            CastWebView(state: state)
        }
        .sheet(isPresented: $showDetectedSheet) {
            CastControlsSheet(
                state: state,
                dlna: dlna,
                manualURL: $manualURL,
                tvIP: client.tvIP,
                onToast: { client.showToast($0) }
            )
            .presentationDetents([.medium, .large])
        }
    }
}

private struct CastControlsSheet: View {
    @ObservedObject var state: WebCastState
    @ObservedObject var dlna: DLNACaster
    @Binding var manualURL: String
    let tvIP: String
    let onToast: (String) -> Void
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationView {
            List {
                if !dlna.statusText.isEmpty || dlna.isCasting {
                    Section("TV Playback (\(tvIP))") {
                        if !dlna.statusText.isEmpty {
                            Text(dlna.statusText).font(.caption).foregroundColor(.secondary)
                        }
                        HStack(spacing: 12) {
                            Button("▶ Play") { Task { await dlna.resume(tvIP: tvIP) } }
                                .buttonStyle(.bordered)
                            Button("⏸ Pause") { Task { await dlna.pause(tvIP: tvIP) } }
                                .buttonStyle(.bordered)
                            Button("⏹ Stop") { Task { await dlna.stop(tvIP: tvIP) } }
                                .buttonStyle(.bordered)
                                .tint(.pink)
                        }
                    }
                }

                Section("Detected Videos") {
                    if state.detectedVideos.isEmpty {
                        Text("Play the video inside the browser first — detected .mp4 / .m3u8 links will appear here.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(state.detectedVideos) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.title).font(.caption.bold()).lineLimit(1)
                                Text(item.url).font(.caption2).foregroundColor(.secondary).lineLimit(2)
                                Button("Cast to LG TV") {
                                    Task {
                                        let ok = await dlna.cast(videoURL: item.url, title: item.title, tvIP: tvIP)
                                        onToast(ok ? "Casting to TV!" : dlna.statusText)
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Manual Stream URL (.mp4 / .m3u8)") {
                    TextField("Paste direct video URL...", text: $manualURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                    Button("Cast Manual URL") {
                        Task {
                            let ok = await dlna.cast(videoURL: manualURL, title: "Manual Video", tvIP: tvIP)
                            onToast(ok ? "Casting to TV!" : dlna.statusText)
                        }
                    }
                    .disabled(manualURL.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Web Video Caster")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct CastWebView: UIViewRepresentable {
    @ObservedObject var state: WebCastState

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state)
    }

    func makeUIView(context: Context) -> WKWebView {
        let ucc = WKUserContentController()
        ucc.add(context.coordinator, name: "videoSniffer")

        let js = """
        (function() {
          if (window.__lgSnifferInstalled) return;
          window.__lgSnifferInstalled = true;
          function report(u) {
            if (!u || typeof u !== 'string') return;
            if (u.startsWith('blob:') || u.startsWith('data:')) return;
            try {
              window.webkit.messageHandlers.videoSniffer.postMessage({
                url: u,
                title: document.title || 'Web Video'
              });
            } catch(e) {}
          }
          function checkEl(el) {
            if (!el) return;
            if (el.currentSrc) report(el.currentSrc);
            if (el.src) report(el.src);
            el.querySelectorAll && el.querySelectorAll('source').forEach(s => { if (s.src) report(s.src); });
          }
          const origPlay = HTMLMediaElement.prototype.play;
          HTMLMediaElement.prototype.play = function() {
            checkEl(this);
            return origPlay.apply(this, arguments);
          };
          const origFetch = window.fetch;
          window.fetch = function(input) {
            const u = (typeof input === 'string') ? input : (input && input.url);
            if (u && /\\.(m3u8|mp4|mkv|webm)(\\?|$)/i.test(u)) report(u);
            return origFetch.apply(this, arguments);
          };
          const origOpen = XMLHttpRequest.prototype.open;
          XMLHttpRequest.prototype.open = function(method, url) {
            if (url && /\\.(m3u8|mp4|mkv|webm)(\\?|$)/i.test(url)) report(url);
            return origOpen.apply(this, arguments);
          };
          setInterval(() => {
            document.querySelectorAll('video').forEach(checkEl);
          }, 2000);
        })();
        """
        ucc.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: false))

        let cfg = WKWebViewConfiguration()
        cfg.userContentController = ucc
        cfg.allowsInlineMediaPlayback = true

        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        state.webView = wv

        if let url = URL(string: state.urlString) {
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let state: WebCastState
        init(state: WebCastState) { self.state = state }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "videoSniffer",
                  let dict = message.body as? [String: Any],
                  let url = dict["url"] as? String else { return }
            let title = (dict["title"] as? String) ?? "Web Video"
            Task { @MainActor in
                state.addDetected(url: url, title: title)
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor in
                state.isLoading = true
                state.canGoBack = webView.canGoBack
                state.canGoForward = webView.canGoForward
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                state.isLoading = false
                state.canGoBack = webView.canGoBack
                state.canGoForward = webView.canGoForward
                state.urlString = webView.url?.absoluteString ?? state.urlString
                state.pageTitle = webView.title ?? "Web Cast"
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if let url = navigationResponse.response.url?.absoluteString {
                let mime = navigationResponse.response.mimeType?.lowercased() ?? ""
                if mime.contains("video/") || mime.contains("mpegurl") || url.range(of: "\\.(mp4|m3u8|mkv)(\\?|$)", options: [.regularExpression, .caseInsensitive]) != nil {
                    Task { @MainActor in
                        state.addDetected(url: url, title: webView.title ?? "Direct Stream")
                    }
                }
            }
            decisionHandler(.allow)
        }
    }
}
