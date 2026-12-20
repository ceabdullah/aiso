import Foundation

enum APIError: LocalizedError {
    case signedOut
    case server(status: Int, message: String)
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .signedOut: "This phone is no longer paired with AISO. Ask an administrator for a new pairing link."
        case let .server(status, message): message.isEmpty ? "AISO returned HTTP \(status)." : message
        case let .badResponse(detail): "AISO sent an answer the app couldn't read (\(detail))."
        }
    }
}

/// Talks to one AISO server's mobile API with a paired phone's token.
struct APIClient: Sendable {
    let server: URL
    let token: String

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = AISODate.parse(text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(text)"))
        }
        return decoder
    }()

    func get<T: Decodable>(_ path: String, query: [String: String?] = [:]) async throws -> T {
        try await send("GET", path, query: query, body: Optional<String>.none)
    }

    func post<T: Decodable>(_ path: String) async throws -> T {
        try await send("POST", path, body: Optional<String>.none)
    }

    /// A change with no answer body (HTTP 204).
    func post(_ path: String, body: (some Encodable)? = Optional<String>.none) async throws {
        _ = try await raw("POST", path, query: [:], body: body)
    }

    private func send<T: Decodable>(_ method: String, _ path: String, query: [String: String?] = [:], body: (some Encodable)?) async throws -> T {
        let data = try await raw(method, path, query: query, body: body)
        do {
            return try Self.decoder.decode(T.self, from: data)
        } catch let DecodingError.keyNotFound(key, _) {
            throw APIError.badResponse("missing \(key.stringValue)")
        } catch let DecodingError.typeMismatch(_, context) {
            throw APIError.badResponse(context.codingPath.map(\.stringValue).joined(separator: "."))
        } catch {
            throw APIError.badResponse(error.localizedDescription)
        }
    }

    private func raw(_ method: String, _ path: String, query: [String: String?], body: (some Encodable)?) async throws -> Data {
        var components = URLComponents(url: server.appending(path: "api/mobile/v1" + path), resolvingAgainstBaseURL: false)!
        let items = query.compactMap { key, value in value.flatMap { $0.isEmpty ? nil : URLQueryItem(name: key, value: $0) } }
        components.queryItems = items.isEmpty ? nil : items
        var request = URLRequest(url: components.url!, timeoutInterval: 60)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse("no HTTP response") }
        switch http.statusCode {
        case 200 ..< 300:
            return data
        case 401:
            throw APIError.signedOut
        case 403:
            throw APIError.server(status: 403, message: Self.problem(data) ?? "This phone's role can't do that. Ask an administrator for an Analyst pairing.")
        default:
            throw APIError.server(status: http.statusCode, message: Self.problem(data) ?? "")
        }
    }

    /// The `detail` of an ASP.NET problem response, or a short plain-text body (such as the tunnel's own refusal).
    private static func problem(_ data: Data) -> String? {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return json["detail"] as? String ?? json["title"] as? String
        }
        let text = String(decoding: data.prefix(300), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || text.hasPrefix("<") ? nil : text
    }
}

/// .NET writes UTC times as ISO 8601 with up to seven fraction digits, sometimes without the trailing Z.
enum AISODate {
    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain = ISO8601DateFormatter()

    static func parse(_ text: String) -> Date? {
        var value = text
        if !value.hasSuffix("Z"), value.range(of: #"[+-]\d\d:\d\d$"#, options: .regularExpression) == nil { value += "Z" }
        // ISO8601DateFormatter takes at most three fraction digits.
        if let dot = value.firstIndex(of: "."), let end = value[dot...].firstIndex(where: { !$0.isNumber && $0 != "." }) {
            let digits = value[value.index(after: dot) ..< end]
            if digits.count > 3 { value.replaceSubrange(value.index(after: dot) ..< end, with: digits.prefix(3)) }
        }
        return withFraction.date(from: value) ?? plain.date(from: value)
    }
}
