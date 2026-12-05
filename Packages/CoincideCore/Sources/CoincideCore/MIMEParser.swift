import Foundation

/// A small reader for raw email: enough to get the headers and readable text for a classifier.
public enum MIMEParser {
    public struct Parsed: Sendable, Equatable {
        /// Lowercased header names. A repeated header keeps its first value.
        public var headers: [String: String]
        public var text: String
    }

    public static func parse(_ data: Data) -> Parsed {
        // Latin-1 maps every byte to one character, so bytes survive until each part is decoded.
        let raw = String(data: data, encoding: .isoLatin1) ?? ""
        let (headers, body) = splitHeaders(raw)
        let text = extractText(headers: headers, body: body, depth: 0)
        var decoded: [String: String] = [:]
        for (name, value) in headers { decoded[name] = decodeEncodedWords(value) }
        return Parsed(headers: decoded, text: collapse(text))
    }

    /// Builds an EmailMessage from raw source, as used by the Test tab.
    public static func message(fromRaw data: Data) -> EmailMessage {
        let parsed = parse(data)
        return EmailMessage(
            from: parsed.headers["from"] ?? "",
            to: (parsed.headers["to"] ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) },
            subject: parsed.headers["subject"] ?? "",
            headers: parsed.headers,
            body: parsed.text
        )
    }

    // MARK: Headers

    static func splitHeaders(_ raw: String) -> ([String: String], String) {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let head: Substring
        let body: String
        if let gap = normalized.range(of: "\n\n") {
            head = normalized[..<gap.lowerBound]
            body = String(normalized[gap.upperBound...])
        } else {
            head = Substring(normalized)
            body = ""
        }
        var headers: [String: String] = [:]
        var name: String?
        var value = ""
        func flush() {
            if let name, headers[name] == nil { headers[name] = value.trimmingCharacters(in: .whitespaces) }
        }
        for line in head.split(separator: "\n", omittingEmptySubsequences: false) {
            if let first = line.first, first == " " || first == "\t" {
                value += " " + line.trimmingCharacters(in: .whitespaces)
            } else if let colon = line.firstIndex(of: ":") {
                flush()
                name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                value = String(line[line.index(after: colon)...])
            }
        }
        flush()
        return (headers, body)
    }

    /// `text/html; charset="utf-8"; boundary=abc` becomes ("text/html", ["charset": "utf-8", "boundary": "abc"]).
    static func parseParameters(_ value: String) -> (String, [String: String]) {
        let pieces = value.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        var params: [String: String] = [:]
        for piece in pieces.dropFirst() {
            guard let eq = piece.firstIndex(of: "=") else { continue }
            let key = piece[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let val = piece[piece.index(after: eq)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'"))
            params[key] = val
        }
        return ((pieces.first ?? "text/plain").lowercased(), params)
    }

    // MARK: Body

    static func extractText(headers: [String: String], body: String, depth: Int) -> String {
        let (type, params) = parseParameters(headers["content-type"] ?? "text/plain")
        if type.hasPrefix("multipart/"), let boundary = params["boundary"], depth < 6 {
            let parts = body.components(separatedBy: "--" + boundary).dropFirst()
            var plain: [String] = []
            var html: [String] = []
            for part in parts {
                if part.hasPrefix("--") { break }
                let (partHeaders, partBody) = splitHeaders(String(part.drop { $0 == "\n" || $0 == "\r" }))
                let (partType, _) = parseParameters(partHeaders["content-type"] ?? "text/plain")
                if (partHeaders["content-disposition"] ?? "").lowercased().hasPrefix("attachment") { continue }
                let text = extractText(headers: partHeaders, body: partBody, depth: depth + 1)
                guard !text.isEmpty else { continue }
                if partType == "text/html" { html.append(text) } else { plain.append(text) }
            }
            // In multipart/alternative the parts say the same thing, so the plain one is enough.
            if type == "multipart/alternative" { return plain.first ?? html.first ?? "" }
            return (plain + html).joined(separator: "\n")
        }
        guard type.hasPrefix("text/") else { return "" }
        let bytes = decodeTransfer(body, encoding: headers["content-transfer-encoding"] ?? "")
        let text = decodeCharset(bytes, name: params["charset"])
        return type == "text/html" ? stripHTML(text) : text
    }

    static func decodeTransfer(_ body: String, encoding: String) -> Data {
        switch encoding.trimmingCharacters(in: .whitespaces).lowercased() {
        case "base64":
            return Data(base64Encoded: body, options: .ignoreUnknownCharacters) ?? Data()
        case "quoted-printable":
            return decodeQuotedPrintable(body, underscoreIsSpace: false)
        default:
            return body.data(using: .isoLatin1) ?? Data()
        }
    }

    static func decodeQuotedPrintable(_ text: String, underscoreIsSpace: Bool) -> Data {
        var out = Data()
        let bytes = Array(text.utf8)
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == UInt8(ascii: "=") {
                if i + 1 < bytes.count, bytes[i + 1] == UInt8(ascii: "\n") { i += 2; continue }
                if i + 2 < bytes.count, bytes[i + 1] == UInt8(ascii: "\r"), bytes[i + 2] == UInt8(ascii: "\n") { i += 3; continue }
                if i + 2 < bytes.count, let hex = UInt8(String(decoding: bytes[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
                    out.append(hex)
                    i += 3
                    continue
                }
            }
            out.append(underscoreIsSpace && b == UInt8(ascii: "_") ? UInt8(ascii: " ") : b)
            i += 1
        }
        return out
    }

    static func decodeCharset(_ data: Data, name: String?) -> String {
        if let name, !name.isEmpty {
            let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let s = String(data: data, encoding: encoding) { return s }
            }
        }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    /// Decodes `=?utf-8?B?...?=` and `=?utf-8?Q?...?=` in header values.
    static func decodeEncodedWords(_ value: String) -> String {
        guard value.contains("=?") else { return value }
        var result = ""
        var rest = Substring(value)
        while let start = rest.range(of: "=?") {
            let before = rest[..<start.lowerBound]
            let fields = rest[start.upperBound...].split(separator: "?", maxSplits: 3, omittingEmptySubsequences: false)
            guard fields.count == 4, fields[3].hasPrefix("=") else { break }
            // Whitespace between two encoded words is not part of the text.
            if !before.allSatisfy(\.isWhitespace) || result.isEmpty { result += before }
            let payload = String(fields[2])
            let bytes: Data
            switch fields[1].lowercased() {
            case "b": bytes = Data(base64Encoded: payload, options: .ignoreUnknownCharacters) ?? Data()
            case "q": bytes = decodeQuotedPrintable(payload, underscoreIsSpace: true)
            default: bytes = Data(payload.utf8)
            }
            result += decodeCharset(bytes, name: String(fields[0]))
            rest = fields[3].dropFirst()
        }
        return result + rest
    }

    // MARK: HTML

    static func replacing(_ text: String, _ pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }

    /// Turns HTML into readable text. A link keeps the host it leads to, so a model can see where "Sign in" goes.
    static func stripHTML(_ html: String) -> String {
        var s = replacing(html, "<(script|style|head)[^>]*>.*?</\\1>", with: " ")
        s = replacing(s, "<!--.*?-->", with: " ")
        s = replacing(s, "<a\\s[^>]*?href\\s*=\\s*[\"']?https?://([^/\"'\\s>?#]+)[^>]*>(.*?)</a>", with: "$2 [link: $1] ")
        s = replacing(s, "<(br|/p|/div|/tr|/h[1-6]|/li)[^>]*>", with: "\n")
        s = replacing(s, "<[^>]+>", with: " ")
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&zwnj;": "", "&#8203;": ""]
        for (entity, plain) in entities { s = s.replacingOccurrences(of: entity, with: plain) }
        return s
    }

    static func collapse(_ text: String) -> String {
        var s = replacing(text, "[ \\t\\u00A0\\u200B\\u200C\\u034F]+", with: " ")
        s = replacing(s, " ?\\n[ \\n]*", with: "\n")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
