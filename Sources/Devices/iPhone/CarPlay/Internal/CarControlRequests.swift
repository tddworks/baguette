import Foundation

struct CarControlRequest {
    let method: String
    let path: String
    let version: String
    let headers: [String: String]
    let body: Data

    func response(status: Int = 200, body: Data = Data(), type: String = "application/octet-stream") -> Data {
        let reason = status == 200 ? "OK" : status == 470 ? "Connection Authorization Required" : "Bad Request"
        var header = "\(version) \(status) \(reason)\r\nContent-Length: \(body.count)\r\nContent-Type: \(type)\r\nServer: AirTunes/950.7.1\r\n"
        if let sequence = headers["cseq"] { header += "CSeq: \(sequence)\r\n" }
        return Data((header + "\r\n").utf8) + body
    }
}

struct CarControlRequests {
    enum Invalid: Error { case header, length }
    private var incoming = Data()
    mutating func append(_ bytes: Data) throws -> [CarControlRequest] {
        guard incoming.count + bytes.count <= 4_210_688 else { throw Invalid.length }
        incoming.append(bytes)
        var requests: [CarControlRequest] = []
        while let end = incoming.range(of: Data("\r\n\r\n".utf8)) {
            let size = incoming.distance(from: incoming.startIndex, to: end.upperBound)
            guard size <= 16_384, let text = String(data: incoming.prefix(size), encoding: .utf8) else { throw Invalid.header }
            let lines = text.components(separatedBy: "\r\n")
            let first = lines[0].split(separator: " ")
            let isResponse = first.first.map { ["HTTP/1.1", "RTSP/1.0"].contains(String($0)) } ?? false
            guard first.count >= 3,
                  isResponse || ["HTTP/1.1", "RTSP/1.0"].contains(String(first[2])) else { throw Invalid.header }
            var headers: [String: String] = [:]
            for line in lines.dropFirst() where !line.isEmpty {
                guard let colon = line.firstIndex(of: ":") else { throw Invalid.header }
                let name = line[..<colon].lowercased()
                guard headers[name] == nil else { throw Invalid.header }
                headers[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
            guard headers["transfer-encoding"] == nil,
                  let length = Int(headers["content-length"] ?? "0"), (0...4_194_304).contains(length) else { throw Invalid.length }
            guard incoming.count >= size + length else { break }
            requests.append(CarControlRequest(method: isResponse ? "RESPONSE" : String(first[0]), path: String(first[1]), version: String(isResponse ? first[0] : first[2]),
                                              headers: headers, body: Data(incoming.dropFirst(size).prefix(length))))
            incoming.removeFirst(size + length)
        }
        guard incoming.count <= 4_210_688, incoming.count <= 16_384 || incoming.range(of: Data("\r\n\r\n".utf8)) != nil
        else { throw Invalid.header }
        return requests
    }
}
