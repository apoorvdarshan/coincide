import Foundation

/// Builds and checks server URLs.
public enum Endpoint {
    public static func trimmed(_ base: String) -> String {
        var s = base.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    public static func host(of base: String) -> String? {
        URL(string: trimmed(base))?.host?.lowercased()
    }

    /// Plain http is accepted only for this Mac and local network names.
    public static func isAllowed(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else { return false }
        if scheme == "https" { return true }
        guard scheme == "http" else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]" || host.hasSuffix(".local")
    }

    /// `base` joined with `path`, unless `base` already ends with it.
    public static func url(base: String, path: String) throws -> URL {
        let b = trimmed(base)
        guard !b.isEmpty else { throw FilterError.notConfigured("enter the server address") }
        let full = b.hasSuffix(path) ? b : b + path
        guard let url = URL(string: full), url.host != nil else {
            throw FilterError.notConfigured("the server address is not a valid URL")
        }
        guard isAllowed(url) else { throw FilterError.insecureURL(b) }
        return url
    }
}

/// The network call, so tests can replace it.
public protocol HTTPClient: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionHTTPClient: HTTPClient {
    public init() {}

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FilterError.badResponse("not an HTTP response")
        }
        return (data, http)
    }
}

extension HTTPClient {
    /// Sends the request and turns a non-2xx answer into an error with the server's message.
    func sendChecked(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await send(request)
        guard (200..<300).contains(response.statusCode) else {
            let text = String(data: data.prefix(600), encoding: .utf8) ?? ""
            throw FilterError.http(status: response.statusCode, message: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return data
    }
}
