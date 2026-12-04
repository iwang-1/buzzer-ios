import Foundation

/// Thin HTTP client for local-jeopardy's single `/api/game` endpoint.
public struct GameClient: Sendable {
    public let baseURL: URL
    private let session: URLSession

    public init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    public func join(code: String, name: String, team: Int? = nil) async throws -> Session {
        var body: [String: Any] = ["action": "join", "code": code, "name": name]
        if let team { body["team"] = team }
        let json = try await post(body)
        guard let token = json["token"] as? String, let id = json["id"] as? String else {
            throw ServerError(status: 200, message: "Unexpected reply from the server.")
        }
        return Session(code: code.uppercased(), token: token, playerID: id)
    }

    public func state(_ s: Session) async throws -> RoomState {
        let data = try await postRaw(["action": "state", "code": s.code, "token": s.token])
        return try JSONDecoder().decode(RoomState.self, from: data)
    }

    /// Team names of a room (empty for a solo game), read with the spectator role so no player is created.
    public func teamNames(code: String) async throws -> [String] {
        let data = try await postRaw(["action": "state", "code": code.uppercased(), "role": "screen"])
        return try JSONDecoder().decode(RoomState.self, from: data).teams.map(\.name)
    }

    /// `active` must be the clue index the phone is showing; the server rejects stale buzzes with 409.
    public func buzz(_ s: Session, active: Int) async throws {
        _ = try await post(["action": "buzz", "code": s.code, "token": s.token, "active": active])
    }

    private func post(_ body: [String: Any]) async throws -> [String: Any] {
        let data = try await postRaw(body)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func postRaw(_ body: [String: Any]) async throws -> Data {
        var req = URLRequest(url: baseURL.appendingPathComponent("api/game"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw ServerError(status: status, message: message ?? "Request failed (\(status)).")
        }
        return data
    }
}
