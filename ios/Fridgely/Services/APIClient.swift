import Foundation

nonisolated enum APIError: Error, LocalizedError {
    case unauthorized
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .unauthorized: "Your session has expired. Please sign in again."
        case .http(400): "Check the message and inventory. Fridgely can review up to 150 groceries at a time."
        case .http(413): "This photo is too large. Try a closer shot."
        case .http(422): "I couldn't match that to your fridge. Try the exact item name and amount."
        case .http(429): "Please wait a minute before asking again."
        case .http(502), .http(503): "Fridgely couldn't reach the assistant. Nothing changed. Try again later."
        case .http(501): "This feature isn't available yet."
        case .http(let status): "The server returned an error (\(status))."
        }
    }
}

nonisolated struct APIClient: Sendable {
    static let shared = APIClient()
    static let tokenKey = "session_token"
    static let assistantKey = "assistant_session"

    private let baseURL = URL(string: Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String ?? "")!
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    func signIn(identityToken: String) async throws -> String {
        struct Response: Decodable { let token: String }
        let body = try JSONEncoder().encode(["identity_token": identityToken])
        let response: Response = try await send("POST", "auth/apple", body: body, contentType: "application/json")
        return response.token
    }

    func items() async throws -> [ItemDTO] {
        struct Response: Decodable { let items: [ItemDTO] }
        let response: Response = try await send("GET", "v1/items")
        return response.items
    }

    func ask(_ message: String?, photo: Data?, inventory: [AssistantFood]) async throws -> AssistantPlan {
        struct Input: Encodable {
            let today: String
            let message: String?
            let photo: Data?
            let inventory: [AssistantFood]
        }
        guard let session = KeychainStore.get(Self.assistantKey) else { throw APIError.unauthorized }
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), message: message, photo: photo, inventory: inventory)
        return try await send("POST", photo == nil ? "v1/assistant" : "v1/scans",
                              body: JSONEncoder().encode(input), contentType: "application/json", session: session)
    }

    #if DEBUG
    static var recipeFixture: Data? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("-uiTesting") else { return nil }
        return process.environment["TEST_RECIPES"]?.data(using: .utf8)
    }
    #endif

    func recipes(inventory: [AssistantFood]) async throws -> [RecipeSuggestion] {
        struct Input: Encodable {
            let today: String
            let inventory: [AssistantFood]
        }
        struct Response: Decodable { let recipes: [RecipeSuggestion] }
        #if DEBUG
        if let fixture = Self.recipeFixture { return try decoder.decode(Response.self, from: fixture).recipes }
        #endif
        guard let session = KeychainStore.get(Self.assistantKey) else { throw APIError.unauthorized }
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), inventory: inventory)
        let response: Response = try await send("POST", "v1/recipes/optimize",
                                               body: JSONEncoder().encode(input), contentType: "application/json", session: session)
        return response.recipes
    }

    private func send<T: Decodable>(_ method: String, _ path: String, body: Data? = nil, contentType: String? = nil, session: String? = nil) async throws -> T {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.httpBody = body
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let token = session ?? KeychainStore.get(Self.tokenKey) { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw status == 401 ? APIError.unauthorized : APIError.http(status) }
        return try decoder.decode(T.self, from: data.isEmpty ? Data("{}".utf8) : data)
    }
}
