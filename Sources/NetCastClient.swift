import Foundation
import UIKit

@MainActor
final class NetCastClient: ObservableObject {
    @Published var tvIP: String {
        didSet { UserDefaults.standard.set(tvIP, forKey: "tv_ip") }
    }
    @Published var pairingKey: String {
        didSet { UserDefaults.standard.set(pairingKey, forKey: "pairing_key") }
    }
    @Published var isConnected = false
    @Published var needsPairing = false
    @Published var statusText = "Checking..."
    @Published var volumeInfo: TVVolumeInfo?
    @Published var currentChannelName = ""
    @Published var apps: [TVAppItem] = []
    @Published var channels: [TVChannelItem] = []
    @Published var toastMessage: String?

    private let roapPort = 8080
    private let dialPort = 56789
    private let session: URLSession

    init() {
        self.tvIP = UserDefaults.standard.string(forKey: "tv_ip") ?? "192.168.1.5"
        self.pairingKey = UserDefaults.standard.string(forKey: "pairing_key") ?? ""
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 4.0
        cfg.timeoutIntervalForResource = 6.0
        self.session = URLSession(configuration: cfg)
    }

    func showToast(_ msg: String) {
        toastMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if toastMessage == msg { toastMessage = nil }
        }
    }

    func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    private func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func roapAuth(type: String, value: String? = nil) async throws -> Int {
        guard let url = URL(string: "http://\(tvIP):\(roapPort)/roap/api/auth") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/atom+xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let body: String
        if let v = value {
            body = "<?xml version=\"1.0\" encoding=\"utf-8\"?><auth><type>\(type)</type><value>\(xmlEscape(v))</value></auth>"
        } else {
            body = "<?xml version=\"1.0\" encoding=\"utf-8\"?><auth><type>\(type)</type></auth>"
        }
        req.httpBody = body.data(using: .utf8)
        let (_, resp) = try await session.data(for: req)
        return (resp as? HTTPURLResponse)?.statusCode ?? 0
    }

    func requestPinOnTV() async {
        do {
            let code = try await roapAuth(type: "AuthKeyReq")
            showToast(code == 200 ? "Check TV screen for 6-digit PIN" : "PIN request failed (HTTP \(code))")
        } catch {
            showToast("TV unreachable: \(error.localizedDescription)")
        }
    }

    func pair(pin: String) async -> Bool {
        let trimmed = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("Enter the PIN shown on TV")
            return false
        }
        do {
            let code = try await roapAuth(type: "AuthReq", value: trimmed)
            if code == 200 {
                pairingKey = trimmed
                needsPairing = false
                isConnected = true
                showToast("TV Paired!")
                await refreshStatus()
                return true
            } else {
                showToast("Invalid PIN (HTTP \(code))")
                return false
            }
        } catch {
            showToast(error.localizedDescription)
            return false
        }
    }

    private func ensureSession() async -> Bool {
        guard !pairingKey.isEmpty else { return false }
        return (try? await roapAuth(type: "AuthReq", value: pairingKey)) == 200
    }

    @discardableResult
    private func roapCommand(_ innerXML: String, retryAuth: Bool = true) async -> Int {
        guard let url = URL(string: "http://\(tvIP):\(roapPort)/roap/api/command") else { return 0 }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/atom+xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = "<?xml version=\"1.0\" encoding=\"utf-8\"?><command>\(innerXML)</command>".data(using: .utf8)

        do {
            let (_, resp) = try await session.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && retryAuth && !pairingKey.isEmpty {
                if await ensureSession() {
                    return await roapCommand(innerXML, retryAuth: false)
                }
                needsPairing = true
            } else if code == 401 {
                needsPairing = true
            }
            return code
        } catch {
            return 0
        }
    }

    private func roapData(_ target: String, retryAuth: Bool = true) async -> (Int, Data) {
        guard let url = URL(string: "http://\(tvIP):\(roapPort)/roap/api/data?target=\(target)") else {
            return (0, Data())
        }
        do {
            let (data, resp) = try await session.data(from: url)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 && retryAuth && !pairingKey.isEmpty {
                if await ensureSession() {
                    return await roapData(target, retryAuth: false)
                }
                needsPairing = true
            } else if code == 401 {
                needsPairing = true
            }
            return (code, data)
        } catch {
            return (0, Data())
        }
    }

    func sendKey(_ key: ROAPKey) {
        haptic(.light)
        Task {
            let code = await roapCommand("<name>HandleKeyInput</name><value>\(key.rawValue)</value>")
            if code == 200 && [.volUp, .volDown, .mute, .chUp, .chDown].contains(key) {
                try? await Task.sleep(nanoseconds: 300_000_000)
                await refreshStatus()
            }
        }
    }

    func runScreenOffMacro() {
        haptic(.medium)
        Task {
            _ = await roapCommand("<name>HandleKeyInput</name><value>\(ROAPKey.qMenu.rawValue)</value>")
            try? await Task.sleep(nanoseconds: 450_000_000)
            for _ in 0..<4 {
                _ = await roapCommand("<name>HandleKeyInput</name><value>\(ROAPKey.down.rawValue)</value>")
                try? await Task.sleep(nanoseconds: 160_000_000)
            }
            for _ in 0..<2 {
                _ = await roapCommand("<name>HandleKeyInput</name><value>\(ROAPKey.right.rawValue)</value>")
                try? await Task.sleep(nanoseconds: 160_000_000)
            }
            showToast("Screen Off in 3s...")
        }
    }

    func sendTouchMove(dx: Int, dy: Int) {
        Task {
            await roapCommand("<name>HandleTouchMove</name><x>\(dx)</x><y>\(dy)</y>")
        }
    }

    func sendTouchClick() {
        haptic(.medium)
        Task {
            await roapCommand("<name>HandleTouchClick</name>")
        }
    }

    func sendTouchWheel(up: Bool) {
        haptic(.light)
        Task {
            await roapCommand("<name>HandleTouchWheel</name><value>\(up ? "up" : "down")</value>")
        }
    }

    func sendText(_ text: String, state: String = "editing") {
        Task {
            let code = await roapCommand("<name>HandleTextInput</name><value>\(xmlEscape(text))</value><state>\(xmlEscape(state))</state>")
            if code == 200 {
                showToast(state == "enter" ? "Submitted" : "Sent to TV")
            }
        }
    }

    func launchApp(_ app: TVAppItem) {
        haptic(.medium)
        Task {
            let code = await roapCommand("<name>AppExecute</name><auid>\(xmlEscape(app.auid))</auid><appname>\(xmlEscape(app.name))</appname>")
            showToast(code == 200 ? "Launching \(app.name)" : "Failed to launch")
        }
    }

    func switchChannel(_ ch: TVChannelItem) {
        haptic(.medium)
        Task {
            let code = await roapCommand(
                "<name>HandleChannelChange</name><major>\(xmlEscape(ch.major))</major><minor>\(xmlEscape(ch.minor))</minor><sourceIndex>\(xmlEscape(ch.sourceIndex))</sourceIndex><physicalNum>\(xmlEscape(ch.physicalNum))</physicalNum>"
            )
            if code == 200 {
                showToast("Switched to \(ch.chname)")
                try? await Task.sleep(nanoseconds: 400_000_000)
                await refreshStatus()
            }
        }
    }

    func refreshStatus() async {
        let (vCode, vData) = await roapData("volume_info")
        let (cCode, cData) = await roapData("cur_channel")

        if vCode == 200 || cCode == 200 {
            isConnected = true
            needsPairing = false
            if vCode == 200, let item = SimpleROAPXML.parseItems(vData).first {
                volumeInfo = TVVolumeInfo(level: item["level"] ?? "?", muted: item["mute"] == "true")
            }
            if cCode == 200, let ch = SimpleROAPXML.parseItems(cData).first {
                let maj = ch["major"] ?? ""
                let name = ch["chname"] ?? ""
                currentChannelName = "CH \(maj) \(name)".trimmingCharacters(in: .whitespaces)
            }
            let volStr = volumeInfo.map { "Vol \($0.level)\($0.muted ? " (Muted)" : "")" } ?? ""
            statusText = [currentChannelName, volStr].filter { !$0.isEmpty }.joined(separator: " • ")
            if statusText.isEmpty { statusText = "Connected (\(tvIP))" }
        } else if vCode == 401 || cCode == 401 {
            isConnected = false
            needsPairing = true
            statusText = "Tap PIN to pair TV"
        } else {
            isConnected = false
            statusText = "\(tvIP) (Offline)"
        }
    }

    func loadApps() async {
        var result: [TVAppItem] = []
        var seen = Set<String>()
        for t in ["1", "3"] {
            let enc = "applist_get%26type%3D\(t)%26index%3D0%26number%3D100"
            let (code, data) = await roapData(enc)
            if code == 200 {
                for item in SimpleROAPXML.parseItems(data) {
                    if let auid = item["auid"], !auid.isEmpty, !seen.contains(auid) {
                        seen.insert(auid)
                        result.append(TVAppItem(auid: auid, name: item["name"] ?? auid))
                    }
                }
            }
        }
        apps = result
    }

    func appIconURL(for app: TVAppItem) -> URL? {
        var comps = URLComponents(string: "http://\(tvIP):\(roapPort)/roap/api/data")
        comps?.queryItems = [
            URLQueryItem(name: "target", value: "appicon_get"),
            URLQueryItem(name: "auid", value: app.auid),
            URLQueryItem(name: "appname", value: app.name),
        ]
        return comps?.url
    }

    func loadChannels() async {
        let (code, data) = await roapData("channel_list")
        if code == 200 {
            channels = SimpleROAPXML.parseItems(data).map { item in
                TVChannelItem(
                    major: item["major"] ?? "0",
                    minor: item["minor"] ?? "0",
                    sourceIndex: item["sourceIndex"] ?? "1",
                    physicalNum: item["physicalNum"] ?? "0",
                    chname: item["chname"] ?? "Channel \(item["major"] ?? "-")"
                )
            }
        }
    }

    func fetchScreenshot() async -> UIImage? {
        let (code, data) = await roapData("screen_image")
        if code == 200, !data.isEmpty {
            return UIImage(data: data)
        }
        return nil
    }

    // MARK: - YouTube DIAL
    func extractYouTubeID(_ input: String) -> String? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil {
            return s
        }
        let pattern = "(?:v=|/v/|youtu\\.be/|/embed/|/shorts/|/live/)([A-Za-z0-9_-]{11})"
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let range = Range(match.range(at: 1), in: s) {
            return String(s[range])
        }
        return nil
    }

    func playYouTube(_ input: String) async {
        guard let vid = extractYouTubeID(input) else {
            showToast("Invalid YouTube link or ID")
            return
        }
        guard let url = URL(string: "http://\(tvIP):\(dialPort)/apps/YouTube") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = "v=\(vid)".data(using: .utf8)
        do {
            let (_, resp) = try await session.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            showToast((code == 200 || code == 201) ? "Playing YouTube (\(vid))" : "YouTube failed (HTTP \(code))")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    func stopYouTube() async {
        guard let url = URL(string: "http://\(tvIP):\(dialPort)/apps/YouTube/run") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        do {
            let (_, resp) = try await session.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            showToast((code == 200 || code == 204 || code == 404) ? "YouTube stopped" : "Stop failed")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - SSDP Discovery
    func discoverTVs() async -> [DiscoveredTV] {
        await Task.detached(priority: .userInitiated) {
            var results: [String: DiscoveredTV] = [:]
            let sock = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard sock >= 0 else { return [] }
            defer { Darwin.close(sock) }

            var tv = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = in_port_t(1900).bigEndian
            addr.sin_addr.s_addr = inet_addr("239.255.255.250")

            let msg = "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: \"ssdp:discover\"\r\nMX: 1\r\nST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n"
            _ = msg.withCString { ptr in
                withUnsafePointer(to: &addr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        Darwin.sendto(sock, ptr, strlen(ptr), 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }

            var buf = [UInt8](repeating: 0, count: 4096)
            var sender = sockaddr_in()
            var senderLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let deadline = Date().addingTimeInterval(2.2)

            while Date() < deadline {
                let n = withUnsafeMutablePointer(to: &sender) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        Darwin.recvfrom(sock, &buf, buf.count, 0, sa, &senderLen)
                    }
                }
                if n <= 0 { break }
                let str = String(bytes: buf[0..<n], encoding: .utf8) ?? ""
                let ip = String(cString: inet_ntoa(sender.sin_addr))
                if str.localizedCaseInsensitiveContains("LG") || str.localizedCaseInsensitiveContains("MediaRenderer") {
                    var name = "LG TV (\(ip))"
                    for line in str.components(separatedBy: "\r\n") {
                        if line.lowercased().hasPrefix("dlnadevicename.lge.com:") {
                            let rawName = line.split(separator: ":", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces) ?? ""
                            name = rawName.removingPercentEncoding ?? name
                        }
                    }
                    results[ip] = DiscoveredTV(ip: ip, name: name)
                }
            }
            return Array(results.values)
        }.value
    }
}

private final class SimpleROAPXML: NSObject, XMLParserDelegate {
    private var items: [[String: String]] = []
    private var currentItem: [String: String]?
    private var currentTag: String?
    private var currentValue = ""

    static func parseItems(_ data: Data) -> [[String: String]] {
        let delegate = SimpleROAPXML()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.items
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if elementName == "data" {
            currentItem = [:]
        } else if currentItem != nil {
            currentTag = elementName
            currentValue = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentTag != nil { currentValue += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "data", let item = currentItem {
            items.append(item)
            currentItem = nil
        } else if let tag = currentTag, elementName == tag {
            currentItem?[tag] = currentValue.trimmingCharacters(in: .whitespacesAndNewlines)
            currentTag = nil
        }
    }
}
