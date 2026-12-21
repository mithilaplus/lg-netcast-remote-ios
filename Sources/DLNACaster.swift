import Foundation

@MainActor
final class DLNACaster: ObservableObject {
    @Published var isCasting = false
    @Published var statusText = ""

    private let dlnaPort = 1611
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 6.0
        self.session = URLSession(configuration: cfg)
    }

    private func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func resolveAVTransportControlURL(tvIP: String) async -> URL? {
        guard let descURL = URL(string: "http://\(tvIP):\(dlnaPort)/") else { return nil }
        if let (data, resp) = try? await session.data(from: descURL),
           (resp as? HTTPURLResponse)?.statusCode == 200,
           let xml = String(data: data, encoding: .utf8) {
            if let range = xml.range(of: "AVTransport"),
               let ctrlStart = xml.range(of: "<controlURL>", range: range.upperBound..<xml.endIndex),
               let ctrlEnd = xml.range(of: "</controlURL>", range: ctrlStart.upperBound..<xml.endIndex) {
                let path = String(xml[ctrlStart.upperBound..<ctrlEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if path.hasPrefix("http") { return URL(string: path) }
                let normalized = path.hasPrefix("/") ? path : "/\(path)"
                return URL(string: "http://\(tvIP):\(dlnaPort)\(normalized)")
            }
        }
        return URL(string: "http://\(tvIP):\(dlnaPort)/AVTransport/9fe602cb-1da4-1a86-8782-ee9b63de9a23/control.xml")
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
        guard !cleanURL.isEmpty, let controlURL = await resolveAVTransportControlURL(tvIP: tvIP) else {
            statusText = "TV DLNA endpoint unreachable"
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
            statusText = "TV rejected stream (HTTP \(setCode))"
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
            statusText = "Play failed (HTTP \(playCode))"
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
