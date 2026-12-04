import SwiftUI
import BuzzerKit

@main
struct BuzzerApp: App {
    @State private var serverURL = "http://localhost:4173"
    @State private var model: BuzzerModel?

    var body: some Scene {
        WindowGroup {
            if let model {
                BuzzerScreen(model: model) { model.stopPolling(); self.model = nil }
            } else {
                JoinScreen(serverURL: $serverURL) { url, code, name, team in
                    let m = BuzzerModel(client: GameClient(baseURL: url))
                    model = m
                    Task { await m.join(code: code, name: name, team: team) }
                }
            }
        }
    }
}
