import Foundation

/// Which API shape a provider speaks.
public enum ProviderKind: String, Codable, CaseIterable, Sendable {
    /// xAI Grok: Responses API (`POST /v1/responses`) and `POST /v1/stt`.
    case xai
    /// Anything that speaks OpenAI's Chat Completions and
    /// `/audio/transcriptions`: OpenAI, Groq, Ollama, LM Studio, …
    case openAICompatible

    public var label: String {
        switch self {
        case .xai: return "xAI Grok"
        case .openAICompatible: return "OpenAI-compatible (OpenAI, Groq, Ollama…)"
        }
    }

    public var defaultBaseURL: String {
        switch self {
        case .xai: return "https://api.grok.com/v1"
        case .openAICompatible: return "https://api.groq.com/openai/v1"
        }
    }

    public var defaultModel: String {
        switch self {
        case .xai: return "grok-4.3"
        case .openAICompatible: return "llama-3.3-70b-versatile"
        }
    }

    public var defaultTranscriptionModel: String {
        switch self {
        case .xai: return "grok-voice-transcribe-2.0"
        case .openAICompatible: return "whisper-large-v3"
        }
    }
}

public struct ProviderConfig: Sendable, Equatable {
    public var kind: ProviderKind
    public var baseURL: String
    public var model: String
    public var transcriptionModel: String
    public var apiKey: String
    public var timeout: TimeInterval

    public init(kind: ProviderKind, baseURL: String? = nil, model: String? = nil,
                transcriptionModel: String? = nil, apiKey: String, timeout: TimeInterval = 20) {
        self.kind = kind
        self.baseURL = (baseURL?.isEmpty == false ? baseURL! : kind.defaultBaseURL)
        self.model = (model?.isEmpty == false ? model! : kind.defaultModel)
        self.transcriptionModel = (transcriptionModel?.isEmpty == false ? transcriptionModel! : kind.defaultTranscriptionModel)
        self.apiKey = apiKey
        self.timeout = timeout
    }
}

public enum AIError: LocalizedError, Equatable {
    case missingKey
    case http(Int, String)
    case badResponse
    case badURL

    public var errorDescription: String? {
        switch self {
        case .missingKey: return "Add an API key in Vaani Settings → AI."
        case .http(let code, let msg):
            switch code {
            case 401: return "The API key was rejected (401)\(msg.isEmpty ? "" : ": \(msg)"). Check you copied the whole key into Vaani Settings → AI."
            case 403:
                // The key is recognised but not allowed to do this. With xAI that is
                // most often a team with no credits, or a key limited to other models.
                return "The provider refused the request (403)\(msg.isEmpty ? "" : ": \(msg)"). The key works, but the account may have no credits yet or no access to this model."
            case 429: return "The AI provider is rate-limiting or out of credit (429)."
            default: return "The AI provider returned \(code)\(msg.isEmpty ? "" : ": \(msg)")"
            }
        case .badResponse: return "The AI provider sent a reply Vaani couldn't read."
        case .badURL: return "The API base URL in Vaani Settings isn't valid."
        }
    }
}

/// Talks to the provider. Only this type makes network requests, and only
/// when the user has chosen an AI style or cloud transcription.
public struct AIClient: Sendable {
    public let config: ProviderConfig
    let session: URLSession

    public init(config: ProviderConfig, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    // MARK: text

    public func complete(system: String, user: String) async throws -> String {
        guard !config.apiKey.isEmpty else { throw AIError.missingKey }
        let body: [String: Any]
        let path: String
        switch config.kind {
        case .xai:
            path = "/responses"
            body = ["model": config.model, "store": false,
                    "input": [["role": "system", "content": system], ["role": "user", "content": user]]]
        case .openAICompatible:
            path = "/chat/completions"
            body = ["model": config.model, "temperature": 0.3,
                    "messages": [["role": "system", "content": system], ["role": "user", "content": user]]]
        }
        var req = try request(path)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(req)
        guard let text = Self.extractText(from: data, kind: config.kind) else { throw AIError.badResponse }
        return text
    }

    /// Pulls the reply text out of either API's JSON.
    public static func extractText(from data: Data, kind: ProviderKind) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let direct = json["output_text"] as? String { return direct }
        if let output = json["output"] as? [[String: Any]] {
            // Responses API: output[] of items; message items hold content[] parts.
            let parts = output.filter { ($0["type"] as? String ?? "message") == "message" }
                .flatMap { $0["content"] as? [[String: Any]] ?? [] }
                .filter { ["output_text", "text"].contains($0["type"] as? String ?? "output_text") }
                .compactMap { $0["text"] as? String }
            if !parts.isEmpty { return parts.joined() }
        }
        if let choices = json["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any], let content = msg["content"] as? String {
            return content
        }
        return nil
    }

    // MARK: speech

    public func transcribe(wav: Data, language: String?) async throws -> String {
        guard !config.apiKey.isEmpty else { throw AIError.missingKey }
        let path = config.kind == .xai ? "/stt" : "/audio/transcriptions"
        var fields: [(String, String)] = [("model", config.transcriptionModel)]
        if let language, !language.isEmpty { fields.append(("language", language)) }
        if config.kind == .openAICompatible { fields.append(("response_format", "json")) }
        let (body, boundary) = Self.multipart(fields: fields, fileField: "file", fileName: "speech.wav",
                                              mime: "audio/wav", file: wav)
        var req = try request(path)
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let data = try await send(req)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = json["text"] as? String else { throw AIError.badResponse }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// multipart/form-data with the file as the last part (xAI requires that).
    public static func multipart(fields: [(String, String)], fileField: String, fileName: String,
                                 mime: String, file: Data, boundary: String = "vaani-\(UUID().uuidString)") -> (Data, String) {
        var d = Data()
        func add(_ s: String) { d.append(s.data(using: .utf8)!) }
        for (k, v) in fields {
            add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n")
        }
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(fileField)\"; filename=\"\(fileName)\"\r\nContent-Type: \(mime)\r\n\r\n")
        d.append(file)
        add("\r\n--\(boundary)--\r\n")
        return (d, boundary)
    }

    // MARK: plumbing

    private func request(_ path: String) throws -> URLRequest {
        let base = config.baseURL.hasSuffix("/") ? String(config.baseURL.dropLast()) : config.baseURL
        guard let url = URL(string: base + path), url.scheme == "https" || url.host == "localhost" || url.host == "127.0.0.1" else {
            throw AIError.badURL
        }
        var r = URLRequest(url: url, timeoutInterval: config.timeout)
        r.httpMethod = "POST"
        r.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        return r
    }

    private func send(_ req: URLRequest) async throws -> Data {
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            var msg = ""
            if let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let e = j["error"] as? [String: Any], let m = e["message"] as? String { msg = m }
                else if let e = j["error"] as? String { msg = e }
            }
            throw AIError.http(code, String(msg.prefix(200)))
        }
        return data
    }
}
