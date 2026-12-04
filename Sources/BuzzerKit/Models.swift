import Foundation

/// What the local-jeopardy server returns from `join` / `rejoin`.
public struct Session: Equatable, Sendable {
    public let code: String
    public let token: String
    public let playerID: String
    public init(code: String, token: String, playerID: String) {
        self.code = code; self.token = token; self.playerID = playerID
    }
}

public struct Player: Decodable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let score: Int
    public let team: Int?
}

public struct Team: Decodable, Equatable, Sendable {
    public let name: String
    public let score: Int
}

/// The slice of the room state a player's phone needs. Unknown server fields are ignored.
public struct RoomState: Decodable, Equatable, Sendable {
    public let title: String
    public let phase: String            // lobby, board, reading, open, buzzed, reveal, finished
    public let active: Int?
    public let locked: [String]         // player ids, or team indexes as strings in team games
    public let winner: String?
    public let clue: String?
    public let answer: String?
    public let timeLeft: Double?
    public let players: [Player]
    public let teams: [Team]
    public let revision: Int?

    enum CodingKeys: String, CodingKey {
        case title, phase, active, locked, winner, clue, answer, timeLeft, players, teams, revision
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        phase = try c.decode(String.self, forKey: .phase)
        active = try c.decodeIfPresent(Int.self, forKey: .active)
        winner = try c.decodeIfPresent(String.self, forKey: .winner)
        clue = try c.decodeIfPresent(String.self, forKey: .clue)
        answer = try c.decodeIfPresent(String.self, forKey: .answer)
        timeLeft = try c.decodeIfPresent(Double.self, forKey: .timeLeft)
        players = try c.decodeIfPresent([Player].self, forKey: .players) ?? []
        teams = try c.decodeIfPresent([Team].self, forKey: .teams) ?? []
        revision = try c.decodeIfPresent(Int.self, forKey: .revision)
        // The server stores lockouts as player ids (solo) or team indexes (teams); accept both.
        if let ids = try? c.decode([String].self, forKey: .locked) {
            locked = ids
        } else if let idx = try? c.decode([Int].self, forKey: .locked) {
            locked = idx.map(String.init)
        } else {
            locked = []
        }
    }

    /// Mirrors the server's `lockKey`: in a team game the team is locked out together.
    public func lockKey(for player: Player) -> String {
        teams.isEmpty ? player.id : String(player.team ?? -1)
    }
}

public struct ServerError: Error, Equatable, LocalizedError, Sendable {
    public let status: Int
    public let message: String
    public var errorDescription: String? { message }
}
