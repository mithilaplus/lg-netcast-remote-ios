import Foundation

@MainActor
final class DLNACaster: ObservableObject {
    @Published var isCasting = false
    @Published var statusText = ""

    private var cachedControlURL: URL?
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8.0
        self.session = URLSession(configuration: cfg)
    }

    private func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func discoverLocationURL(tvIP: String) async -> URL? {
        await Task.detached(priority: .userInitiated) {
            let sock = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard sock >= 0 else { return nil }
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
                let ip = String(cString: inet_ntoa(sender.sin_addr))
                if ip != tvIP { continue }
                let str = String(bytes: buf[0..<n], encoding: .utf8) ?? ""
                for line in str.components(separatedBy: "\r\n") {
                    if line.lowercased().hasPrefix("location:") {
                        let loc = line.split(separator: ":", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces) ?? ""
                        if let u = URL(string: loc) { return u }
                    }
                }
            }
            return nil
        }.value
    }

    private func resolveAVTransportControlURL(tvIP: String, forceRefresh: Bool = false) async -> URL? {
        if !forceRefresh, let cached = cachedControlURL, cached.host == tvIP {
            return cached
        }
        guard let descURL = await discoverLocationURL(tvIP: tvIP) else {
            return nil
        }
        if let (data, resp) = try? await session.data(from: descURL),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let xml = String(data: data, encoding: .utf8),
           let range = xml.range(of: "AVTransport"),
           let ctrlStart = xml.range(of: "<controlURL>", range: range.upperBound..<xml.endIndex),
           let ctrlEnd = xml.range(of: "</controlURL>", range: ctrlStart.upperBound..<xml.endIndex) {
            let path = String(xml[ctrlStart.upperBound..<ctrlEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if path.hasPrefix("http"), let full = URL(string: path) {
                cachedControlURL = full
                return full
            }
            let normalized = path.hasPrefix("/") ? path : "/\(path)"
            var comps = URLComponents(url: descURL, resolvingAgainstBaseURL: false)
            comps?.path = normalized
            if let resolved = comps?.url {
                cachedControlURL = resolved
                return resolved
            }
        }
        return nil
    }

    private func soapRequest(controlURL: URL, action: String, bodyInner: String) async -> (Int, String) {
        let envelope = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:\(action) xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">
              \(bodyInner)
            </u:\(action)>
          </s:Body>
        </s:Envelope>
        """
        var req = URLRequest(url: controlURL)
        req.httpMethod = "POST"
        req.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        req.setValue("\"urn:schemas-upnp-org:service:AVTransport:1#\(action)\"", forHTTPHeaderField: "SOAPAction")
        req.httpBody = envelope.data(using: .utf8)

        do {
            let (data, resp) = try await session.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let txt = String(data: data, encoding: .utf8) ?? ""
            return (code, txt)
        } catch {
            return (0, error.localizedDescription)
        }
    }

    func cast(videoURL: String, title: String = "Web Video", tvIP: String) async -> Bool {
        let cleanURL = videoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty else { return false }
        statusText = "Finding TV DLNA..."
        guard let controlURL = await resolveAVTransportControlURL(tvIP: tvIP, forceRefresh: true) else {
            statusText = "TV DLNA not found (is TV ON?)"
            return false
        }

        statusText = "Sending to TV..."
        let mime = cleanURL.lowercased().contains(".m3u8") ? "application/x-mpegURL" : "video/mp4"
        let didl = """
        <DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">
          <item id="0" parentID="-1" restricted="1">
            <dc:title>\(xmlEscape(title))</dc:title>
            <upnp:class>object.item.videoItem</upnp:class>
            <res protocolInfo="http-get:*:\(mime):*">\(xmlEscape(cleanURL))</res>
          </item>
        </DIDL-Lite>
        """

        let setBody = """
        <InstanceID>0</InstanceID>
        <CurrentURI>\(xmlEscape(cleanURL))</CurrentURI>
        <CurrentURIMetaData>\(xmlEscape(didl))</CurrentURIMetaData>
        """
        let (setCode, _) = await soapRequest(controlURL: controlURL, action: "SetAVTransportURI", bodyInner: setBody)
        guard setCode == 200 else {
            statusText = "TV rejected URI (HTTP \(setCode))"
            isCasting = false
            return false
        }

        let (playCode, _) = await soapRequest(
            controlURL: controlURL,
            action: "Play",
            bodyInner: "<InstanceID>0</InstanceID><Speed>1</Speed>"
        )
        if playCode == 200 {
            isCasting = true
            statusText = "Playing on TV"
            return true
        } else {
            statusText = "TV cannot play HTTPS/HLS directly (HTTP \(playCode))"
            isCasting = false
            return false
        }
    }

    func pause(tvIP: String) async {
        guard let controlURL = await resolveAVTransportControlURL(tvIP: tvIP) else { return }
        _ = await soapRequest(controlURL: controlURL, action: "Pause", bodyInner: "<InstanceID>0</InstanceID>")
        statusText = "Paused"
    }

    func resume(tvIP: String) async {
        guard let controlURL = await resolveAVTransportControlURL(tvIP: tvIP) else { return }
        _ = await soapRequest(controlURL: controlURL, action: "Play", bodyInner: "<InstanceID>0</InstanceID><Speed>1</Speed>")
        statusText = "Playing on TV"
    }

    func stop(tvIP: String) async {
        guard let controlURL = await resolveAVTransportControlURL(tvIP: tvIP) else { return }
        _ = await soapRequest(controlURL: controlURL, action: "Stop", bodyInner: "<InstanceID>0</InstanceID>")
        isCasting = false
        statusText = "Stopped"
    }
}
