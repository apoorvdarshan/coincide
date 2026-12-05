import Foundation

/// Where the API key comes from, so tests need no Keychain.
public protocol KeyProviding: Sendable {
    func apiKey(account: String) -> String?
}

public struct StaticKey: KeyProviding {
    let key: String?
    public init(_ key: String?) { self.key = key }
    public func apiKey(account: String) -> String? { key }
}

/// Any server that speaks the OpenAI chat completions API: OpenAI, OpenRouter, Ollama, LM Studio and others.
public struct OpenAICompatibleClassifier: SpamClassifier {
    let http: any HTTPClient
    let keys: any KeyProviding

    public init(http: any HTTPClient = URLSessionHTTPClient(), keys: any KeyProviding) {
        self.http = http
        self.keys = keys
    }

    public func classify(_ email: EmailMessage, settings: Settings) async throws -> Verdict {
        let model = settings.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { throw FilterError.notConfigured("choose a model") }
        var request = URLRequest(url: try Endpoint.url(base: settings.baseURL, path: "/chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key = keys.apiKey(account: settings.keyAccount), !key.isEmpty {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "model": model,
            "stream": false,
            "messages": [
                ["role": "system", "content": Prompt.instructions(for: settings, wantJSON: true)],
                ["role": "user", "content": Prompt.emailText(email, bodyLimit: Prompt.bodyLimit(for: settings))],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await http.sendChecked(request)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw FilterError.badResponse("the server's reply had no message text")
        }
        return try VerdictParser.parse(content)
    }
}

/// Anthropic's Messages API.
public struct AnthropicClassifier: SpamClassifier {
    public static let defaultBaseURL = "https://api.anthropic.com"
    let http: any HTTPClient
    let keys: any KeyProviding

    public init(http: any HTTPClient = URLSessionHTTPClient(), keys: any KeyProviding) {
        self.http = http
        self.keys = keys
    }

    static func base(_ settings: Settings) -> String {
        Endpoint.trimmed(settings.baseURL).isEmpty ? defaultBaseURL : settings.baseURL
    }

    public func classify(_ email: EmailMessage, settings: Settings) async throws -> Verdict {
        let model = settings.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { throw FilterError.notConfigured("choose a model") }
        guard let key = keys.apiKey(account: settings.keyAccount), !key.isEmpty else {
            throw FilterError.notConfigured("add your Anthropic API key")
        }
        var request = URLRequest(url: try Endpoint.url(base: Self.base(settings), path: "/v1/messages"))
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        let body: [String: Any] = [
            "model": model,
            "max_tokens": 300,
            "system": Prompt.instructions(for: settings, wantJSON: true),
            "messages": [["role": "user", "content": Prompt.emailText(email, bodyLimit: Prompt.bodyLimit(for: settings))]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await http.sendChecked(request)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = object["content"] as? [[String: Any]],
              let text = blocks.compactMap({ $0["text"] as? String }).first else {
            throw FilterError.badResponse("the server's reply had no text")
        }
        return try VerdictParser.parse(text)
    }
}

/// Asks a server which models it offers. Sends no email.
public struct ModelLister: Sendable {
    let http: any HTTPClient
    let keys: any KeyProviding

    public init(http: any HTTPClient = URLSessionHTTPClient(), keys: any KeyProviding) {
        self.http = http
        self.keys = keys
    }

    public func models(for settings: Settings) async throws -> [String] {
        var request: URLRequest
        let key = keys.apiKey(account: settings.keyAccount) ?? ""
        switch settings.provider {
        case .appleIntelligence, .cli:
            return []
        case .anthropic:
            request = URLRequest(url: try Endpoint.url(base: AnthropicClassifier.base(settings), path: "/v1/models"))
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .openAICompatible:
            request = URLRequest(url: try Endpoint.url(base: settings.baseURL, path: "/models"))
            if !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        }
        request.timeoutInterval = 20
        let data = try await http.sendChecked(request)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = object["data"] as? [[String: Any]] else {
            throw FilterError.badResponse("the server did not return a model list")
        }
        return list.compactMap { $0["id"] as? String }
            .map { $0.hasPrefix("models/") ? String($0.dropFirst(7)) : $0 }
            .sorted()
    }
}
