import Foundation

nonisolated enum APIError: Error, LocalizedError {
    case unauthorized
    case permissionRequired
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .permissionRequired: "Allow AI processing before using the assistant."
        case .http(403): "This request was blocked. Check the content or sign in again."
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
    static let householdKey = "household_session"

    static let baseURL = URL(string: Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String ?? "")!
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    enum Scope: String, Encodable, Sendable { case assistant, household, delete }

    func signIn(identityToken: String, scope: Scope = .assistant, terms: Int? = nil) async throws -> String {
        struct Input: Encodable {
            let identity_token: String
            let scope: Scope
            let terms: Int?
        }
        struct Response: Decodable { let token: String }
        let body = try JSONEncoder().encode(Input(identity_token: identityToken, scope: scope, terms: terms))
        let response: Response = try await send("POST", "auth/apple", body: body, contentType: "application/json")
        return response.token
    }

    private struct Receipt: Decodable { let ok: Bool }

    func deleteAccount(identityToken: String) async throws {
        let session = try await signIn(identityToken: identityToken, scope: .delete)
        let response: Receipt = try await send("DELETE", "v1/me", session: session)
        guard response.ok else { throw APIError.http(500) }
    }

    func report(kind: String, content: String) async throws {
        guard let token = KeychainStore.get(Self.assistantKey) else { throw APIError.unauthorized }
        let body = try JSONEncoder().encode(["kind": kind, "content": content])
        let response: Receipt = try await send("POST", "v1/reports", body: body, contentType: "application/json", session: token)
        guard response.ok else { throw APIError.http(500) }
    }

    func household() async throws -> HouseholdState {
        guard let token = KeychainStore.get(Self.householdKey) else { throw APIError.unauthorized }
        return try await send("GET", "v1/household", session: token)
    }

    func share(_ change: HouseholdChange) async throws -> String? {
        struct Response: Decodable { let code: String? }
        guard let token = KeychainStore.get(Self.householdKey) else { throw APIError.unauthorized }
        let response: Response = try await send("POST", "v1/household", body: JSONEncoder().encode(change),
                                                contentType: "application/json", session: token)
        return response.code
    }

    func items() async throws -> [ItemDTO] {
        struct Response: Decodable { let items: [ItemDTO] }
        let response: Response = try await send("GET", "v1/items")
        return response.items
    }

    func ask(_ message: String?, photo: Data?, inventory: [AssistantFood], consent: AIConsent) async throws -> AssistantPlan {
        struct Input: Encodable {
            let today: String
            let message: String?
            let photo: Data?
            let inventory: [AssistantFood]
            let includeActivity = true
            let includeBounds: Bool?
        }
        #if DEBUG
        if photo != nil, let fixture = Self.scanFixture { return try decoder.decode(AssistantPlan.self, from: fixture) }
        #endif
        guard let session = KeychainStore.get(Self.assistantKey) else { throw APIError.unauthorized }
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), message: message, photo: photo,
                          inventory: inventory, includeBounds: photo == nil ? nil : true)
        return try await send("POST", photo == nil ? "v1/assistant" : "v1/scans",
                              body: JSONEncoder().encode(input), contentType: "application/json", session: session)
    }

    #if DEBUG
    static var scanFixture: Data? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("-uiTesting") else { return nil }
        return process.environment["TEST_SCAN"]?.data(using: .utf8)
    }

    static var recipeFixture: Data? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("-uiTesting") else { return nil }
        return process.environment["TEST_RECIPES"]?.data(using: .utf8)
    }

    static var plateFixture: Data? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("-uiTesting") else { return nil }
        return process.environment["TEST_PLATE"]?.data(using: .utf8)
    }
    #endif

    func estimatePlate(photo: Data, inventory: [AssistantFood], consent: AIConsent) async throws -> PlateEstimate? {
        struct Input: Encodable {
            let today: String
            let inventory: [AssistantFood]
            let photo: Data
            let purpose = "plate"
        }
        struct Response: Decodable { let plate: PlateEstimate? }
        #if DEBUG
        if let fixture = Self.plateFixture { return try decoder.decode(Response.self, from: fixture).plate }
        #endif
        guard let session = KeychainStore.get(Self.assistantKey) else { throw APIError.unauthorized }
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), inventory: inventory, photo: photo)
        let response: Response = try await send("POST", "v1/scans", body: JSONEncoder().encode(input),
                                                contentType: "application/json", session: session)
        return response.plate
    }

    func recipes(inventory: [AssistantFood], kitchen: RecipeBrief, consent: AIConsent) async throws -> [RecipeSuggestion] {
        struct Input: Encodable {
            let today: String
            let inventory: [AssistantFood]
            let kitchen: RecipeBrief
            let includeNutrition = true
        }
        struct Response: Decodable { let recipes: [RecipeSuggestion] }
        #if DEBUG
        if let fixture = Self.recipeFixture { return try decoder.decode(Response.self, from: fixture).recipes }
        #endif
        guard let session = KeychainStore.get(Self.assistantKey) else { throw APIError.unauthorized }
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), inventory: inventory, kitchen: kitchen)
        let response: Response = try await send("POST", "v1/recipes/optimize",
                                               body: JSONEncoder().encode(input), contentType: "application/json", session: session)
        guard response.recipes.allSatisfy({ $0.servings != nil && $0.equipment != nil && $0.pantry != nil }) else {
            throw APIError.http(422)
        }
        return response.recipes
    }

    private func send<T: Decodable>(_ method: String, _ path: String, body: Data? = nil, contentType: String? = nil, session: String? = nil) async throws -> T {
        var request = URLRequest(url: Self.baseURL.appending(path: path))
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
