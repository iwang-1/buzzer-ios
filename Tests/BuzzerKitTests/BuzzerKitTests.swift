import XCTest
@testable import BuzzerKit

final class MockProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest, [String: Any]) -> (Int, Any))?
    nonisolated(unsafe) static var seen: [[String: Any]] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var data = request.httpBody ?? Data()
        if data.isEmpty, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var buf = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: buf.count); if n <= 0 { break }; data.append(buf, count: n) }
        }
        let body = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        MockProtocol.seen.append(body)
        let (status, json) = MockProtocol.handler?(request, body) ?? (500, [:])
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: json))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class BuzzerKitTests: XCTestCase {
    func client() -> GameClient {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockProtocol.self]
        MockProtocol.seen = []
        return GameClient(baseURL: URL(string: "http://host.test")!, session: URLSession(configuration: cfg))
    }

    func roomJSON(phase: String, active: Int? = 0, locked: [Any] = [], teams: [[String: Any]] = [], myTeam: Int? = nil) -> [String: Any] {
        var me: [String: Any] = ["id": "p1", "name": "Ivan", "score": 0]
        if let myTeam { me["team"] = myTeam }
        var j: [String: Any] = ["title": "Night", "phase": phase, "locked": locked, "players": [me, ["id": "p2", "name": "Sam", "score": 200]], "teams": teams, "extra": "ignored", "revision": 3]
        if let active { j["active"] = active }
        return j
    }

    func testJoinSendsNameAndCodeAndParsesSession() async throws {
        let c = client()
        MockProtocol.handler = { _, _ in (200, ["code": "AB12CD", "token": "tok", "role": "player", "id": "p1"]) }
        let s = try await c.join(code: "ab12cd", name: "Ivan")
        XCTAssertEqual(s, Session(code: "AB12CD", token: "tok", playerID: "p1"))
        XCTAssertEqual(MockProtocol.seen.last?["action"] as? String, "join")
        XCTAssertEqual(MockProtocol.seen.last?["name"] as? String, "Ivan")
        XCTAssertNil(MockProtocol.seen.last?["team"])
    }

    func testTeamNamesReadsRoomWithoutJoining() async throws {
        let c = client()
        MockProtocol.handler = { _, _ in (200, self.roomJSON(phase: "lobby", teams: [["name": "Reds", "score": 0], ["name": "Blues", "score": 0]])) }
        let names = try await c.teamNames(code: "ab12cd")
        XCTAssertEqual(names, ["Reds", "Blues"])
        XCTAssertEqual(MockProtocol.seen.last?["action"] as? String, "state")
        XCTAssertEqual(MockProtocol.seen.last?["role"] as? String, "screen")
        XCTAssertEqual(MockProtocol.seen.last?["code"] as? String, "AB12CD")
    }

    func testServerErrorMessageSurfaces() async {
        let c = client()
        MockProtocol.handler = { _, _ in (404, ["error": "Room not found. Check the code."]) }
        do { _ = try await c.join(code: "NOPE", name: "x"); XCTFail("expected error") }
        catch let e as ServerError { XCTAssertEqual(e.status, 404); XCTAssertEqual(e.message, "Room not found. Check the code.") }
        catch { XCTFail("wrong error \(error)") }
    }

    func testStateDecodesAndIgnoresUnknownFields() async throws {
        let c = client()
        MockProtocol.handler = { _, _ in (200, self.roomJSON(phase: "open")) }
        let st = try await c.state(Session(code: "A", token: "t", playerID: "p1"))
        XCTAssertEqual(st.phase, "open"); XCTAssertEqual(st.players.count, 2); XCTAssertEqual(st.revision, 3)
    }

    @MainActor func testBuzzIsLiveOnlyWhenOpenAndNotLocked() async {
        for (phase, locked, expected) in [("open", [Any](), true), ("board", [], false), ("buzzed", [], false), ("open", ["p1"], false)] as [(String, [Any], Bool)] {
            let c = client()
            MockProtocol.handler = { _, body in
                if body["action"] as? String == "join" { return (200, ["token": "t", "id": "p1"]) }
                return (200, self.roomJSON(phase: phase, locked: locked))
            }
            let m = BuzzerModel(client: c, pollInterval: .seconds(60))
            await m.join(code: "A", name: "Ivan"); m.stopPolling()
            XCTAssertEqual(m.canBuzz, expected, "phase \(phase) locked \(locked)")
        }
    }

    @MainActor func testTeamLockoutUsesTeamIndex() async {
        let c = client()
        MockProtocol.handler = { _, body in
            if body["action"] as? String == "join" { return (200, ["token": "t", "id": "p1"]) }
            return (200, self.roomJSON(phase: "open", locked: [1], teams: [["name": "Red", "score": 0], ["name": "Blue", "score": 0]], myTeam: 1))
        }
        let m = BuzzerModel(client: c, pollInterval: .seconds(60))
        await m.join(code: "A", name: "Ivan", team: 1); m.stopPolling()
        XCTAssertFalse(m.canBuzz, "teammate was locked out, so the whole team is")
    }

    @MainActor func testBuzzSendsTheClueIndexTheScreenShows() async {
        let c = client()
        MockProtocol.handler = { _, body in
            switch body["action"] as? String {
            case "join": return (200, ["token": "t", "id": "p1"])
            case "buzz": return (200, ["ok": true])
            default: return (200, self.roomJSON(phase: "open", active: 7))
            }
        }
        let m = BuzzerModel(client: c, pollInterval: .seconds(60))
        await m.join(code: "A", name: "Ivan"); m.stopPolling()
        await m.buzz()
        let buzz = MockProtocol.seen.first { $0["action"] as? String == "buzz" }
        XCTAssertEqual(buzz?["active"] as? Int, 7)
    }

    @MainActor func testLostRaceShowsServerMessage() async {
        let c = client()
        MockProtocol.handler = { _, body in
            switch body["action"] as? String {
            case "join": return (200, ["token": "t", "id": "p1"])
            case "buzz": return (409, ["error": "Buzzers are closed."])
            default: return (200, self.roomJSON(phase: "open"))
            }
        }
        let m = BuzzerModel(client: c, pollInterval: .seconds(60))
        await m.join(code: "A", name: "Ivan"); m.stopPolling()
        await m.buzz()
        XCTAssertEqual(m.message, "Buzzers are closed.")
    }

    @MainActor func testRemovedPlayerReturnsToJoinScreen() async {
        let c = client()
        MockProtocol.seen = []
        MockProtocol.handler = { (_: URLRequest, body: [String: Any]) -> (Int, Any) in
            if body["action"] as? String == "join" { return (200, ["token": "t", "id": "p1"]) }
            let states = MockProtocol.seen.filter { $0["action"] as? String == "state" }.count
            if states <= 1 { return (200, self.roomJSON(phase: "board", active: nil)) }
            return (401, ["error": "Rejoin this room."])
        }
        let m = BuzzerModel(client: c, pollInterval: .seconds(60))
        await m.join(code: "A", name: "Ivan"); m.stopPolling()
        await m.refresh()
        XCTAssertNil(m.session)
        XCTAssertEqual(m.message, "You were removed from the room. Join again.")
    }

    /// Opt-in: run against a live local-jeopardy server (BUZZER_SERVER_URL=http://127.0.0.1:4173).
    func testLiveServerSimultaneousBuzzHasOneWinner() async throws {
        guard let raw = ProcessInfo.processInfo.environment["BUZZER_SERVER_URL"], let url = URL(string: raw) else {
            throw XCTSkip("set BUZZER_SERVER_URL to run against a live server")
        }
        func call(_ body: [String: Any]) async throws -> (Int, [String: Any]) {
            var r = URLRequest(url: url.appendingPathComponent("api/game")); r.httpMethod = "POST"
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (d, resp) = try await URLSession.shared.data(for: r)
            return ((resp as! HTTPURLResponse).statusCode, (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:])
        }
        let clues = (0..<5).map { ["question": "Q\($0)", "answer": "A\($0)", "value": 200 * ($0 + 1)] as [String: Any] }
        let (_, host) = try await call(["action": "create", "board": [["name": "T", "clues": clues]], "title": "iOS test", "manual": true])
        let code = host["code"] as! String, hostToken = host["token"] as! String
        let client = GameClient(baseURL: url)
        let sessions = try await [client.join(code: code, name: "A"), client.join(code: code, name: "B"), client.join(code: code, name: "C")]
        _ = try await call(["action": "start", "code": code, "token": hostToken])
        _ = try await call(["action": "pick", "code": code, "token": hostToken, "index": 0])
        _ = try await call(["action": "open", "code": code, "token": hostToken])
        let results = await withTaskGroup(of: Bool.self) { group -> [Bool] in
            for s in sessions { group.addTask { (try? await client.buzz(s, active: 0)) != nil } }
            return await group.reduce(into: []) { $0.append($1) }
        }
        XCTAssertEqual(results.filter { $0 }.count, 1, "exactly one phone wins the race")
        let st = try await client.state(sessions[0])
        XCTAssertEqual(st.phase, "buzzed")
        XCTAssertNotNil(st.winner)
    }
}
