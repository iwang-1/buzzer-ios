import Foundation

/// Drives the phone UI: joins a room, polls its state, and decides when the buzzer is live.
@MainActor
public final class BuzzerModel: ObservableObject {
    @Published public private(set) var session: Session?
    @Published public private(set) var state: RoomState?
    @Published public private(set) var message: String?
    @Published public private(set) var buzzed = false

    private let client: GameClient
    private let pollInterval: Duration
    private var pollTask: Task<Void, Never>?

    public init(client: GameClient, pollInterval: Duration = .milliseconds(300)) {
        self.client = client
        self.pollInterval = pollInterval
    }

    public var me: Player? { state?.players.first { $0.id == session?.playerID } }

    /// Live only while a clue is open, the phone shows the current clue, and this player (or team) is not locked out.
    public var canBuzz: Bool {
        guard let state, let me, state.phase == "open", state.active != nil else { return false }
        return !state.locked.contains(state.lockKey(for: me)) && !buzzed
    }

    public var isWinner: Bool { state?.phase == "buzzed" && state?.winner == session?.playerID }

    public func join(code: String, name: String, team: Int? = nil) async {
        do {
            let s = try await client.join(code: code.trimmingCharacters(in: .whitespaces), name: name, team: team)
            session = s
            message = nil
            await refresh()
            startPolling()
        } catch {
            message = error.localizedDescription
        }
    }

    public func buzz() async {
        guard let session, let active = state?.active, canBuzz else { return }
        buzzed = true   // blocks a double tap while the request is in flight
        defer { buzzed = false }
        do {
            try await client.buzz(session, active: active)
            message = nil
        } catch {
            message = error.localizedDescription   // 409 means someone else was first or buzzers closed
        }
        await refresh()
    }

    public func refresh() async {
        guard let session else { return }
        do {
            let next = try await client.state(session)
            state = next
        } catch let e as ServerError where e.status == 401 {
            message = "You were removed from the room. Join again."
            stopPolling()
            self.session = nil
        } catch {
            message = error.localizedDescription
        }
    }

    public func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                try? await Task.sleep(for: self.pollInterval)
                await self.refresh()
            }
        }
    }

    public func stopPolling() { pollTask?.cancel(); pollTask = nil }
}
