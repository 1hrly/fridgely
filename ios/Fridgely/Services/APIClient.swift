import Foundation

nonisolated enum APIError: Error, LocalizedError {
    case unauthorized
    case http(Int)

    var errorDescription: String? {
        switch self {
        case .unauthorized: "Your session has expired. Please sign in again."
        case .http(501): "This feature isn't available yet."
        case .http(let status): "The server returned an error (\(status))."
        }
    }
}

nonisolated struct APIClient: Sendable {
    static let shared = APIClient()
    static let tokenKey = "session_token"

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

    func uploadScan(jpeg: Data) async throws {
        let _: Empty = try await send("POST", "v1/scans", body: jpeg, contentType: "image/jpeg")
    }

    func reply(itemID: String, action: ItemAction) async throws {
        let body = try JSONEncoder().encode(["item_id": itemID, "action": action.rawValue])
        let _: Empty = try await send("POST", "v1/replies", body: body, contentType: "application/json")
    }

    func registerDevice(apnsToken: String) async throws {
        let body = try JSONEncoder().encode(["apns_token": apnsToken])
        let _: Empty = try await send("PUT", "v1/me/device", body: body, contentType: "application/json")
    }

    private struct Empty: Decodable {}

    private func send<T: Decodable>(_ method: String, _ path: String, body: Data? = nil, contentType: String? = nil) async throws -> T {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.httpBody = body
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let token = KeychainStore.get(Self.tokenKey) { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw status == 401 ? APIError.unauthorized : APIError.http(status) }
        return try decoder.decode(T.self, from: data.isEmpty ? Data("{}".utf8) : data)
    }
}
