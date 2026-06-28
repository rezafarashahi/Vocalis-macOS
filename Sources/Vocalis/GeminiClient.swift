import Foundation

/// Talks to the Gemini `generateContent` REST endpoint. Sends the recorded
/// audio inline (base64) together with a text instruction and returns the
/// cleaned transcript. Maps HTTP/network failures to clear `AppError`s.
struct GeminiClient {
    /// 20 MB total request limit for inline data per the Gemini docs. We keep
    /// a margin for the base64 expansion and JSON overhead.
    private static let maxAudioBytes = 14 * 1024 * 1024

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Sends audio + instruction to Gemini and returns the trimmed text.
    /// - Parameters:
    ///   - audioURL: WAV file to transcribe.
    ///   - instruction: The mode-specific prompt.
    ///   - model: Gemini model id (e.g. `gemini-2.5-flash`).
    ///   - apiKey: User's Gemini API key.
    func transcribe(audioURL: URL, instruction: String, model: String, thinkingEnabled: Bool, apiKey: String) async throws -> String {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw AppError.missingAPIKey }

        let audioData: Data
        do {
            audioData = try Data(contentsOf: audioURL)
        } catch {
            throw AppError.uploadFailed("Couldn't read the recording file.")
        }
        guard !audioData.isEmpty else { throw AppError.recordingFailed("Recording was empty.") }
        guard audioData.count <= Self.maxAudioBytes else { throw AppError.fileTooLarge }

        let request = try makeRequest(
            audioData: audioData,
            instruction: instruction,
            model: model,
            thinkingEnabled: thinkingEnabled,
            apiKey: trimmedKey
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let urlError as URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                throw AppError.noInternet
            case .timedOut:
                throw AppError.uploadFailed("The request timed out.")
            default:
                throw AppError.uploadFailed(urlError.localizedDescription)
            }
        } catch {
            throw AppError.uploadFailed(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AppError.uploadFailed("Unexpected response from Gemini.")
        }

        try Self.validate(statusCode: http.statusCode, body: data)

        return try Self.parseText(from: data)
    }

    /// A lightweight call used by the "Test API key" button. Returns nil on
    /// success or an error message string on failure.
    func validateAPIKey(_ apiKey: String, model: String) async -> String? {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { return AppError.missingAPIKey.errorDescription }

        guard let url = endpoint(for: model) else { return "Invalid model name." }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 20

        let body: [String: Any] = [
            "contents": [["role": "user", "parts": [["text": "ping"]]]]
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return "Unexpected response from Gemini."
            }
            do {
                try Self.validate(statusCode: http.statusCode, body: data)
                return nil
            } catch let appError as AppError {
                return appError.errorDescription
            }
        } catch let urlError as URLError where urlError.code == .notConnectedToInternet {
            return AppError.noInternet.errorDescription
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: - Request building

    private func endpoint(for model: String) -> URL? {
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeModel = cleanModel.isEmpty ? "gemini-2.5-flash" : cleanModel
        return URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(safeModel):generateContent")
    }

    private func makeRequest(audioData: Data, instruction: String, model: String, thinkingEnabled: Bool, apiKey: String) throws -> URLRequest {
        guard let url = endpoint(for: model) else {
            throw AppError.modelError("Invalid model name.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Header avoids putting the key in the URL (and in any URL logs).
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 120

        let isThinkingSupportedModel = model.contains("2.0") || model.contains("2.5") || model.contains("3.")
        var generationConfig: [String: Any] = [
            "temperature": 0.2
        ]

        if isThinkingSupportedModel {
            generationConfig["thinkingConfig"] = [
                "thinkingBudget": thinkingEnabled ? -1 : 0
            ]
        }

        let body: [String: Any] = [
            "contents": [[
                "role": "user",
                "parts": [
                    ["text": instruction],
                    ["inline_data": [
                        "mime_type": "audio/wav",
                        "data": audioData.base64EncodedString()
                    ]]
                ]
            ]],
            "generationConfig": generationConfig
        ]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        } catch {
            throw AppError.uploadFailed("Couldn't build the request.")
        }
        return request
    }

    // MARK: - Response handling

    private static func validate(statusCode: Int, body: Data) throws {
        if (200..<300).contains(statusCode) { return }

        let message = extractErrorMessage(from: body)
        switch statusCode {
        case 400:
            // 400 is returned for both malformed requests and bad API keys.
            if let message, message.localizedCaseInsensitiveContains("api key") {
                throw AppError.invalidAPIKey
            }
            throw AppError.modelError(message ?? "Bad request (400).")
        case 401, 403:
            throw AppError.invalidAPIKey
        case 429:
            if let message, message.localizedCaseInsensitiveContains("quota") {
                throw AppError.quotaExceeded
            }
            throw AppError.rateLimited
        case 500...599:
            throw AppError.modelError("Gemini is temporarily unavailable (\(statusCode)).")
        default:
            throw AppError.modelError(message ?? "Request failed (\(statusCode)).")
        }
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any],
              let message = error["message"] as? String else {
            return nil
        }
        return message
    }

    private static func parseText(from data: Data) throws -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppError.emptyResponse
        }

        // Surface a prompt/safety block as a clear error.
        if let feedback = json["promptFeedback"] as? [String: Any],
           let blockReason = feedback["blockReason"] as? String {
            throw AppError.modelError("Blocked by safety filter: \(blockReason).")
        }

        guard let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first else {
            throw AppError.emptyResponse
        }

        guard let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw AppError.emptyResponse
        }

        let text = parts
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { throw AppError.emptyResponse }
        return text
    }
}
