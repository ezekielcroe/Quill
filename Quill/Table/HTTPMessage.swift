import Foundation

/// As much of an HTTP request as the table server needs.
struct HTTPRequest: Equatable {
    let method: String
    /// The path split at its slashes, without the query.
    let path: [String]

    enum ParseResult: Equatable {
        case request(HTTPRequest)
        case incomplete
        case malformed
    }

    static let maxSize = 16_384

    static func parse(_ data: Data) -> ParseResult {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count < maxSize ? .incomplete : .malformed
        }
        let head = String(decoding: data[..<end.lowerBound], as: UTF8.self)
        let line = head.prefix { !$0.isNewline }.split(separator: " ")
        guard line.count == 3, line[1].hasPrefix("/"), line[2].hasPrefix("HTTP/1.") else { return .malformed }
        let path = line[1].prefix { $0 != "?" }.split(separator: "/").map(String.init)
        return .request(HTTPRequest(method: String(line[0]), path: path))
    }
}

struct HTTPResponse {
    var status = 200
    var contentType = "text/html; charset=utf-8"
    var headers: [String: String] = [:]
    var body = Data()

    static func html(_ page: String, status: Int = 200) -> HTTPResponse {
        HTTPResponse(status: status, body: Data(page.utf8))
    }

    /// A page the browser saves instead of opening.
    static func download(_ page: String, name: String) -> HTTPResponse {
        let plain = String(name.map { $0.isASCII && $0 != "\"" && $0 != "\\" ? $0 : "_" })
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? plain
        return HTTPResponse(
            headers: ["Content-Disposition": "attachment; filename=\"\(plain)\"; filename*=UTF-8''\(encoded)"],
            body: Data(page.utf8)
        )
    }

    /// Only the app's own style, script and pictures may load, so text a GM
    /// pastes in can never run as code.
    private static let commonHeaders = [
        "Content-Security-Policy": "default-src 'none'; style-src 'self'; script-src 'self'; img-src 'self' data:; connect-src 'self'",
        "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "no-referrer",
        "Cache-Control": "no-store",
    ]

    private static let reasons = [200: "OK", 400: "Bad Request", 404: "Not Found", 405: "Method Not Allowed"]

    func encoded() -> Data {
        head(adding: ["Content-Length": "\(body.count)", "Connection": "close"]) + body
    }

    /// The start of a response that stays open for live updates.
    static let eventStreamHead = HTTPResponse(contentType: "text/event-stream").head(adding: [:])

    private func head(adding extra: [String: String]) -> Data {
        var fields = Self.commonHeaders
            .merging(headers) { _, new in new }
            .merging(extra) { _, new in new }
        fields["Content-Type"] = contentType
        let lines = fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
        let start = "HTTP/1.1 \(status) \(Self.reasons[status] ?? "Error")"
        return Data(([start] + lines).joined(separator: "\r\n").utf8) + Data("\r\n\r\n".utf8)
    }
}
