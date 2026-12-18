import Foundation

enum LLMError: Error {
    case noAPIKey
    case invalidResponse
    case requestFailed(Error)
    case blocked
}

extension LLMError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .noAPIKey:
            return L10n.t("CHATBOT_ERROR_UNAVAILABLE")
        case .invalidResponse:
            return L10n.t("CHATBOT_ERROR_INVALID")
        case .requestFailed(let error):
            return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        case .blocked:
            return L10n.t("CHATBOT_ERROR_BLOCKED")
        }
    }
}

struct ChatBackendResponse: Decodable {
    let reply: String
}

actor LLMService {

    func sendMessage(history: [MessageDTO], newMessage: String, imageData: Data? = nil) async throws -> String {
        // Encode base64 image if present
        let base64Image = imageData?.base64EncodedString()
        
        guard let payloadDict = Self.requestBody(
            history: history,
            newMessage: newMessage,
            base64Image: base64Image,
            language: AppLanguage.queryValue(for: AppLanguage.current)
        ) else {
            throw LLMError.invalidResponse
        }

        do {
            let response: ChatBackendResponse = try await NetworkManager.shared.request(
                endpoint: "/chat",
                method: .POST,
                body: payloadDict
            )
            return response.reply
        } catch {
            throw LLMError.requestFailed(error)
        }
    }

    /// Corps de `POST /chat`. `language` (fr, en, es, de) est la langue de l'app,
    /// pas celle de l'appareil : le serveur répond dans cette langue.
    static func requestBody(history: [MessageDTO], newMessage: String, base64Image: String?, language: String) -> [String: Any]? {
        struct ChatRequestPayload: Encodable {
            let history: [ChatMessagePayload]
            let newMessage: String
            let imageData: String?
            let language: String
        }

        struct ChatMessagePayload: Encodable {
            let content: String
            let isUser: Bool
        }

        let historyPayload = history.map { ChatMessagePayload(content: $0.content, isUser: $0.isUser) }
        let payload = ChatRequestPayload(history: historyPayload, newMessage: newMessage, imageData: base64Image, language: language)
        guard let data = try? JSONEncoder().encode(payload) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
