import Foundation

nonisolated enum APIError: Error, LocalizedError {
    case unauthorized
    case permissionRequired
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .permissionRequired: "Allow AI processing before using the assistant."
        case .http(403): "This request was blocked. Check the content or sign in again."
        #if IPHONE_PREVIEW
        case .unauthorized: "Reconnect Wherearound AI from the paired Mac."
        case .http(404): "Tester access isn't configured on the server."
        #else
        case .unauthorized: "Your session has expired. Please sign in again."
        #endif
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

    static var hasAssistantSession: Bool {
        #if IPHONE_PREVIEW
        if liveScanCheck { return KeychainStore.get(pairingKey) != nil }
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return false }
        return KeychainStore.get(assistantKey) != nil || KeychainStore.get(pairingKey) != nil
        #else
        return !ProcessInfo.processInfo.arguments.contains("-uiTesting") && KeychainStore.get(assistantKey) != nil
        #endif
    }

    static let baseURL = URL(string: Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String ?? "")!
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    enum Scope: String, Encodable, Sendable { case assistant, household, delete, inventory }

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

    #if IPHONE_PREVIEW
    static let pairingKey = "tester_pairing"
    static let liveScanCheck = ["-uiTesting", "-screenCheck", "-liveScanCheck"].allSatisfy {
        ProcessInfo.processInfo.arguments.contains($0)
    }

    // The paired Mac can provision the preview without embedding credentials in the IPA.
    static func importTesterPairing() {
        struct Pairing: Decodable { let code: String; let token: String }
        let folder = FileManager.default.temporaryDirectory
        let file = folder.appendingPathComponent("fridgely-pairing.json")
        guard let data = try? Data(contentsOf: file) else { return }
        defer { try? FileManager.default.removeItem(at: file) }
        guard let pairing = try? JSONDecoder().decode(Pairing.self, from: data),
              pairing.code.count == 64, !pairing.token.isEmpty,
              (try? savePairing(code: pairing.code, token: pairing.token)) != nil else { return }
        try? Data("paired".utf8).write(to: folder.appendingPathComponent("fridgely-paired.txt"))
    }

    private func previewSession(code: String) async throws -> String {
        struct Response: Decodable { let token: String }
        let response: Response = try await send("POST", "auth/preview", body: JSONEncoder().encode(["code": code]),
                                                contentType: "application/json")
        return response.token
    }

    private static func savePairing(code: String, token: String) throws {
        KeychainStore.set(code, for: Self.pairingKey)
        KeychainStore.set(token, for: Self.assistantKey)
        guard KeychainStore.get(Self.pairingKey) == code, KeychainStore.get(Self.assistantKey) == token
        else { throw APIError.unauthorized }
    }
    #endif

    private func assistantPost<T: Decodable>(_ path: String, body: Data) async throws -> T {
        do {
            // A missing short-lived session and an expired one take the same renewal path.
            #if IPHONE_PREVIEW
            let cached = Self.liveScanCheck ? nil : KeychainStore.get(Self.assistantKey)
            #else
            let cached = KeychainStore.get(Self.assistantKey)
            #endif
            guard let session = cached else { throw APIError.unauthorized }
            return try await send("POST", path, body: body, contentType: "application/json", session: session)
        } catch APIError.unauthorized {
            #if IPHONE_PREVIEW
            guard let code = KeychainStore.get(Self.pairingKey) else { throw APIError.unauthorized }
            let renewed = try await previewSession(code: code)
            try Task.checkCancellation()
            // Serialize the check and save with Profile revocation on the main actor.
            try await MainActor.run {
                guard KeychainStore.get(Self.pairingKey) == code else { throw APIError.unauthorized }
                KeychainStore.set(renewed, for: Self.assistantKey)
            }
            return try await send("POST", path, body: body, contentType: "application/json", session: renewed)
            #else
            throw APIError.unauthorized
            #endif
        }
    }

    private struct Receipt: Decodable { let ok: Bool }

    func deleteAccount(identityToken: String) async throws {
        let session = try await signIn(identityToken: identityToken, scope: .delete)
        let response: Receipt = try await send("DELETE", "v1/me", session: session)
        guard response.ok else { throw APIError.http(500) }
    }

    func report(kind: String, content: String) async throws {
        let body = try JSONEncoder().encode(["kind": kind, "content": content])
        let response: Receipt = try await assistantPost("v1/reports", body: body)
        guard response.ok else { throw APIError.http(500) }
    }

    func household() async throws -> HouseholdState {
        guard let token = KeychainStore.get(Self.householdKey) else { throw APIError.unauthorized }
        return try await send("GET", "v1/household", session: token)
    }

    func share(_ change: HouseholdChange) async throws -> String? {
        struct Response: Decodable { let code: String? }
        guard let token = KeychainStore.get(Self.householdKey) else { throw APIError.unauthorized }
        let response: Response = try await send("POST", "v1/household", body: JSONEncoder().encode(change), contentType: "application/json", session: token)
        return response.code
    }

    struct Page: Decodable, Sendable {
        let owner: String
        let events: [StockLedgerEvent]
        let cursor: Int
        let more: Bool
    }

    func events(after: Int, session: String) async throws -> Page {
        try await send("GET", "v1/events", session: session, query: [URLQueryItem(name: "after", value: String(after))])
    }

    func upload(_ events: [StockLedgerEvent], session: String) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let receipt: Receipt = try await send("POST", "v1/events/batch", body: encoder.encode(["events": events]),
                                              contentType: "application/json", session: session)
        guard receipt.ok else { throw APIError.http(500) }
    }

    func chat(_ input: ChatRequest, consent: AIConsent) async throws -> AssistantPlan {
        #if DEBUG
        if let fixture = Self.chatFixture {
            let plans = try decoder.decode([AssistantPlan].self, from: fixture)
            guard plans.indices.contains(input.history.count) else { throw APIError.http(422) }
            return plans[input.history.count]
        }
        #endif
        return try await assistantPost("v1/assistant", body: JSONEncoder().encode(input))
    }

    func scan(photo: Data, inventory: [AssistantFood], consent: AIConsent, checkFridge: Bool = false) async throws -> AssistantPlan {
        struct Input: Encodable {
            let today: String
            let photo: Data
            let inventory: [AssistantFood]
            let includeActivity = true
            let includeBounds = true
            let includeRipeness = true
            let checkFridge: Bool
        }
        #if DEBUG
        if let fixture = Self.scanFixture { return try decoder.decode(AssistantPlan.self, from: fixture) }
        #endif
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), photo: photo, inventory: inventory, checkFridge: checkFridge)
        return try await assistantPost("v1/scans", body: JSONEncoder().encode(input))
    }

    #if DEBUG
    static var chatFixture: Data? {
        let process = ProcessInfo.processInfo
        guard process.arguments.contains("-uiTesting") else { return nil }
        return process.environment["TEST_CHAT"]?.data(using: .utf8)
    }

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
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), inventory: inventory, photo: photo)
        let response: Response = try await assistantPost("v1/scans", body: JSONEncoder().encode(input))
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
        let input = Input(today: Date.now.formatted(AssistantFood.dateFormat), inventory: inventory, kitchen: kitchen)
        let response: Response = try await assistantPost("v1/recipes/optimize", body: JSONEncoder().encode(input))
        guard response.recipes.allSatisfy({ $0.servings != nil && $0.equipment != nil && $0.pantry != nil }) else {
            throw APIError.http(422)
        }
        return response.recipes
    }

    private func send<T: Decodable>(_ method: String, _ path: String, body: Data? = nil, contentType: String? = nil,
                                    session: String? = nil, query: [URLQueryItem] = []) async throws -> T {
        let url = Self.baseURL.appending(path: path)
        var request = URLRequest(url: query.isEmpty ? url : url.appending(queryItems: query))
        request.httpMethod = method
        request.httpBody = body
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let session { request.setValue("Bearer \(session)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw status == 401 ? APIError.unauthorized : APIError.http(status) }
        return try decoder.decode(T.self, from: data.isEmpty ? Data("{}".utf8) : data)
    }
}
