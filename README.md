# buzzer-ios

Native SwiftUI buzzer client for local-jeopardy (a private repository): join a room by code from an iPhone, see the clue, and buzz in against other players. The phone also shows your score, the current game phase and the revealed answer, and has a Leave button. The server address defaults to `http://localhost:4173`.

## Results at a glance

- 9 mock-based unit tests (join, error surfacing, state decoding, buzz-live rules, team lockout, stale-clue buzz, lost race, removed player, team lookup) plus 1 opt-in live test: 10 tests, 0 failures.
- Live race test against the real local-jeopardy server: 3 phones buzz at once and exactly 1 wins.
- Verified in the iOS Simulator (iPhone 17, iOS 26) against a real server, with a host driving the game over HTTP: lobby, host reading, buzzers open, BUZZ tap, "You buzzed first!", wrong answer (score 0 to -200, then -800 after a second wrong 600-point clue), another player buzzing first ("Bob buzzed first", BUZZ disabled), and the locked-out state. Team join with a team picker was also checked.

## How to run

Needs Xcode 17+ and [xcodegen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
# 1. start the game server (the local-jeopardy repository is private, so this needs access)
git clone https://github.com/iwang-1/local-jeopardy && cd local-jeopardy && npm ci && npm run lan

# 2. generate the Xcode project, build, and run in a simulator
xcodegen generate
xcodebuild -project Buzzer.xcodeproj -scheme Buzzer -destination 'platform=iOS Simulator,name=iPhone 17' build
# or open Buzzer.xcodeproj in Xcode and press Run

# unit tests (the shared logic is the BuzzerKit Swift package)
swift test
# plus the live race test against a running server
BUZZER_SERVER_URL=http://127.0.0.1:4173 swift test
```

Create a room from the local-jeopardy host page, then enter its server address, room code and your name in the app. In a team game, a team picker appears once the code is typed.

## Layout

- `Sources/BuzzerKit`: `GameClient` (HTTP client for the single `/api/game` endpoint), `BuzzerModel` (polling and buzzer-live rules), `Models` (room state decoding).
- `App/`: SwiftUI screens (`JoinScreen`, `BuzzerScreen`, `BuzzerApp`).
- `project.yml`: xcodegen spec; the `.xcodeproj` is generated and not committed.

## Limits

- Not on the App Store; no users.
- Tested in the simulator only, not on a physical device. Real-device Wi-Fi behavior (including the local-network permission prompt) is untested.
- Polls the server every 300 ms like the web client; there is no push or WebSocket channel.
- Depends on the local-jeopardy server; it is not a standalone game.
- No authentication beyond the per-room token the server issues on join.
- The simulator flows were checked manually with screenshots; there is no automated UI test.

## License

MIT
